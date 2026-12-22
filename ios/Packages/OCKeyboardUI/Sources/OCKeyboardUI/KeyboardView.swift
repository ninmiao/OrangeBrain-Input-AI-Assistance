// SPDX-License-Identifier: GPL-3.0-or-later
import OCCore
import OCRime
import UIKit

/// The whole keyboard: composition row, candidate bar and the key area. It is a plain
/// UIView so that the extension and the test host (as a text view's inputView) share it.
public final class KeyboardView: UIView {
    public let controller: KeyboardController

    /// Our own globe key is drawn only when the system asks for one
    /// (`UIInputViewController.needsInputModeSwitchKey`). Target / action of that key
    /// are set by the view controller (`handleInputModeList(from:with:)`).
    public var showsGlobeKey = false { didSet { if showsGlobeKey != oldValue { reloadLayoutIfNeeded() } } }
    /// The 1-0 row above qwerty (setting in the app, on by default).
    public var numberRowEnabled = true {
        didSet {
            guard numberRowEnabled != oldValue else { return }
            reloadLayoutIfNeeded()
            invalidateIntrinsicContentSize()
            setNeedsLayout()
        }
    }
    public var returnKind: ReturnKeyKind = .standard { didSet { if returnKind != oldValue { reloadLayoutIfNeeded() } } }
    public weak var globeTarget: AnyObject?
    public var globeAction: Selector?
    /// Haptics need Full Access in a keyboard extension.
    public var hapticsEnabled = false { didSet { if hapticsEnabled { impact.prepare() } } }

    public var onDismiss: (() -> Void)?
    public var swipeToDismiss = true
    private let dismissButton = UIButton(type: .system)
    private enum SpaceTouch {
        case pending(origin: CGPoint, location: CGPoint)
        case dragging(x: CGFloat, target: KeyboardController.CursorTarget)
    }
    private var spaceTouch: SpaceTouch?
    private weak var spaceKey: KeyButton?
    private var spaceTimer: Timer?
    private var isMovingCursor: Bool {
        if case .dragging? = spaceTouch { return true }
        return false
    }

    private var lightAccent = AccentPalette.tabby.light, darkAccent = AccentPalette.tabby.dark
    public func setAccents(light: String, dark: String) {
        lightAccent = AccentPalette.color(light).light
        darkAccent = AccentPalette.color(dark).dark
        for key in keyButtons where key.spec.action == .enter { key.setAccent(light: lightAccent, dark: darkAccent) }
    }

    public var soundEnabled = false
    public var popupEnabled = true
    public var heightOffset: CGFloat = 0 {
        didSet { if oldValue != heightOffset { invalidateIntrinsicContentSize(); setNeedsLayout() } }
    }

    private let compositionLabel = UILabel()
    private let separator = UIView()
    let aiBar = AiBarView()
    let toolsButton = UIButton(type: .system)
    /// Runs a function from the ⋯ page (set by the view controller).
    public var onTool: ((KeyboardTool) -> Void)?
    /// The AI 设置 tile's native menu (AI mode, Policy, reset).
    var toolsSettingsMenu: UIMenu? { didSet { toolsPanel?.settingsMenu = toolsSettingsMenu } }
    public var toolsTraditional = false { didSet { toolsPanel?.setTraditional(toolsTraditional) } }
    /// The ⋯ function page, created on first use.
    private var toolsPanel: ToolsPanelView?
    var isToolsPageOpen: Bool { toolsPanel.map { !$0.isHidden } ?? false }
    private let expandButton = UIButton(type: .system)
    /// Created when first needed: a hidden collection view and text view still cost memory in the keyboard process.
    private var gridView: CandidateGridView?
    private var textPanel: AiTextPanel?
    private var gridOpen = false
    private let candidateLayout = UICollectionViewFlowLayout()
    private lazy var candidateView = UICollectionView(frame: .zero, collectionViewLayout: candidateLayout)
    private var keyButtons: [KeyButton] = []
    private var letterTaps = LetterTapOrder<String>(maximumWait: 0.045)
    private var letterTimer: Timer?
    private var letterDocument: UUID?
    private var renderedLayout: KeyboardLayout?
    private var rows: [[RowItem]] = []
    private var candidates: [RimeCandidate] = []
    private var highlighted = 0
    private var popup: UILabel?
    private var deleteTimer: Timer?
    private weak var heldKey: KeyButton?
    private var returnHeldToDelete = false
    private let impact = UIImpactFeedbackGenerator(style: .light)

    // MARK: sizes

    struct Metrics {
        let top: CGFloat, composition: CGFloat, candidates: CGFloat, aiBar: CGFloat, keysGap: CGFloat
        let keyHeight: CGFloat, rowGap: CGFloat, keyGap: CGFloat, side: CGFloat, bottom: CGFloat
        /// Height with `rows` key rows (5 with the number row on the letters panel, otherwise 4).
        func height(rows: Int) -> CGFloat {
            top + composition + candidates + aiBar + keysGap + CGFloat(rows) * keyHeight + CGFloat(rows - 1) * rowGap + bottom
        }
        /// Where the first key row starts.
        var keysTop: CGFloat { top + composition + candidates + aiBar + keysGap }
        var expandWidth: CGFloat { 34 }
    }

    /// `aiBar: false` drops the AI row entirely (both AI correction and the assistant are off).
    static func metrics(landscape: Bool, aiBar: Bool = true) -> Metrics {
        landscape
            ? Metrics(top: 3, composition: 12, candidates: 28, aiBar: aiBar ? 24 : 0, keysGap: 3, keyHeight: 30, rowGap: 4, keyGap: 5, side: 4, bottom: 3)
            : Metrics(top: 4, composition: 18, candidates: 40, aiBar: aiBar ? 30 : 0, keysGap: 6, keyHeight: 40, rowGap: 8, keyGap: 6, side: 3, bottom: 8)
    }

    /// The keyboard has one height in every panel: the one with the number row (when it is on) or
    /// without it; panels with fewer rows get taller keys.
    public static func preferredHeight(landscape: Bool, numberRow: Bool = true, aiBar: Bool = true) -> CGFloat {
        metrics(landscape: landscape, aiBar: aiBar).height(rows: numberRow ? 5 : 4)
    }

    /// Whether the AI row (suggestions and its tool buttons) is shown. The tools stay reachable from the tools menu.
    public var showsAiBar = true {
        didSet {
            guard showsAiBar != oldValue else { return }
            aiBar.isHidden = !showsAiBar
            invalidateIntrinsicContentSize()
            setNeedsLayout()
        }
    }

    private var isLandscape: Bool { traitCollection.verticalSizeClass == .compact }

    /// The lightest fill that still receives touches in a keyboard extension (fully clear pixels pass them on).
    static let touchableClear = UIColor(white: 0, alpha: 0.015)

    // MARK: setup

    public init(controller: KeyboardController) {
        self.controller = controller
        super.init(frame: CGRect(x: 0, y: 0, width: 390, height: Self.preferredHeight(landscape: false)))
        clipsToBounds = true
        backgroundColor = KeyboardTheme.background
        autoresizingMask = [.flexibleWidth]
        accessibilityIdentifier = "oc.keyboard"

        compositionLabel.font = KeyboardTheme.compositionFont
        compositionLabel.textColor = KeyboardTheme.secondaryText
        compositionLabel.accessibilityIdentifier = "oc.composition"
        addSubview(compositionLabel)
        toolsButton.setImage(FunctionIcon.image("ellipsis.circle"), for: .normal)
        toolsButton.accessibilityIdentifier = "oc.tools"
        toolsButton.accessibilityLabel = "输入法功能与设置"
        toolsButton.addAction(UIAction { [weak self] _ in self?.openToolsPage() }, for: .touchUpInside)
        toolsButton.tintColor = KeyboardTheme.secondaryText
        addSubview(toolsButton)
        dismissButton.setImage(FunctionIcon.image("keyboard.chevron.compact.down"), for: .normal)
        dismissButton.tintColor = KeyboardTheme.secondaryText
        dismissButton.accessibilityIdentifier = "oc.hide"
        dismissButton.accessibilityLabel = "收起键盘"
        dismissButton.addAction(UIAction { [weak self] _ in self?.onDismiss?() }, for: .touchUpInside)
        addSubview(dismissButton)
        for direction in [UISwipeGestureRecognizer.Direction.left, .right] {
            let swipe = UISwipeGestureRecognizer(target: self, action: #selector(dismissSwiped))
            swipe.direction = direction
            swipe.delegate = self
            addGestureRecognizer(swipe)
        }

        candidateLayout.scrollDirection = .horizontal
        candidateLayout.minimumLineSpacing = 0
        candidateLayout.minimumInteritemSpacing = 0
        candidateLayout.sectionInset = UIEdgeInsets(top: 0, left: 4, bottom: 0, right: 4)
        candidateView.backgroundColor = .clear
        candidateView.showsHorizontalScrollIndicator = false
        candidateView.dataSource = self
        candidateView.delegate = self
        candidateView.register(CandidateCell.self, forCellWithReuseIdentifier: CandidateCell.reuseIdentifier)
        candidateView.accessibilityIdentifier = "oc.candidates"
        addSubview(candidateView)

        separator.backgroundColor = KeyboardTheme.separator
        addSubview(separator)

        addSubview(aiBar)
        aiBar.onItem = { [weak controller] index in controller?.aiItemTapped(index) }
        aiBar.onAssistant = { [weak controller] in controller?.aiAssistantTapped() }
        aiBar.onEmoji = { [weak controller] in controller?.aiEmojiTapped() }
        aiBar.onCancel = { [weak controller] in controller?.aiCancelTapped() }

        expandButton.setImage(FunctionIcon.image("chevron.down"), for: .normal)
        expandButton.tintColor = KeyboardTheme.secondaryText
        expandButton.accessibilityIdentifier = "oc.expand"
        expandButton.accessibilityLabel = "展开候选"
        expandButton.addTarget(self, action: #selector(toggleGrid), for: .touchUpInside)
        expandButton.isHidden = true
        addSubview(expandButton)


        controller.onChange = { [weak self] state in self?.render(state) }
        render(controller.state)
    }

    public required init?(coder: NSCoder) { fatalError("not used") }

    deinit {
        deleteTimer?.invalidate()
        spaceTimer?.invalidate()
    }

    // MARK: rendering

    private func currentLayout() -> KeyboardLayout {
        let state = controller.state
        var traits = state.traits
        if state.isComposing { traits.hasText = true }
        return KeyboardLayout(panel: state.panel, mode: state.mode, shift: state.shift,
                              returnKind: returnKind, showGlobe: showsGlobeKey, numberRow: numberRowEnabled, traits: traits)
    }

    private func render(_ state: KeyboardState) {
        renderComposition(state)
        let candidatesChanged = state.candidates != candidates
        let highlightChanged = state.highlighted != highlighted
        candidates = state.candidates
        highlighted = state.highlighted
        if candidatesChanged {
            candidateView.reloadData()
            candidateView.setContentOffset(.zero, animated: false)
        } else if highlightChanged {
            candidateView.reloadData()
        }
        // The expand key exists while there are candidates; the grid closes with them.
        if expandButton.isHidden != candidates.isEmpty {
            expandButton.isHidden = candidates.isEmpty
            setNeedsLayout()
        }
        if candidates.isEmpty && gridOpen { closeGrid() }
        if gridOpen { gridView?.candidates = state.moreCandidates ?? candidates }
        if state.ai != aiBar.state {
            aiBar.apply(state.ai)
            if let index = state.ai.expandedIndex, state.ai.items.indices.contains(index) {
                presentTextPanel().show(item: state.ai.items[index], index: index)
            } else {
                textPanel?.isHidden = true
            }
        }
        reloadLayoutIfNeeded()
    }

    private func renderComposition(_ state: KeyboardState) {
        let text = state.isComposing ? state.composition : (state.notice ?? state.englishPreview)
        var displayed = text
        if state.isComposing, let cursor = state.compositionCursor, (0...text.count).contains(cursor),
           isMovingCursor || cursor < text.count {
            displayed.insert("▏", at: text.index(text.startIndex, offsetBy: cursor))
        }
        if compositionLabel.text != displayed {
            compositionLabel.text = displayed
            compositionLabel.accessibilityLabel = text.isEmpty ? nil : text
        }
    }

    @objc private func toggleGrid() {
        feedback()
        if gridOpen { closeGrid() } else { openGrid() }
    }

    private func presentGrid() -> CandidateGridView {
        if let gridView { return gridView }
        let grid = CandidateGridView()
        grid.onSelect = { [weak self] index in
            guard let self else { return }
            self.feedback()
            self.settlePendingLetters()
            self.controller.selectCandidate(at: index)
            self.closeGrid()
        }
        addSubview(grid)
        gridView = grid
        return grid
    }

    /// Shows the ⋯ function page over the whole keyboard (Android: the switch window).
    public func openToolsPage() {
        feedback()
        if gridOpen { closeGrid() }
        let panel: ToolsPanelView
        if let toolsPanel { panel = toolsPanel } else {
            panel = ToolsPanelView()
            panel.onClose = { [weak self] in self?.closeToolsPage() }
            panel.onTool = { [weak self] tool in
                self?.closeToolsPage()
                self?.onTool?(tool)
            }
            panel.settingsMenu = toolsSettingsMenu
            addSubview(panel)
            toolsPanel = panel
        }
        panel.setTraditional(toolsTraditional)
        cancelPendingLetters()
        stopDeleteRepeat()
        stopSpaceCursor()
        bringSubviewToFront(panel)
        // The page has no fill of its own (an opaque one would draw a hard rectangle over the iOS 26 rounded
        // keyboard surface): everything underneath fades out instead and comes back on close.
        for view in subviews where view !== panel { view.alpha = 0 }
        panel.isHidden = false
        setNeedsLayout()
        layoutIfNeeded()
    }

    public func closeToolsPage() {
        guard let panel = toolsPanel, !panel.isHidden else { return }
        panel.isHidden = true
        for view in subviews where view !== panel { view.alpha = 1 }
    }

    private func presentTextPanel() -> AiTextPanel {
        if let textPanel { return textPanel }
        let panel = AiTextPanel()
        panel.onAdopt = { [weak controller] index in controller?.aiAdoptTapped(index) }
        panel.onClose = { [weak controller] in controller?.aiDismissExpanded() }
        addSubview(panel)
        textPanel = panel
        setNeedsLayout()
        return panel
    }

    private func openGrid() {
        guard !candidates.isEmpty else { return }
        gridOpen = true
        let grid = presentGrid()
        grid.candidates = candidates
        grid.isHidden = false
        controller.expandCandidates()
        expandButton.setImage(FunctionIcon.image("chevron.up"), for: .normal)
        expandButton.accessibilityLabel = "收起候选"
        setNeedsLayout()
    }

    private func closeGrid() {
        gridOpen = false
        gridView?.isHidden = true
        controller.collapseCandidates()
        expandButton.setImage(FunctionIcon.image("chevron.down"), for: .normal)
        expandButton.accessibilityLabel = "展开候选"
    }

    private func reloadLayoutIfNeeded() {
        let layout = currentLayout()
        if let old = renderedLayout, old.panel == layout.panel, old.mode == layout.mode, old.showGlobe == layout.showGlobe,
           old.numberRow == layout.numberRow, old.traits.layout == layout.traits.layout,
           old.traits.forcesEnglish == layout.traits.forcesEnglish {
            if old.shift == layout.shift, old.returnKind == layout.returnKind, old.traits.returnEnabled == layout.traits.returnEnabled { return }
            // Same keys in the same places, only some titles differ (capitals, caps lock, the
            // return key): retitle the existing buttons instead of replacing them.
            let specs = layout.rows.flatMap { $0 }.compactMap { item -> KeySpec? in
                if case .key(let spec) = item { return spec }
                return nil
            }
            if specs.count == keyButtons.count {
                renderedLayout = layout
                rows = layout.rows
                for (button, spec) in zip(keyButtons, specs) { button.update(spec) }
                return
            }
        }
        cancelPendingLetters()
        renderedLayout = layout
        rows = layout.rows
        stopSpaceCursor()
        keyButtons.forEach { $0.removeFromSuperview() }
        keyButtons = []
        for row in rows {
            for item in row {
                guard case .key(let spec) = item else { continue }
                let button = KeyButton(spec: spec)
                if spec.action == .enter { button.setAccent(light: lightAccent, dark: darkAccent) }
                wire(button)
                addSubview(button)
                keyButtons.append(button)
            }
        }
        // The grid and the text panel stay above the keys.
        if let gridView { bringSubviewToFront(gridView) }
        if let textPanel { bringSubviewToFront(textPanel) }
        setNeedsLayout()
    }

    private func wire(_ button: KeyButton) {
        let spec = button.spec
        button.onTouchDown = { [weak self] key, location in self?.touchDown(key, at: location) ?? false }
        button.onTouchUp = { [weak self] key in self?.touchUp(key) }
        button.onTouchCancelled = { [weak self] key in
            guard let self, self.isPlainLetter(key) else { return }
            self.dispatchLetters(self.letterTaps.cancel(key.spec.id))
        }
        switch spec.action {
        case .delete:
            break   // acts on touch down and repeats while held
        case .space:
            button.onTouchMove = { [weak self] point in self?.trackSpace(at: point) }
            button.onTap = { [weak self] _ in self?.handleKey(.space) }
            button.accessibilityHint = "长按后左右滑动移动光标"
        case .enter:
            button.onExit = { [weak self] in self?.stopDeleteRepeat() }
            button.onTap = { [weak self] _ in
                guard let self, !self.returnHeldToDelete else { return }
                self.handleKey(.enter)
            }
            button.accessibilityHint = "长按连续删除"
        case .globe:
            if let target = globeTarget, let action = globeAction {
                button.addTarget(target, action: action, for: .allTouchEvents)
            }
        default:
            button.onTap = { [weak self] key in
                guard let self else { return }
                if self.isPlainLetter(key) {
                    let now = ProcessInfo.processInfo.systemUptime
                    self.dispatchLetters(self.letterTaps.expire(at: now) + self.letterTaps.finish(key.spec.id, at: now))
                } else {
                    self.handleKey(key.spec.action, timestamp: key.lastTouchTimestamp)
                }
            }
        }
    }

    private func isPlainLetter(_ key: KeyButton) -> Bool { letterIndex(key) != nil }

    /// 0...25 for a letter of the letters panel.
    private func letterIndex(_ key: KeyButton) -> Int? {
        guard controller.state.panel == .letters, case .character(let text) = key.spec.action,
              let value = text.utf8.first, text.utf8.count == 1 else { return nil }
        let lower = value | 32
        return (97...122).contains(lower) ? Int(lower) - 97 : nil
    }

    private func tapCosts(_ key: KeyButton) -> LetterTapCosts? {
        guard let point = key.touchDown, let hit = letterIndex(key) else { return nil }
        var centers = [CGPoint?](repeating: nil, count: 26)
        for other in keyButtons {
            if let index = letterIndex(other) { centers[index] = CGPoint(x: other.frame.midX, y: other.frame.midY) }
        }
        return LetterTap.costs(hit: hit, at: point, centers: centers)
    }

    private func dispatchLetters(_ ids: [String]) {
        guard letterDocument == controller.cursorTarget.document else {
            cancelPendingLetters()
            return
        }
        for id in ids {
            guard letterDocument == controller.cursorTarget.document else { break }
            guard let key = keyButtons.first(where: { $0.spec.id == id }), isPlainLetter(key) else { continue }
            controller.handle(key.spec.action, timestamp: key.lastTouchTimestamp, tap: tapCosts(key))
        }
        letterTimer?.invalidate()
        letterTimer = nil
        if let deadline = letterTaps.deadline {
            let remaining = max(deadline - ProcessInfo.processInfo.systemUptime, 0)
            let timer = Timer(timeInterval: remaining, repeats: false) { [weak self] _ in
                guard let self else { return }
                self.dispatchLetters(self.letterTaps.expire(at: ProcessInfo.processInfo.systemUptime))
            }
            RunLoop.main.add(timer, forMode: .common)
            letterTimer = timer
        }
    }

    private func settlePendingLetters() {
        // Confirmed letters precede a control. A finger still down may not add
        // new text after the control has changed the composition or destination.
        for key in keyButtons where key.isTracking && isPlainLetter(key) { key.consumeTap() }
        dispatchLetters(letterTaps.settle())
    }

    func cancelPendingLetters() { cancelPendingLetters(except: nil) }

    private func cancelPendingLetters(except startingKey: KeyButton?) {
        for key in keyButtons where key !== startingKey && key.isTracking && isPlainLetter(key) { key.consumeTap() }
        _ = letterTaps.settle()
        letterTimer?.invalidate()
        letterTimer = nil
    }

    private func handleKey(_ action: KeyAction, timestamp: TimeInterval = ProcessInfo.processInfo.systemUptime) {
        settlePendingLetters()
        controller.handle(action, timestamp: timestamp)
    }

    @objc private func dismissSwiped() {
        guard !isMovingCursor else { return }
        cancelPendingLetters()
        onDismiss?()
    }

    private func startSpaceHold(_ key: KeyButton, at point: CGPoint) {
        finishSpaceTouch()
        spaceKey = key
        spaceTouch = .pending(origin: point, location: point)
        let timer = Timer(fire: Date(timeIntervalSinceNow: 0.35), interval: 0, repeats: false) { [weak self] _ in
            self?.activateSpaceCursor()
        }
        RunLoop.main.add(timer, forMode: .common)
        spaceTimer = timer
    }

    private func activateSpaceCursor() {
        spaceTimer = nil
        guard let key = spaceKey, key.window != nil, key.isTracking,
              case .pending(_, let location)? = spaceTouch else { return }
        settlePendingLetters()
        spaceTouch = .dragging(x: location.x, target: controller.cursorTarget)
        key.consumeTap()
        for other in keyButtons where other !== key && other.isTracking { other.consumeTap() }
        stopDeleteRepeat()
        hidePopup()
        renderComposition(controller.state)
        feedback()
    }

    private func trackSpace(at point: CGPoint) {
        switch spaceTouch {
        case .pending(let origin, _):
            let dx = point.x - origin.x
            let dy = point.y - origin.y
            if dx * dx + dy * dy > 14 * 14 { finishSpaceTouch() }
            else { spaceTouch = .pending(origin: origin, location: point) }
        case .dragging(let x, let target):
            let step: CGFloat = 12
            let count = Int((point.x - x) / step)
            guard count != 0 else { return }
            spaceTouch = .dragging(x: x + CGFloat(count) * step, target: target)
            if !controller.moveCursor(by: count, target: target) { stopSpaceCursor() }
        case nil: break
        }
    }

    public func stopSpaceCursor() {
        spaceKey?.consumeTap()
        spaceKey?.isHighlighted = false
        finishSpaceTouch()
    }

    private func finishSpaceTouch() {
        let wasMoving = isMovingCursor
        spaceTouch = nil
        spaceKey = nil
        spaceTimer?.invalidate()
        spaceTimer = nil
        if wasMoving { renderComposition(controller.state) }
    }

    // MARK: feedback

    /// Haptics and the key click need Full Access in a keyboard extension (`hapticsEnabled`). The generator is
    /// prepared again after every tap so the next one has no latency.
    private func feedback() {
        if hapticsEnabled { impact.impactOccurred(); impact.prepare() }
        if soundEnabled { UIDevice.current.playInputClick() }
    }

    private func touchDown(_ key: KeyButton, at location: CGPoint?) -> Bool {
        guard !isMovingCursor else { return false }
        feedback()
        if isPlainLetter(key) {
            let document = controller.cursorTarget.document
            if document != letterDocument { cancelPendingLetters(except: key) }
            letterDocument = document
            letterTaps.begin(key.spec.id)
        }
        switch key.spec.action {
        case .delete:
            handleKey(.delete)
            startDeleteRepeat(key)
        case .enter:
            returnHeldToDelete = false
            startDeleteRepeat(key)
        case .space:
            if let location { startSpaceHold(key, at: location) }
        case .globe:
            cancelPendingLetters()
        case .character(let text) where popupEnabled && controller.state.panel == .letters && text.count == 1:
            showPopup(for: key, text: key.spec.title)   // what the key shows (capitals in Chinese mode)
        default:
            break
        }
        return true
    }

    private func touchUp(_ key: KeyButton) {
        if heldKey === key { stopDeleteRepeat() }
        if spaceKey === key { finishSpaceTouch() }
        hidePopup()
    }

    private func startDeleteRepeat(_ key: KeyButton) {
        stopDeleteRepeat()
        heldKey = key
        scheduleDeleteTimer(after: 0.45)
    }

    private func repeatDelete() {
        guard let key = heldKey, key.window != nil else { stopDeleteRepeat(); return }
        if key.spec.action == .enter { returnHeldToDelete = true }
        handleKey(.delete)
        scheduleDeleteTimer(after: 0.08)
    }

    /// In the common run loop modes: a timer in the default mode stops while UIKit tracks a touch.
    private func scheduleDeleteTimer(after interval: TimeInterval) {
        let timer = Timer(fire: Date(timeIntervalSinceNow: interval), interval: 0, repeats: false) { [weak self] _ in self?.repeatDelete() }
        RunLoop.main.add(timer, forMode: .common)
        deleteTimer = timer
    }

    /// Stops a held delete (the keyboard goes away or turns while a finger is down: no touch-up will come).
    public func stopDeleteRepeat() {
        heldKey = nil
        deleteTimer?.invalidate()
        deleteTimer = nil
    }

    private func showPopup(for key: KeyButton, text: String) {
        hidePopup()
        let label = UILabel()
        label.text = text
        label.font = UIFont.systemFont(ofSize: 34)
        label.textColor = KeyboardTheme.text
        label.textAlignment = .center
        label.backgroundColor = KeyboardTheme.key
        label.layer.cornerRadius = 8
        label.layer.masksToBounds = true
        let width = key.frame.width + 18
        var x = key.frame.midX - width / 2
        x = max(2, min(bounds.width - width - 2, x))
        label.frame = CGRect(x: x, y: max(0, key.frame.minY - 54), width: width, height: 52)
        label.isAccessibilityElement = false
        addSubview(label)
        popup = label
    }

    private func hidePopup() {
        popup?.removeFromSuperview()
        popup = nil
    }

    // MARK: layout

    public override var intrinsicContentSize: CGSize {
        CGSize(width: UIView.noIntrinsicMetric, height: Self.preferredHeight(landscape: isLandscape, numberRow: numberRowEnabled, aiBar: showsAiBar) + heightOffset)
    }

    public override func layoutSubviews() {
        super.layoutSubviews()
        let m = Self.metrics(landscape: isLandscape, aiBar: showsAiBar)
        let width = bounds.width
        // In landscape the notch and the home indicator reserve the sides: nothing is laid out under them.
        let left = safeAreaInsets.left
        let right = safeAreaInsets.right
        let usable = max(width - left - right, 0)
        let candidateTop = m.top + m.composition
        let bottom = candidateTop + m.candidates
        let control: CGFloat = 44
        let touchHeight = min(bottom, control)
        toolsButton.frame = CGRect(x: left, y: bottom - touchHeight, width: control, height: touchHeight)
        dismissButton.frame = CGRect(x: width - right - control, y: bottom - touchHeight, width: control, height: touchHeight)
        compositionLabel.frame = CGRect(x: left + control, y: m.top, width: max(usable - 2 * control, 0), height: m.composition)
        let expand = expandButton.isHidden ? 0 : m.expandWidth
        candidateView.frame = CGRect(x: left + control, y: candidateTop, width: max(usable - 2 * control - expand, 0), height: m.candidates)
        expandButton.frame = CGRect(x: width - right - control - m.expandWidth, y: candidateTop, width: m.expandWidth, height: m.candidates)
        let aiTop = candidateTop + m.candidates
        aiBar.frame = CGRect(x: left, y: aiTop, width: usable, height: m.aiBar)
        separator.frame = CGRect(x: 0, y: aiTop, width: width, height: 1 / max(traitCollection.displayScale, 1))

        // Letters, numbers and symbols share the same row geometry.
        let keysTop = m.keysTop
        let rowCount = max(rows.count, 1)
        let available = max(bounds.height - keysTop - m.bottom, 0)
        let keyHeight = max((available - CGFloat(rowCount - 1) * m.rowGap) / CGFloat(rowCount), 0)
        var y = keysTop
        var buttonIndex = 0
        for row in rows {
            let totalWeight = row.reduce(0) { $0 + $1.weight }
            let gaps = CGFloat(max(row.count - 1, 0)) * m.keyGap
            let unit = (usable - 2 * m.side - gaps) / totalWeight
            var x = left + m.side
            for item in row {
                let itemWidth = unit * item.weight
                if case .key = item {
                    keyButtons[buttonIndex].frame = CGRect(x: x, y: y, width: itemWidth, height: keyHeight).integral
                    buttonIndex += 1
                }
                x += itemWidth + m.keyGap
            }
            y += keyHeight + m.rowGap
        }

        // The candidate grid and the AI text panel cover everything under the candidate row.
        let coverTop = aiTop
        let cover = CGRect(x: left, y: coverTop, width: usable, height: max(bounds.height - coverTop, 0))
        gridView?.frame = cover
        textPanel?.frame = cover
        toolsPanel?.frame = CGRect(x: left, y: 0, width: usable, height: bounds.height)
    }

    public override func safeAreaInsetsDidChange() {
        super.safeAreaInsetsDidChange()
        stopSpaceCursor()
        setNeedsLayout()
    }

    public override func didMoveToWindow() {
        super.didMoveToWindow()
        if window == nil { stopSpaceCursor(); closeToolsPage() }
    }

    public override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        let hit = super.hitTest(point, with: event)
        if isMovingCursor { return hit == nil ? nil : self }
        guard hit === self, !gridOpen, textPanel?.isHidden != false, !isToolsPageOpen else { return hit }

        // No dead zones in the key area (same rule as AOSP LatinIME hit boxes):
        // a seam, a corner between four keys, a row indent or the side margin
        // belongs to the key whose rectangle is nearest. Toolbars and key faces
        // keep their UIKit hit-test result.
        let m = Self.metrics(landscape: isLandscape, aiBar: showsAiBar)
        guard point.y >= m.keysTop - m.rowGap,
              let nearest = Self.nearestKey(to: point, in: keyButtons.filter { $0.isEnabled && !$0.isHidden }) else { return hit }
        return nearest
    }

    /// The view whose frame is closest to `point` by edge distance (so wide keys such as space are not penalised).
    static func nearestKey<V: UIView>(to point: CGPoint, in views: [V]) -> V? {
        views.min { distance(point, $0.frame) < distance(point, $1.frame) }
    }

    static func distance(_ point: CGPoint, _ rect: CGRect) -> CGFloat {
        let dx = max(rect.minX - point.x, 0, point.x - rect.maxX)
        let dy = max(rect.minY - point.y, 0, point.y - rect.maxY)
        return dx * dx + dy * dy
    }

    public override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        if previousTraitCollection?.verticalSizeClass != traitCollection.verticalSizeClass {
            cancelPendingLetters()
            invalidateIntrinsicContentSize()
            stopDeleteRepeat()
            stopSpaceCursor()
            setNeedsLayout()
        }
        if previousTraitCollection?.hasDifferentColorAppearance(comparedTo: traitCollection) != false {
            candidateView.reloadData()
        }
    }
}

// MARK: candidate bar

extension KeyboardView: UICollectionViewDataSource, UICollectionViewDelegateFlowLayout {
    public func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        candidates.count
    }

    public func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        let cell = collectionView.dequeueReusableCell(withReuseIdentifier: CandidateCell.reuseIdentifier, for: indexPath)
        if let cell = cell as? CandidateCell {
            cell.configure(candidates[indexPath.item], highlighted: indexPath.item == highlighted, index: indexPath.item)
        }
        return cell
    }

    public func collectionView(_ collectionView: UICollectionView, layout collectionViewLayout: UICollectionViewLayout,
                               sizeForItemAt indexPath: IndexPath) -> CGSize {
        CGSize(width: CandidateCell.width(for: candidates[indexPath.item]), height: collectionView.bounds.height)
    }

    public func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        feedback()
        settlePendingLetters()
        controller.selectCandidate(at: indexPath.item)
    }
}

final class CandidateCell: UICollectionViewCell {
    static let reuseIdentifier = "candidate"
    private let label = UILabel()

    override init(frame: CGRect) {
        super.init(frame: frame)
        contentView.layer.cornerRadius = 6
        contentView.layer.cornerCurve = .continuous
        label.textAlignment = .center
        contentView.addSubview(label)
        isAccessibilityElement = true
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    override func layoutSubviews() {
        super.layoutSubviews()
        label.frame = contentView.bounds
    }

    static func attributed(_ candidate: RimeCandidate) -> NSAttributedString {
        let result = NSMutableAttributedString(string: candidate.text, attributes: [
            .font: KeyboardTheme.candidateFont, .foregroundColor: KeyboardTheme.text,
        ])
        // The reading of a phrase repeats what the composition row shows; only a single character
        // keeps it (你 nǐ), which is what tells homophones apart.
        if !candidate.comment.isEmpty, candidate.text.count == 1 {
            result.append(NSAttributedString(string: " " + candidate.comment, attributes: [
                .font: KeyboardTheme.commentFont, .foregroundColor: KeyboardTheme.secondaryText,
            ]))
        }
        return result
    }

    static func width(for candidate: RimeCandidate) -> CGFloat {
        ceil(attributed(candidate).size().width) + 22
    }

    func configure(_ candidate: RimeCandidate, highlighted: Bool, index: Int, identifierPrefix: String = "oc.candidate.") {
        label.attributedText = Self.attributed(candidate)
        contentView.backgroundColor = highlighted ? KeyboardTheme.candidateHighlight : .clear
        accessibilityIdentifier = identifierPrefix + String(index)
        accessibilityLabel = candidate.text
        accessibilityTraits = highlighted ? [.button, .selected] : .button
    }
}

/// `UIDevice.playInputClick()` plays the system key click only when a superview of the touched view says clicks
/// are wanted (and the person has keyboard clicks switched on in Settings).
extension KeyboardView: UIInputViewAudioFeedback {
    public var enableInputClicksWhenVisible: Bool { true }
}


extension KeyboardView: UIGestureRecognizerDelegate {
    public func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        guard let swipe = gestureRecognizer as? UISwipeGestureRecognizer, swipeToDismiss, !isMovingCursor, !gridOpen,
              textPanel?.isHidden != false, let key = touch.view as? KeyButton else { return false }
        switch key.spec.action {
        case .character, .literal, .urlShortcut, .shift, .panel: break
        default: return false
        }
        let x = touch.location(in: self).x
        let edge: CGFloat = 30
        return swipe.direction == .right ? x <= safeAreaInsets.left + edge : x >= bounds.width - safeAreaInsets.right - edge
    }
}
