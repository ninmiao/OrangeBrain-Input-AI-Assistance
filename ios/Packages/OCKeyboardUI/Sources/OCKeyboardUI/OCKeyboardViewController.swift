// SPDX-License-Identifier: GPL-3.0-or-later
import Darwin
import OCCore
import OCRime
import UIKit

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
    private var heightConstraint: NSLayoutConstraint?
    private var currentConfiguration: RimeServiceConfiguration?
    private var lastStamp: String?
    private var diagnosticsWorkItem: DispatchWorkItem?
    private var lastMigration: String?
    private var lastUserBuild: String?
    private var backgroundObserver: NSObjectProtocol?
    /// Exits while on screen, memory per stage, grammar pause (KeyboardHealth): why the keyboard "cannot load".
    private var health = KeyboardHealth()
    private var healthSavedAt = Date.distantPast
    private var grammarLoaded = false
    /// Process start to viewDidLoad, given to the first session of the process; and when viewWillAppear began.
    private var launchMs: Double?
    private var willAppearAt: Date?

    deinit {
        if let backgroundObserver { NotificationCenter.default.removeObserver(backgroundObserver) }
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
        // A session the previous process left open means it died on screen: record it before anything heavy loads.
        launchMs = Self.processStart().map { Date().timeIntervalSince($0) * 1000 }
        health = KeyboardHealthStore.load(in: groupContext)
        health.processStarted(now: Date(), processID: getpid())
        // A session from here on: a process that stalls or dies before viewWillAppear still leaves a record
        // (stage "loaded"). viewWillAppear continues the same session.
        health.appeared(now: Date(), processID: getpid(),
                        appVersion: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?",
                        grammar: false, memoryMB: MemoryProbe.physFootprintMB())
        health.record(stage: "loaded", memoryMB: nil, now: Date())
        health.visible?.launchMs = launchMs
        KeyboardHealthStore.save(health, in: groupContext)
        proxyOutput = ProxyOutput(owner: self)
        controller = KeyboardController(service: nil, output: proxyOutput)
        controller.onActivity = { [weak self] in
            self?.noteHealth()
            self?.recheckFieldPrivacy()
            self?.scheduleDiagnostics()
        }
        // The AI row (Android AiKeyboardController): configuration and key from the App Group, read-only.
        let ai = AiKeyboardController(
            keyboard: controller, output: { [weak self] in self?.proxyOutput },
            hasFullAccess: { [weak self] in self?.hasFullAccess ?? false },
            groupContext: { [weak self] in self?.groupContext ?? AppGroupContext.detect() })
        controller.aiHandler = ai.handler
        controller.aiEvents = ai.events
        self.ai = ai
        keyboardView = KeyboardView(controller: controller)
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
        if heightConstraint == nil {
            let constraint = view.heightAnchor.constraint(equalToConstant: currentHeight())
            constraint.priority = UILayoutPriority(999)
            constraint.isActive = true
            heightConstraint = constraint
        }
        willAppearAt = Date()
        let settings = hasFullAccess ? KeyboardSettings.load(in: groupContext) : KeyboardSettings()
        // Open the session before the engine loads, so a kill during loading is recorded too.
        health.appeared(now: Date(), processID: getpid(),
                        appVersion: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?",
                        grammar: hasFullAccess && settings.grammarEnabled && !health.grammarPaused(now: Date()),
                        memoryMB: MemoryProbe.physFootprintMB())
        if let launchMs { health.visible?.launchMs = launchMs }
        launchMs = nil
        saveHealth(force: true)
        configureEngine(settings: settings)
        if health.visible?.grammar != grammarLoaded { health.visible?.grammar = grammarLoaded; saveHealth(force: true) }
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
        keyboardView.protectsFunctionKeys = settings.protectFunctionKeys
        view.overrideUserInterfaceStyle = settings.appearance == "light" ? .light : settings.appearance == "dark" ? .dark : .unspecified
        keyboardView.returnKind = ReturnKeyKind(textDocumentProxy.returnKeyType ?? .default)
        // Whatever field is focused now: its traits decide the panel, the language, the capitals and the AI row.
        fieldTraits = nil
        fieldChanged(newField: true)
        restoreDraft()
        if let willAppearAt { health.visible?.willAppearMs = Date().timeIntervalSince(willAppearAt) * 1000 }
        saveHealth(force: true)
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

    /// When the kernel started this process (for the launch time in KeyboardHealth).
    private static func processStart() -> Date? {
        var info = kinfo_proc()
        var size = MemoryLayout<kinfo_proc>.stride
        var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_PID, getpid()]
        guard sysctl(&mib, 4, &info, &size, nil, 0) == 0 else { return nil }
        let start = info.kp_proc.p_un.__p_starttime
        guard start.tv_sec > 0 else { return nil }
        return Date(timeIntervalSince1970: TimeInterval(start.tv_sec) + TimeInterval(start.tv_usec) / 1_000_000)
    }

    /// Samples memory for the visible session; the stage follows the start-up timings.
    private func noteHealth(stage explicit: String? = nil, force: Bool = false) {
        guard controller != nil else { return }
        let timings = controller.timings
        let stage = explicit ?? (timings.firstCandidatesMs != nil ? "candidates" : timings.engineReadyMs != nil ? "engine" : nil)
        health.record(stage: stage, memoryMB: MemoryProbe.physFootprintMB(), now: Date())
        saveHealth(force: force || explicit != nil)
    }

    /// Small atomic write; at most every 2 s while typing so the record is fresh if the process is killed.
    private func saveHealth(force: Bool) {
        let now = Date()
        guard force || now.timeIntervalSince(healthSavedAt) > 2 else { return }
        healthSavedAt = now
        KeyboardHealthStore.save(health, in: groupContext)
    }

    open override func viewWillLayoutSubviews() {
        super.viewWillLayoutSubviews()
        heightConstraint?.constant = currentHeight()
        keyboardView.showsGlobeKey = needsInputModeSwitchKey
    }

    open override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        undelaySystemEdgeTouches()
        // In viewWillAppear the proxy can still describe the previous field (a password or code field elsewhere);
        // by now it describes this one. Hosts that never call textDidChange would otherwise keep the old verdict.
        recheckFieldPrivacy()
        if let willAppearAt { health.visible?.shownMs = Date().timeIntervalSince(willAppearAt) * 1000 }
        noteHealth(stage: "appeared")
        scheduleDiagnostics()
    }

    /// The AI row follows whether the field is private. Read again after the keyboard's own edits too, because
    /// silent hosts (WeChat) never report trait changes; a stale "private" verdict hid the AI until a restart.
    private func recheckFieldPrivacy() {
        guard controller != nil, let current = fieldTraits else { return }
        let traits = TextTraits(textDocumentProxy, hasText: Self.fieldHasText(textDocumentProxy))
        guard traits.isPrivate != current.isPrivate else { return }
        fieldTraits = traits
        ai?.start(traits: traits)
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
        proxy.hasText || !(proxy.documentContextBeforeInput ?? "").isEmpty || !(proxy.documentContextAfterInput ?? "").isEmpty
    }

    open override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        keyboardWentAway()
    }

    /// Hidden or in the background: drop what is being composed and close the session, which flushes and
    /// closes the user dictionary (another keyboard process may want it next).
    private func keyboardWentAway() {
        keyboardView?.cancelPendingLetters()
        keyboardView?.stopDeleteRepeat()
        keyboardView?.stopSpaceCursor()
        // Android commits the typed letters as composing text when the keyboard goes away; here the composition
        // lives in the keyboard, never in the host text, so it is discarded (docs/IOS_PLAN.md section 15).
        ai?.finish()
        controller?.deactivate()
        health.disappeared()
        saveHealth(force: true)
    }

    open override func didReceiveMemoryWarning() {
        super.didReceiveMemoryWarning()
        noteHealth(stage: "memoryWarning")
        controller.handleMemoryWarning()
    }

    open override func textDidChange(_ textInput: UITextInput?) {
        super.textDidChange(textInput)
        keyboardView?.returnKind = ReturnKeyKind(textDocumentProxy.returnKeyType ?? .default)
        fieldChanged(newField: false)
    }

    /// The caret moved or the selection changed: a composition that was typed elsewhere is dropped.
    open override func selectionDidChange(_ textInput: UITextInput?) {
        super.selectionDidChange(textInput)
        fieldChanged(newField: false)
    }

    /// The host changed something (a new field, a moved caret, other traits): the keyboard reads the field again.
    private func fieldChanged(newField: Bool) {
        guard let controller else { return }
        let proxy = textDocumentProxy
        let before = proxy.documentContextBeforeInput
        let after = proxy.documentContextAfterInput
        let traits = TextTraits(proxy, hasText: Self.fieldHasText(proxy))
        let identifier = Self.documentIdentifier(of: proxy)
        if newField || identifier != documentID || fieldTraits == nil {
            if let previous = documentID, previous != identifier {
                keyboardView?.cancelPendingLetters()
                keyboardView?.stopSpaceCursor()
                controller.hostInputContextChanged()
            }
            documentID = identifier
            fieldTraits = traits
            controller.setTraits(traits, contextBefore: before, contextAfter: after)
            keyboardView?.setNeedsLayout()
            ai?.start(traits: traits)
            return
        }
        controller.hostContextChanged(traits: traits, contextBefore: before, contextAfter: after)
        // Whether the field is private is what the AI row cares about; an empty field filling up is not a new field.
        let privacyChanged = traits.isPrivate != fieldTraits?.isPrivate
        fieldTraits = traits
        if privacyChanged {
            ai?.start(traits: traits)
        } else {
            ai?.hostContextChanged()
        }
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
        // Both AI correction and the assistant off: the AI row and its buttons go away.
        let showsAi = config.enabled || config.assistantEnabled
        if keyboardView.showsAiBar != showsAi {
            keyboardView.showsAiBar = showsAi
            heightConstraint?.constant = currentHeight()
        }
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
        let settings = UIMenu(title: "AI 设置", children: [
            UIMenu(title: "AI 增强", children: modes), UIMenu(title: "当前 Policy", children: policies),
            UIAction(title: "重置 AI 请求", attributes: hasFullAccess ? [] : .disabled) { [weak self] _ in self?.changeTools { _ in } },
        ])
        keyboardView.aiBar.settingsMenu = settings
        // The ⋯ key opens the function page (tiles with icons, as on Android); its AI 设置 tile keeps this menu.
        keyboardView.toolsSettingsMenu = settings
        keyboardView.toolsTraditional = config.traditional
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
        if !controller.state.traits.isPrivate, let raw = controller.draftInput, !raw.isEmpty,
           let document = Self.documentIdentifier(of: textDocumentProxy) {
            Self.draft = Draft(document: document, before: textDocumentProxy.documentContextBeforeInput?.suffix(64).hashValue,
                               after: textDocumentProxy.documentContextAfterInput?.prefix(64).hashValue, raw: raw, date: Date())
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
        Self.draft = nil
        guard Date().timeIntervalSince(draft.date) < 120, !controller.state.traits.isPrivate,
              Self.documentIdentifier(of: textDocumentProxy) == draft.document, textDocumentProxy.documentContextBeforeInput?.suffix(64).hashValue == draft.before,
              textDocumentProxy.documentContextAfterInput?.prefix(64).hashValue == draft.after, controller.isChineseMode else { return }
        for character in draft.raw { controller.tapCharacter(String(character)) }
    }

    private func perform(_ tool: KeyboardTool) {
        switch tool {
        case .assistant: controller.aiAssistantTapped()
        case .emoji: controller.aiEmojiTapped()
        case .script:
            if hasFullAccess { changeTools { $0.traditional.toggle() } }
            else { localTraditional.toggle(); toolsConfig.traditional = localTraditional; applyTools() }
        case .clipboard:
            if hasFullAccess, let text = UIPasteboard.general.string { controller.paste(text) }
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
        // are read from the group and the dictionary is exported there as text when the engine is idle.
        if let legacy = directories.legacyUser {
            let result = UserDictionaryMigration.migrate(from: legacy, to: directories.user)
            if result != .notNeeded { lastMigration = result.summary }
        }
        RimeInstallation.prepare(userDirectory: directories.user, syncDirectory: directories.syncExport)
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
            // After the keyboard died on screen with the model loaded, it starts without it for a while.
            if kind == .wanxiang, settings.grammarEnabled, !health.grammarPaused(now: Date()),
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
        grammarLoaded = grammarRevision != nil
        let configuration = RimeServiceConfiguration(
            sharedDataDirectory: shared.path, userDataDirectory: directories.user.path,
            modules: grammarRevision == nil ? RimeEngine.minimalModules : ["default", "octagram"],
            schemaID: schema, stagingDirectory: staging?.path, assetRevision: grammarRevision, userDictionarySchema: schema, exportSnapshotOnIdle: directories.syncExport != nil)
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
            self.noteHealth()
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
