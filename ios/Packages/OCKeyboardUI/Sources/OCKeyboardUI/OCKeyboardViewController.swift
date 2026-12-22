// SPDX-License-Identifier: GPL-3.0-or-later
import Darwin
import OCCore
import OCRime
import UIKit

struct AiFieldBinding: Equatable {
    let document: UUID
    let access: TextTraits.AiAccess
    let showPrivacyHint: Bool
    let blockedFieldReason: AiController.FieldBlock?

    init?(document: UUID?, traits: TextTraits, forceDisablePrivacyDetection: Bool) {
        guard let document else { return nil }
        self.document = document
        access = traits.aiAccess(forceDisablePrivacyDetection: forceDisablePrivacyDetection)
        showPrivacyHint = access == .blocked && !forceDisablePrivacyDetection
        if access == .blocked {
            blockedFieldReason = traits.requiresPrivacyKeyboard ? .protectedInput : .numericInput
        } else {
            blockedFieldReason = nil
        }
    }

    func permitsAi(in current: AiFieldBinding?) -> Bool {
        access != .blocked && current == self
    }
}

/// Routes the extension's text document proxy to the controller. The proxy object is
/// looked up on every call because the system may swap it when the host's field changes.
private final class ProxyOutput: KeyboardTextOutput {
    private weak var owner: UIInputViewController?

    init(owner: UIInputViewController) { self.owner = owner }

    func insertText(_ text: String) { owner?.textDocumentProxy.insertText(text) }
    func moveCursor(by offset: Int) { owner?.textDocumentProxy.adjustTextPosition(byCharacterOffset: offset) }
    func deleteBackward() { owner?.textDocumentProxy.deleteBackward() }
    var returnKeyKind: ReturnKeyKind { ReturnKeyKind(owner?.textDocumentProxy.returnKeyType ?? .default) }
    var contextBefore: String? { owner?.textDocumentProxy.documentContextBeforeInput }
    var contextAfter: String? { owner?.textDocumentProxy.documentContextAfterInput }
    var selectedText: String? { owner?.textDocumentProxy.selectedText }
    var textTraits: TextTraits {
        guard let proxy = owner?.textDocumentProxy else { return TextTraits() }
        return TextTraits(proxy, hasText: OCKeyboardViewController.fieldHasText(proxy))
    }
    var documentIdentifier: UUID? { owner.flatMap { OCKeyboardViewController.documentIdentifier(of: $0.textDocumentProxy) } }
}

/// The keyboard extension's view controller. The extension target only subclasses it
/// (`NSExtensionPrincipalClass` has to live in the extension's own module).
///
/// Lifecycle (docs/IOS_PLAN.md section 4.4):
/// * the compiled data is read from the host app's bundle; nothing is ever deployed here;
/// * the user dictionary lives in the App Group with Full Access, otherwise in the
///   extension's private folder (learning then stays private);
/// * when the app writes a new deploy stamp the engine restarts at the next appearance;
/// * when the keyboard goes away the engine is stopped after a short grace period, which
///   closes the user dictionary and frees its memory.
open class OCKeyboardViewController: UIInputViewController {
    private var controller: KeyboardController!
    private var keyboardView: KeyboardView!
    private var proxyOutput: ProxyOutput!
    private var ai: AiKeyboardController?
    private lazy var groupContext = AppGroupContext.detect()
    private var toolsConfig = AiConfig()
    private var localTraditional = false
    private var documentID: UUID?
    private var fieldTraits: TextTraits?
    private var aiField: AiFieldBinding?
    private var appearanceID: UUID?
    private var keyboardVisible = false
    private var fieldReady = false
    private var fieldRefreshScheduled = false
    private var weeklyBackup = false
    private var forceDisablePrivacyKeyboard = false
    private var savedPrivacyDetectionOverride = false
    private var sessionPrivacyDetectionOverride: Bool?
    private var forceDisablePrivacyDetection: Bool {
        hasFullAccess && (sessionPrivacyDetectionOverride ?? savedPrivacyDetectionOverride)
    }
    private var heightConstraint: NSLayoutConstraint?
    private var currentConfiguration: RimeServiceConfiguration?
    private var lastStamp: String?
    private var diagnosticsWorkItem: DispatchWorkItem?
    private var lastMigration: String?
    private var lastUserBuild: String?
    private var backgroundObserver: NSObjectProtocol?
    private var activeObserver: NSObjectProtocol?

    deinit {
        if let backgroundObserver { NotificationCenter.default.removeObserver(backgroundObserver) }
        if let activeObserver { NotificationCenter.default.removeObserver(activeObserver) }
        // The engine front door is closed with the controller (its session, its lease): an old keyboard
        // can never keep the user dictionary open or finalise what a new one uses.
        controller?.deactivate()
    }

    open override func viewDidLoad() {
        super.viewDidLoad()
        // The iOS 26 input host draws a single system surface around the extension.
        // An opaque fill here makes a straight edge across that rounded surface.
        if #available(iOS 26, *) {
            view.isOpaque = false
            view.backgroundColor = .clear
        } else {
            view.backgroundColor = KeyboardTheme.background
        }
        proxyOutput = ProxyOutput(owner: self)
        controller = KeyboardController(service: nil, output: proxyOutput)
        controller.onActivity = { [weak self] in
            self?.fieldChanged()
            self?.scheduleFieldRefresh()
            self?.scheduleDiagnostics()
        }
        // The AI row (Android AiKeyboardController): configuration and key from the App Group, read-only.
        let ai = AiKeyboardController(
            keyboard: controller, output: { [weak self] in
                guard let self, self.permitsAiText(self.textDocumentProxy) else { return nil }
                return self.proxyOutput
            },
            hasFullAccess: { [weak self] in self?.hasFullAccess ?? false },
            groupContext: { [weak self] in self?.groupContext ?? AppGroupContext.detect() })
        ai.refreshField = { [weak self] reload in self?.refreshBeforeInput(reloadSettings: reload) }
        controller.aiHandler = ai.handler
        controller.aiEvents = ai.events
        self.ai = ai
        keyboardView = KeyboardView(controller: controller)
        ai.onBarActivityChanged = { [weak self] in self?.updateAiBarVisibility() }
        if #available(iOS 26, *) {
            keyboardView.isOpaque = false
            // Not .clear: the system does not deliver touches on fully transparent pixels of a keyboard
            // extension, so every seam between keys (worst at the cross between four keys) was dead on the
            // phone even though hitTest routes it to the nearest key. 1.5 % black cannot be seen on the
            // system surface and keeps the transparent look.
            keyboardView.backgroundColor = KeyboardView.touchableClear
        }
        keyboardView.onDismiss = { [weak self] in self?.hideKeyboard() }
        keyboardView.aiBar.onTool = { [weak self] tool in self?.perform(tool) }
        keyboardView.onTool = { [weak self] tool in self?.perform(tool) }
        keyboardView.translatesAutoresizingMaskIntoConstraints = false
        keyboardView.globeTarget = self   // weak in the view: the controller owns the view, not the other way round
        keyboardView.globeAction = #selector(handleInputModeList(from:with:))
        // The host app went to the background (the app switcher, another app): the user dictionary must not
        // stay open in a process that is about to be suspended.
        backgroundObserver = NotificationCenter.default.addObserver(
            forName: NSNotification.Name.NSExtensionHostDidEnterBackground, object: nil, queue: .main
        ) { [weak self] _ in self?.keyboardWentAway() }
        activeObserver = NotificationCenter.default.addObserver(
            forName: NSNotification.Name.NSExtensionHostDidBecomeActive, object: nil, queue: .main
        ) { [weak self] _ in
            guard let self, self.keyboardVisible, self.viewIfLoaded?.window != nil else { return }
            if self.appearanceID == nil {
                self.prepareKeyboard()
                self.activateField()
            } else {
                let privacyChanged = self.reloadPrivacySettings()
                self.fieldChanged()
                self.ai?.reloadConfigIfChanged(force: true)
                if privacyChanged { self.applyTools() }
                self.scheduleFieldRefresh()
            }
        }
        view.addSubview(keyboardView)
        NSLayoutConstraint.activate([
            keyboardView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            keyboardView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            keyboardView.topAnchor.constraint(equalTo: view.topAnchor),
            keyboardView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
    }

    open override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        prepareKeyboard()
    }

    private func prepareKeyboard() {
        fieldReady = false
        appearanceID = nil
        fieldRefreshScheduled = false
        fieldTraits = nil
        aiField = nil
        documentID = nil
        ai?.finish()
        if heightConstraint == nil {
            let constraint = view.heightAnchor.constraint(equalToConstant: currentHeight())
            constraint.priority = UILayoutPriority(999)
            constraint.isActive = true
            heightConstraint = constraint
        }
        let settings = hasFullAccess ? KeyboardSettings.load(in: groupContext) : KeyboardSettings()
        forceDisablePrivacyKeyboard = settings.forceDisablePrivacyKeyboard
        savedPrivacyDetectionOverride = settings.forceDisablePrivacyDetection
        sessionPrivacyDetectionOverride = nil
        weeklyBackup = settings.weeklyBackup && settings.backupReady
        controller.learningEnabled = settings.learning
        configureEngine(settings: settings)
        toolsConfig = hasFullAccess ? AiConfigFile.read(in: groupContext) ?? AiConfig() : AiConfig()
        if !hasFullAccess { toolsConfig.traditional = localTraditional }
        applyTools()
        // Settings the app writes into the App Group (Full Access); without them the defaults apply.
        keyboardView.numberRowEnabled = settings.numberRow
        keyboardView.heightOffset = CGFloat(settings.heightOffset)
        keyboardView.hapticsEnabled = hasFullAccess && settings.vibration
        keyboardView.setAccents(light: settings.lightAccent, dark: settings.darkAccent)
        keyboardView.soundEnabled = hasFullAccess && settings.sound
        keyboardView.popupEnabled = settings.popup
        keyboardView.swipeToDismiss = settings.swipeToDismiss
        view.overrideUserInterfaceStyle = settings.appearance == "light" ? .light : settings.appearance == "dark" ? .dark : .unspecified
        // The proxy can still describe the previous editor. Apply its traits provisionally for layout.
        appearanceID = UUID()
        fieldChanged()
    }

    open override func viewWillLayoutSubviews() {
        super.viewWillLayoutSubviews()
        heightConstraint?.constant = currentHeight()
        keyboardView.showsGlobeKey = needsInputModeSwitchKey
    }

    open override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        keyboardVisible = true
        undelaySystemEdgeTouches()
        if appearanceID == nil { prepareKeyboard() }
        activateField()
    }

    private func activateField() {
        fieldChanged()
        // Some hosts deliver the new proxy after the appearance callbacks, or omit textDidChange.
        // Wait for another main-queue pass before binding AI or replaying a draft.
        if let appearanceID {
            DispatchQueue.main.async { [weak self] in
                guard let self, self.appearanceID == appearanceID else { return }
                self.fieldChanged()
                self.fieldReady = true
                self.ai?.start(field: self.aiField)
                self.restoreDraft()
            }
            for delay in [0.15, 0.5] {
                DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                    guard let self, self.appearanceID == appearanceID else { return }
                    self.fieldChanged()
                }
            }
        }
        scheduleDiagnostics()
    }

    /// An internal edit can update the proxy after the activity callback has returned.
    private func scheduleFieldRefresh() {
        guard let appearanceID, !fieldRefreshScheduled else { return }
        fieldRefreshScheduled = true
        DispatchQueue.main.async { [weak self] in
            guard let self, self.appearanceID == appearanceID else { return }
            self.fieldRefreshScheduled = false
            self.fieldChanged()
        }
    }

    /// The app can save preferences while the extension is still in memory.
    private func reloadPrivacySettings() -> Bool {
        let fullAccess = hasFullAccess
        let settings = fullAccess ? KeyboardSettings.load(in: groupContext) : KeyboardSettings()
        let changed = (!fullAccess && sessionPrivacyDetectionOverride != nil) ||
            forceDisablePrivacyKeyboard != settings.forceDisablePrivacyKeyboard ||
            savedPrivacyDetectionOverride != settings.forceDisablePrivacyDetection
        forceDisablePrivacyKeyboard = settings.forceDisablePrivacyKeyboard
        savedPrivacyDetectionOverride = settings.forceDisablePrivacyDetection
        if !fullAccess { sessionPrivacyDetectionOverride = nil }
        return changed
    }

    /// Get the current traits and confirm that the document did not change while reading them.
    private func fieldSnapshot(_ proxy: UITextDocumentProxy, hasText: Bool = true)
        -> (UUID?, TextTraits, AiFieldBinding?) {
        let original = Self.documentIdentifier(of: proxy)
        let traits = TextTraits(proxy, hasText: hasText)
        let document = original == Self.documentIdentifier(of: proxy) ? original : nil
        let binding = AiFieldBinding(document: document, traits: traits,
                                     forceDisablePrivacyDetection: forceDisablePrivacyDetection)
        return (document, traits, binding)
    }

    private func refreshBeforeInput(reloadSettings: Bool) {
        guard fieldReady else { return }
        let settingsChanged = reloadSettings && reloadPrivacySettings()
        let (document, traits, binding) = fieldSnapshot(textDocumentProxy)
        if document != documentID || binding != aiField ||
            traits.isPrivate != fieldTraits?.isPrivate ||
            traits.requiresPrivacyKeyboard != fieldTraits?.requiresPrivacyKeyboard ||
            traits.layout != fieldTraits?.layout {
            fieldChanged()
        }
        if settingsChanged { applyTools() }
    }

    private func permitsAiText(_ proxy: UITextDocumentProxy) -> Bool {
        guard fieldReady, hasFullAccess, let aiField else { return false }
        let (_, _, live) = fieldSnapshot(proxy)
        return aiField.permitsAi(in: live)
    }

    private func permitsFieldText(_ proxy: UITextDocumentProxy) -> Bool {
        fieldReady && fieldTraits?.isPrivate == false && matchesCurrentDocument(proxy) &&
            !TextTraits(proxy).isPrivate
    }

    private func matchesCurrentDocument(_ proxy: UITextDocumentProxy) -> Bool {
        guard let documentID else { return false }
        return Self.documentIdentifier(of: proxy) == documentID
    }

    /// The system gesture gates on the keyboard window hold back touches near the screen edges (to see whether
    /// they become a system swipe). A quick tap on q, a, p or l then arrives as touch-down and touch-up at once,
    /// so the key never shows its pressed state or popup. Touches are delivered at once instead.
    private func undelaySystemEdgeTouches() {
        var window: UIView? = view.window
        var views: [UIView] = []
        while let current = window { views.append(current); window = current.superview }
        for recognizer in views.flatMap({ $0.gestureRecognizers ?? [] }) {
            recognizer.delaysTouchesBegan = false
        }
    }

    /// `hasText` from the proxy is late or always false in hosts that never report the keyboard's own inserts
    /// (WeChat, browser address bars); any context around the caret also counts as text.
    static func fieldHasText(_ proxy: UITextDocumentProxy) -> Bool {
        proxy.hasText || proxy.documentContextBeforeInput?.isEmpty == false ||
            proxy.documentContextAfterInput?.isEmpty == false || proxy.selectedText?.isEmpty == false
    }

    open override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        keyboardVisible = false
        keyboardWentAway()
    }

    /// Hidden or in the background: drop what is being composed and close the session, which flushes and
    /// closes the user dictionary (another keyboard process may want it next).
    private func keyboardWentAway() {
        appearanceID = nil
        aiField = nil
        fieldTraits = nil
        documentID = nil
        fieldReady = false
        sessionPrivacyDetectionOverride = nil
        fieldRefreshScheduled = false
        keyboardView?.cancelPendingLetters()
        keyboardView?.stopDeleteRepeat()
        keyboardView?.stopSpaceCursor()
        // Android commits the typed letters as composing text when the keyboard goes away; here the composition
        // lives in the keyboard, never in the host text, so it is discarded (docs/IOS_PLAN.md section 15).
        ai?.finish()
        controller?.deactivate()
        backUpWeekly()
    }

    /// Once a week a copy of what was learned for the app, which packs it into the person's own folder when it is
    /// opened. Only when nobody types: the dictionary has to be closed for it.
    private func backUpWeekly() {
        guard hasFullAccess, weeklyBackup, let service = controller?.rimeService,
              let exchange = UserDataExchange(context: groupContext), exchange.weeklyIsDue() else { return }
        ProcessInfo.processInfo.performExpiringActivity(withReason: "OrangeCell backup") { expired in
            guard !expired else { return }
            exchange.exportWeekly { folder in service.performSync(.export(to: folder.path), onlyWhenClosed: true) }
        }
    }

    /// The app asked for a copy of what was learned, or brings one (its 学习与备份 page). Before the session opens.
    private func answerUserDataRequest(in context: AppGroupContext) {
        guard hasFullAccess, let service = controller.rimeService, let exchange = UserDataExchange(context: context),
              let request = exchange.claim() else { return }
        let action: UserDataAction
        switch request.action {
        case .export: action = .export(to: exchange.outgoing.path)
        case .merge: action = .merge(from: exchange.incoming.path)
        case .forget: action = .forget
        }
        service.perform(action) { done in exchange.finish(request, done: done) }
    }

    open override func didReceiveMemoryWarning() {
        super.didReceiveMemoryWarning()
        controller.handleMemoryWarning()
    }

    open override func textDidChange(_ textInput: UITextInput?) {
        super.textDidChange(textInput)
        fieldChanged(hostEvent: true)
        scheduleFieldRefresh()
    }

    /// The caret moved or the selection changed: a composition that was typed elsewhere is dropped.
    open override func selectionDidChange(_ textInput: UITextInput?) {
        super.selectionDidChange(textInput)
        fieldChanged(hostEvent: true)
        scheduleFieldRefresh()
    }

    /// The host changed something (a new field, a moved caret, other traits): the keyboard reads the field again.
    private func fieldChanged(hostEvent: Bool = false) {
        guard let controller, appearanceID != nil else { return }
        defer { if fieldReady { restoreDraft() } }
        let proxy = textDocumentProxy
        let (identifier, sampledTraits, binding) = fieldSnapshot(proxy, hasText: proxy.hasText)
        var traits = sampledTraits
        let mayReadContext = identifier != nil && !traits.isPrivate
        let before = mayReadContext ? proxy.documentContextBeforeInput : nil
        let after = mayReadContext ? proxy.documentContextAfterInput : nil
        if mayReadContext && !traits.hasText {
            traits.hasText = before?.isEmpty == false || after?.isEmpty == false || proxy.selectedText?.isEmpty == false
        }
        let bindingChanged = aiField != binding
        let previous = fieldTraits
        let newField = previous == nil || identifier != documentID
        let protectionChanged = previous.map {
            $0.isPrivate != traits.isPrivate || $0.requiresPrivacyKeyboard != traits.requiresPrivacyKeyboard
        } ?? false
        keyboardView?.returnKind = ReturnKeyKind(proxy.returnKeyType ?? .default)
        documentID = identifier
        fieldTraits = traits
        aiField = binding
        if newField || protectionChanged || bindingChanged {
            ai?.finish()
            if previous != nil && (newField || protectionChanged) {
                keyboardView?.cancelPendingLetters()
                keyboardView?.stopDeleteRepeat()
                keyboardView?.stopSpaceCursor()
                controller.hostInputContextChanged()
            }
            controller.setTraits(traits, contextBefore: before, contextAfter: after)
            updateAiBarVisibility()
            keyboardView?.setNeedsLayout()
            if fieldReady { ai?.start(field: binding) }
            return
        }
        if hostEvent || previous != traits {
            controller.hostContextChanged(traits: traits, contextBefore: before, contextAfter: after)
        }
        if hostEvent && fieldReady { ai?.hostContextChanged() }
    }

    private func currentHeight() -> CGFloat {
        KeyboardView.preferredHeight(landscape: traitCollection.verticalSizeClass == .compact, numberRow: keyboardView?.numberRowEnabled ?? true,
                                     aiBar: keyboardView?.showsAiBar ?? true) + (keyboardView?.heightOffset ?? 0)
    }

    private func applyTools() {
        let config = toolsConfig
        controller.wordSegmentation = config.wordSegmentation
        controller.setTraditional(config.traditional)
        keyboardView.aiBar.configureTools(config.functionKeys, traditional: config.traditional)
        updateAiBarVisibility()
        let modes = AiMode.allCases.map { mode in
            UIAction(title: mode.title, attributes: hasFullAccess && (mode == .none || config.consent) ? [] : .disabled,
                     state: AiMode.of(config) == mode ? .on : .off) { [weak self] _ in
                self?.changeTools { $0 = mode.applying(to: $0) }
            }
        }
        let policies = config.policies.map { policy in
            UIAction(title: policy.name, state: policy.id == config.selectedPolicyId ? .on : .off) { [weak self] _ in
                self?.changeTools { c in if let latest = c.policies.first(where: { $0.id == policy.id }) { c = c.applying(latest) } }
            }
        }
        let privacy = UIAction(title: "本次关闭自动隐私判断", attributes: hasFullAccess ? [] : .disabled,
                               state: forceDisablePrivacyDetection ? .on : .off) { [weak self] _ in
            guard let self, self.hasFullAccess, self.fieldReady else { return }
            self.sessionPrivacyDetectionOverride = !self.forceDisablePrivacyDetection
            self.fieldChanged()
            self.applyTools()
        }
        privacy.subtitle = "混合发送框沿用聊天设置，数字键盘仅手动请求"
        let settings = UIMenu(title: "AI 设置", children: [
            UIMenu(title: "AI 增强", children: modes), UIMenu(title: "当前 Policy", children: policies),
            privacy,
            UIAction(title: "重置 AI 请求", attributes: hasFullAccess ? [] : .disabled) { [weak self] _ in self?.changeTools { _ in } },
        ])
        keyboardView.aiBar.settingsMenu = settings
        // The ⋯ key opens the function page (tiles with icons, as on Android); its AI 设置 tile keeps this menu.
        keyboardView.toolsSettingsMenu = settings
        keyboardView.toolsTraditional = config.traditional
    }

    private func updateAiBarVisibility() {
        let hidesPrivacyRow = fieldTraits.map {
            !forceDisablePrivacyDetection && $0.isNumericPad && !$0.showsPrivacyKeyboard(forceDisabled: forceDisablePrivacyKeyboard)
        } ?? false
        // A tap from ⋯ can show a request or its explanation while the row is normally hidden.
        let bar = controller.state.ai
        let hasRequest = bar.enabled && bar.phase != .idle
        let showsAi = hasRequest || bar.hasTransientNotice ||
            ((toolsConfig.enabled || toolsConfig.assistantEnabled) && !hidesPrivacyRow)
        if keyboardView.showsAiBar != showsAi {
            keyboardView.showsAiBar = showsAi
            heightConstraint?.constant = currentHeight()
        }
    }

    private func changeTools(_ change: (inout AiConfig) -> Void) {
        guard hasFullAccess, let store = AiStore(context: groupContext),
              let next = try? store.update(change) else { return }
        toolsConfig = next
        ai?.reloadConfigIfChanged(force: true)
        applyTools()
    }

    private struct Draft {
        let token = UUID()
        let document: UUID, before: Int?, after: Int?, raw: String, date: Date
    }
    private static var draft: Draft?

    private func hideKeyboard() {
        Self.draft = nil
        let proxy = textDocumentProxy
        if permitsFieldText(proxy), let raw = controller.draftInput, !raw.isEmpty,
           let document = Self.documentIdentifier(of: proxy) {
            Self.draft = Draft(document: document, before: proxy.documentContextBeforeInput?.suffix(64).hashValue,
                               after: proxy.documentContextAfterInput?.prefix(64).hashValue, raw: raw, date: Date())
            let token = Self.draft?.token
            DispatchQueue.main.asyncAfter(deadline: .now() + 120) {
                if Self.draft?.token == token { Self.draft = nil }
            }
        }
        keyboardView.stopSpaceCursor()
        keyboardView.stopDeleteRepeat()
        controller.hostInputContextChanged()
        dismissKeyboard()
    }

    private func restoreDraft() {
        guard let draft = Self.draft else { return }
        guard Date().timeIntervalSince(draft.date) < 120 else {
            Self.draft = nil
            return
        }
        let proxy = textDocumentProxy
        guard Self.documentIdentifier(of: proxy) == draft.document, permitsFieldText(proxy) else { return }
        Self.draft = nil
        guard proxy.documentContextBeforeInput?.suffix(64).hashValue == draft.before,
              proxy.documentContextAfterInput?.prefix(64).hashValue == draft.after,
              controller.isChineseMode, controller.draftInput == nil else { return }
        for character in draft.raw {
            let current = textDocumentProxy
            guard Self.documentIdentifier(of: current) == draft.document, permitsFieldText(current) else { return }
            controller.tapCharacter(String(character))
        }
    }

    /// `documentIdentifier` without the crash: Swift declares it as a non-optional UUID, but while the system
    /// resets the document state (a new field, Chrome at keyboard launch) it is nil, and reading it through the
    /// Swift property traps in UUID bridging. The process died 0.4 s after launch and iOS showed the default
    /// keyboard (crash log 2026-11-30, iOS 27.2.1). Asked through Objective-C, nil stays nil.
    static func documentIdentifier(of proxy: UITextDocumentProxy) -> UUID? {
        guard let object = proxy as? NSObject else { return nil }
        let selector = NSSelectorFromString("documentIdentifier")
        guard object.responds(to: selector) else { return nil }
        return (object.perform(selector)?.takeUnretainedValue() as? NSUUID) as UUID?
    }

    private func perform(_ tool: KeyboardTool) {
        switch tool {
        case .assistant: controller.aiAssistantTapped()
        case .emoji: controller.aiEmojiTapped()
        case .script:
            if hasFullAccess { changeTools { $0.traditional.toggle() } }
            else { localTraditional.toggle(); toolsConfig.traditional = localTraditional; applyTools() }
        case .clipboard:
            let proxy = textDocumentProxy
            guard hasFullAccess, fieldReady, matchesCurrentDocument(proxy) else { return }
            let document = Self.documentIdentifier(of: proxy)
            guard let text = UIPasteboard.general.string else { return }
            let current = textDocumentProxy
            guard fieldReady, Self.documentIdentifier(of: current) == document, matchesCurrentDocument(current) else { return }
            controller.paste(text)
        case .hide: hideKeyboard()
        case .settings: break // Presented by the settings button's native menu.
        }
    }

    // MARK: engine

    /// Finds the data and the user directory and (re)creates the Rime front door when needed.
    private func configureEngine(settings: KeyboardSettings) {
        var schema = settings.schema
        var grammarRevision: String?
        let context = AppGroupContext.detect()
        guard let shared = RimeDataLocator.sharedDataDirectory(),
              let directories = RimeDataLocator.keyboardDirectories(context: context, hasFullAccess: hasFullAccess)
        else {
            controller.setService(nil)
            currentConfiguration = nil
            return
        }
        // The live user dictionary is private to the keyboard whatever Full Access says. A dictionary an M1
        // build left in the App Group is moved here once; with Full Access the app deployments (staging)
        // are read from the group.
        if let legacy = directories.legacyUser {
            let result = UserDictionaryMigration.migrate(from: legacy, to: directories.user)
            if result != .notNeeded { lastMigration = result.summary }
        }
        RimeInstallation.prepare(userDirectory: directories.user)
        // The app deployment is used only when it matches the data bundled with this version of the app.
        var staging: URL?
        if let candidate = directories.staging {
            let validity = RimeBuildStamp.validate(stagingDirectory: candidate, sharedDirectory: shared)
            lastUserBuild = validity.summary
            if validity == .valid { staging = candidate }
        } else {
            lastUserBuild = nil
        }
        if hasFullAccess, let root = context.containerURL?.appendingPathComponent("dictionary-assets") {
            let kind: DictionaryAsset = schema == DictionaryAsset.ice.schema ? .ice : .wanxiang
            let compiler = RimeEngine.version() ?? "unknown"
            if let build = DictionaryReceipt.read(kind, in: root)?.installed(kind, in: root, compiler: compiler) {
                staging = build
            }
            if kind == .wanxiang, settings.grammarEnabled,
               let receipt = DictionaryReceipt.read(.grammar, in: root),
               let model = receipt.installed(.grammar, in: root, compiler: compiler) {
                // Octagram resolves .gram in the user or shared data directory, outside build/.
                let link = directories.user.appendingPathComponent("orangecell_wanxiang_lts.gram")
                let fm = FileManager.default
                if (try? fm.destinationOfSymbolicLink(atPath: link.path)) != model.path {
                    let tmp = directories.user.appendingPathComponent(".gram-" + UUID().uuidString)
                    if (try? fm.createSymbolicLink(at: tmp, withDestinationURL: model)) != nil {
                        if Darwin.rename(tmp.path, link.path) != 0 { try? fm.removeItem(at: tmp) }
                    }
                }
                if (try? fm.destinationOfSymbolicLink(atPath: link.path)) == model.path {
                    schema = "orangecell_wanxiang_lts"; grammarRevision = receipt.sha256
                }
            }
        }
        // 「邻键纠错」 off: the same schema compiled with librime's corrector disabled (`_exact`), when the
        // build in use has it (bundled data and dictionaries installed by this version do).
        if !settings.nearKeyCorrection {
            let exact = schema + "_exact.schema.yaml"
            let builds = [staging, shared.appendingPathComponent("build")].compactMap { $0 }
            if builds.contains(where: { FileManager.default.fileExists(atPath: $0.appendingPathComponent(exact).path) }) {
                schema += "_exact"
            }
        }
        let configuration = RimeServiceConfiguration(
            sharedDataDirectory: shared.path, userDataDirectory: directories.user.path,
            modules: grammarRevision == nil ? RimeEngine.minimalModules : RimeEngine.grammarModules,
            schemaID: schema, stagingDirectory: staging?.path, assetRevision: grammarRevision, userDictionarySchema: schema)
        let stamp = DeployStamp.read(in: context)
        if configuration != currentConfiguration {
            controller.setService(RimeService(configuration: configuration))
            currentConfiguration = configuration
            lastStamp = stamp
        } else if stamp != lastStamp {
            // The app deployed something: a new session reads it (prepare below opens it).
            controller.rimeService?.deactivate()
            controller.resetComposition()
            lastStamp = stamp
        }
        answerUserDataRequest(in: context)
        controller.prepare()
    }

    // MARK: diagnostics (for the CI run and the app's diagnostics page)

    private func scheduleDiagnostics() {
        diagnosticsWorkItem?.cancel()
        let fullAccess = hasFullAccess
        let migration = lastMigration
        let userBuild = lastUserBuild
        let item = DispatchWorkItem { [weak self] in
            guard let self else { return }
            let service = self.controller.rimeService
            let unhandled = self.controller.unhandledLetters
            let timings = self.controller.timings
            DispatchQueue.global(qos: .utility).async {
                // Asked on this queue: the engine's own queue may be busy and must not stall typing.
                let running = service?.isRunning
                let mode = service?.userDictionaryMode.rawValue
                let report = DiagnosticsCollector.collect(
                    role: "keyboard",
                    peerRole: "app",
                    fullAccess: fullAccess,
                    writesKeySample: false,
                    rimeVersion: RimeEngine.version(),
                    rimeModules: RimeEngine.registeredModules(),
                    rimeRunning: running,
                    unhandledLetters: unhandled,
                    userDictionaryMigration: migration,
                    engineReadyMs: timings.engineReadyMs,
                    firstCandidatesMs: timings.firstCandidatesMs,
                    userDictionaryMode: mode,
                    userBuild: userBuild
                )
                DiagnosticsCollector.save(report)
            }
        }
        diagnosticsWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5, execute: item)
    }
}
