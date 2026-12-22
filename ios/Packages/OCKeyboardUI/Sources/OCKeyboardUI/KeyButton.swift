// SPDX-License-Identifier: GPL-3.0-or-later
import UIKit

/// One key: a rounded rectangle with a title or an SF Symbol. Highlights while pressed
/// and reports touch-down (for the popup and haptics) and a completed tap.
final class KeyButton: UIControl {
    private(set) var spec: KeySpec
    var onTouchDown: ((KeyButton, CGPoint?) -> Bool)?
    var onTouchMove: ((CGPoint) -> Void)?
    var onExit: (() -> Void)?
    var onTouchUp: ((KeyButton) -> Void)?
    var onTouchCancelled: ((KeyButton) -> Void)?
    var onTap: ((KeyButton) -> Void)?
    /// When the touch of the last completed tap happened (system uptime, the clock of UITouch).
    /// Double taps are measured with it: it does not drift when the main thread is busy.
    private(set) var lastTouchTimestamp: TimeInterval = ProcessInfo.processInfo.systemUptime
    /// Where the finger came down, in the keyboard's coordinates; `nil` without a finger.
    private(set) var touchDown: CGPoint?
    private var tapConsumed = false

    private var accent = KeyboardTheme.dynamic(light: 0xE58B42, dark: 0xF5AC69)
    private var onAccent = UIColor.black
    func setAccent(light: UInt32, dark: UInt32) {
        accent = KeyboardTheme.dynamic(light: light, dark: dark)
        onAccent = KeyboardTheme.dynamic(light: KeyboardTheme.onAccent(light), dark: KeyboardTheme.onAccent(dark))
        configureContent()
    }
    private let label = UILabel()
    private let imageView = UIImageView()

    var fillColor: UIColor { baseColor }

    private var baseColor: UIColor {
        switch spec.style {
        case .normal: return KeyboardTheme.key
        case .modifier: return KeyboardTheme.modifier
        case .accent: return accent
        }
    }

    private var pressedColor: UIColor {
        switch spec.style {
        case .normal: return KeyboardTheme.keyPressed
        case .modifier: return KeyboardTheme.modifierPressed
        case .accent: return accent.withAlphaComponent(0.75)
        }
    }

    init(spec: KeySpec) {
        self.spec = spec
        super.init(frame: .zero)
        layer.cornerRadius = KeyboardTheme.keyCornerRadius
        layer.cornerCurve = .continuous
        layer.masksToBounds = false
        backgroundColor = baseColor

        // A one-point shadow underneath, as on the system keyboard. It is the layer's own shadow,
        // drawn behind the key face (a sublayer would be drawn over the face).
        layer.shadowOffset = CGSize(width: 0, height: 1)
        layer.shadowRadius = 0
        layer.shadowOpacity = 1
        layer.shadowColor = KeyboardTheme.keyShadow.cgColor

        isAccessibilityElement = true
        accessibilityTraits = [.keyboardKey, .button]
        accessibilityIdentifier = "oc.key." + spec.id
        configureContent()
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    private func configureContent() {
        let tint: UIColor = spec.style == .accent ? onAccent : KeyboardTheme.text
        if label.superview == nil {
            label.textAlignment = .center
            label.adjustsFontSizeToFitWidth = true
            label.minimumScaleFactor = 0.6
            label.isUserInteractionEnabled = false
            imageView.contentMode = .center
            imageView.isUserInteractionEnabled = false
            addSubview(label)
            addSubview(imageView)
        }
        accessibilityIdentifier = "oc.key." + spec.id
        if spec.title.hasPrefix("sf:") {
            let name = String(spec.title.dropFirst(3))
            imageView.image = FunctionIcon.image(name)
            imageView.tintColor = tint
            imageView.isHidden = false
            label.isHidden = true
            accessibilityLabel = Self.accessibilityName(for: name)
        } else {
            label.text = spec.title
            label.textColor = tint
            label.font = spec.style == .normal && spec.title.count == 1 ? KeyboardTheme.keyFont : KeyboardTheme.modifierFont
            if spec.id == "language" { label.font = UIFont.systemFont(ofSize: 18, weight: .medium) }
            label.isHidden = false
            imageView.isHidden = true
            accessibilityLabel = spec.title
        }
        backgroundColor = isHighlighted ? pressedColor : baseColor
        // A disabled return key is only drawn dimmed: it still takes taps (KeyboardController.tapReturn).
        isEnabled = spec.enabled || spec.action == .enter
        alpha = spec.enabled ? 1 : 0.4
    }

    /// Gives the key another title, symbol or colour without recreating it: shift, caps lock
    /// and the return key change often, and replacing thirty views on every capital letter
    /// is slow and can swallow a touch that is just arriving.
    func update(_ newSpec: KeySpec) {
        guard newSpec != spec else { return }
        spec = newSpec
        configureContent()
        setNeedsLayout()
    }

    private static func accessibilityName(for symbol: String) -> String {
        switch symbol {
        case "shift", "shift.fill": return "shift"
        case "capslock.fill": return "caps lock"
        case "delete.left": return "delete"
        case "globe": return "next keyboard"
        case "return.left": return "return"
        default: return symbol
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        label.frame = bounds.insetBy(dx: 2, dy: 2)
        imageView.frame = bounds
        layer.shadowPath = UIBezierPath(roundedRect: bounds, cornerRadius: KeyboardTheme.keyCornerRadius).cgPath
    }

    override var isHighlighted: Bool {
        didSet { backgroundColor = isHighlighted ? pressedColor : baseColor }
    }

    /// Re-applies dynamic colours after a light / dark change.
    func refreshColors() {
        backgroundColor = isHighlighted ? pressedColor : baseColor
        layer.shadowColor = KeyboardTheme.keyShadow.cgColor
    }

    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        refreshColors()
    }

    // MARK: touches

    func consumeTap() { tapConsumed = true }

    override func beginTracking(_ touch: UITouch, with event: UIEvent?) -> Bool {
        tapConsumed = false
        touchDown = touch.location(in: superview)
        guard onTouchDown?(self, touchDown) != false else { return false }
        isHighlighted = true
        return true
    }

    /// The finger is still on the key or close to it. A tap in the margin beside A or L belongs to them
    /// (`KeyboardView.hitTest`) although it is further away, so a finger that stays where it came down counts too.
    private func holds(_ touch: UITouch) -> Bool {
        if bounds.insetBy(dx: -12, dy: -12).contains(touch.location(in: self)) { return true }
        guard let touchDown else { return false }
        let point = touch.location(in: superview)
        return hypot(point.x - touchDown.x, point.y - touchDown.y) <= 12
    }

    override func continueTracking(_ touch: UITouch, with event: UIEvent?) -> Bool {
        onTouchMove?(touch.location(in: superview))
        let inside = holds(touch)
        if spec.action == .enter && !bounds.contains(touch.location(in: self)) {
            onExit?()
            isHighlighted = false
            return false
        }
        if inside != isHighlighted { isHighlighted = inside }
        return true
    }

    override func endTracking(_ touch: UITouch?, with event: UIEvent?) {
        if let touch { onTouchMove?(touch.location(in: superview)) }
        let tapped = isHighlighted && !tapConsumed && (touch.map {
            spec.action == .enter ? bounds.contains($0.location(in: self)) : holds($0)
        } ?? false)
        isHighlighted = false
        onTouchUp?(self)
        lastTouchTimestamp = touch?.timestamp ?? ProcessInfo.processInfo.systemUptime
        if tapped { onTap?(self) } else { onTouchCancelled?(self) }
    }

    override func cancelTracking(with event: UIEvent?) {
        isHighlighted = false
        onTouchUp?(self)
        onTouchCancelled?(self)
    }

    /// For XCUITest: an accessibility activation taps the key.
    override func accessibilityActivate() -> Bool {
        touchDown = nil
        guard isEnabled, onTouchDown?(self, nil) != false else { return false }
        onTouchUp?(self)
        lastTouchTimestamp = ProcessInfo.processInfo.systemUptime
        onTap?(self)
        return true
    }
}
