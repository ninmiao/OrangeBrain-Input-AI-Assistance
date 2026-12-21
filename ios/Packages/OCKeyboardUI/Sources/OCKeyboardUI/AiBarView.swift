// SPDX-License-Identifier: GPL-3.0-or-later
import OCCore
import UIKit

/// The AI row: status dot, the AI candidates (纠错 / 助手 or emoticons) and the two trigger keys
/// (emoji, assistant). Same arrangement as the second row of the Android keyboard.
final class AiBarView: UIView {
    var onItem: ((Int) -> Void)?
    var onAssistant: (() -> Void)?
    var onEmoji: (() -> Void)?
    var onTool: ((KeyboardTool) -> Void)?
    private var tools: [KeyboardTool] = [.clipboard, .script, .emoji, .assistant]
    private var buttons: [KeyboardTool: UIButton] = [:]
    var settingsMenu: UIMenu? { didSet { buttons[.settings]?.menu = settingsMenu } }

    func configureTools(_ list: [String], traditional: Bool) {
        var seen = Set<KeyboardTool>()
        tools = Array(list.compactMap(KeyboardTool.init(rawValue:)).filter { seen.insert($0).inserted }.prefix(5))
        for (key, button) in buttons { button.isHidden = !tools.contains(key) }
        buttons[.script]?.setImage(FunctionGlyph.image(.script, traditional: traditional), for: .normal)
        buttons[.script]?.accessibilityValue = traditional ? "繁体" : "简体"
        setNeedsLayout()
    }

    var onCancel: (() -> Void)?

    private let dot = UILabel()
    private let scroll = UIScrollView()
    private let content = UIView()
    private let hintLabel = UILabel()
    private let assistantButton = UIButton(type: .system)
    private let emojiButton = UIButton(type: .system)
    private var itemButtons: [UIButton] = []
    private var placeholderLabel: UILabel?
    private(set) var state = AiBarState.disabled
    private let keyWidth: CGFloat = 38

    override init(frame: CGRect) {
        super.init(frame: frame)
        accessibilityIdentifier = "oc.ai.bar"

        dot.text = "●"
        dot.font = UIFont.systemFont(ofSize: 9)
        dot.textAlignment = .center
        dot.accessibilityIdentifier = "oc.ai.dot"
        dot.isAccessibilityElement = true
        addSubview(dot)

        scroll.showsHorizontalScrollIndicator = false
        scroll.accessibilityIdentifier = "oc.ai.items"
        scroll.addSubview(content)
        addSubview(scroll)

        hintLabel.font = UIFont.systemFont(ofSize: 13)
        hintLabel.textColor = KeyboardTheme.secondaryText
        hintLabel.accessibilityIdentifier = "oc.ai.hint"
        addSubview(hintLabel)

        configure(emojiButton, tool: .emoji, id: "oc.ai.emoji")
        configure(assistantButton, tool: .assistant, id: "oc.ai.assistant")
        emojiButton.addTarget(self, action: #selector(emojiTapped), for: .touchUpInside)
        assistantButton.addTarget(self, action: #selector(assistantTapped), for: .touchUpInside)
        for button in [emojiButton, assistantButton] {
            button.addGestureRecognizer(UILongPressGestureRecognizer(target: self, action: #selector(longPressed(_:))))
            addSubview(button)
        }
        buttons = [.emoji: emojiButton, .assistant: assistantButton]
        for key in [KeyboardTool.clipboard, .script, .settings, .hide] {
            let button = UIButton(type: .system)
            configure(button, tool: key, id: "oc.ai." + key.rawValue)
            if key == .settings { button.showsMenuAsPrimaryAction = true }
            else { button.addAction(UIAction { [weak self] _ in self?.onTool?(key) }, for: .touchUpInside) }
            buttons[key] = button
            addSubview(button)
        }
        configureTools(tools.map(\.rawValue), traditional: false)
        apply(.disabled)
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    /// Every tool key: the same 38-point cell, the same 22-point glyph box, its own colour.
    private func configure(_ button: UIButton, tool: KeyboardTool, id: String) {
        button.setImage(FunctionGlyph.image(tool), for: .normal)
        button.imageView?.contentMode = .center
        button.accessibilityIdentifier = id
        button.accessibilityLabel = tool.title
        button.tintColor = FunctionGlyph.tint(tool)
        button.addAction(UIAction { [weak button] _ in
            guard let button else { return }
            UIView.animate(withDuration: 0.08, animations: { button.transform = CGAffineTransform(scaleX: 0.82, y: 0.82) }) { _ in
                UIView.animate(withDuration: 0.24, delay: 0, usingSpringWithDamping: 0.45, initialSpringVelocity: 4) { button.transform = .identity }
            }
        }, for: .touchUpInside)
    }

    @objc private func emojiTapped() { onEmoji?() }
    @objc private func assistantTapped() { onAssistant?() }
    @objc private func longPressed(_ gesture: UILongPressGestureRecognizer) {
        if gesture.state == .began { onCancel?() }
    }
    @objc private func itemTapped(_ sender: UIButton) {
        guard itemButtons.contains(where: { $0 === sender }) else { return }
        onItem?(sender.tag)
    }

    // MARK: state

    private func dotColor(_ phase: AiBarState.Phase) -> UIColor {
        switch phase {
        case .failed: return UIColor(red: 0.70, green: 0.15, blue: 0.12, alpha: 1)
        case .waiting, .streaming: return UIColor(red: 0.60, green: 0.40, blue: 0, alpha: 1)
        case .done: return UIColor(red: 0.15, green: 0.45, blue: 0.28, alpha: 1)
        case .idle: return UIColor(red: 0.38, green: 0.41, blue: 0.45, alpha: 1)
        }
    }

    /// Idle keys keep their own colour (as on Android); the active one shows the request state.
    private func tint(for phase: AiBarState.Phase, active: Bool, enabled: Bool, base: UIColor) -> UIColor {
        guard enabled else { return KeyboardTheme.secondaryText.withAlphaComponent(0.4) }
        guard active else { return base }
        switch phase {
        case .failed: return FunctionGlyph.red
        case .waiting, .streaming: return FunctionGlyph.amber
        case .done: return FunctionGlyph.green
        case .idle: return base
        }
    }

    func apply(_ newState: AiBarState) {
        let previous = state
        state = newState
        dot.textColor = dotColor(newState.phase)
        dot.accessibilityLabel = "AI 状态：" + newState.indicator
        hintLabel.text = newState.hint
        hintLabel.isHidden = newState.hint == nil
        scroll.isHidden = newState.hint != nil
        for (button, active, base) in [(emojiButton, newState.emojiShown, FunctionGlyph.orange), (assistantButton, !newState.emojiShown, FunctionGlyph.indigo)] {
            button.tintColor = tint(for: newState.phase, active: active, enabled: newState.enabled, base: base)
            button.alpha = newState.enabled ? 1 : 0.6
            let running = active && (newState.phase == .waiting || newState.phase == .streaming)
            if running { startPulse(button) } else { stopPulse(button) }
        }
        emojiButton.accessibilityValue = newState.emojiShown ? newState.indicator : nil
        assistantButton.accessibilityValue = newState.emojiShown ? nil : newState.indicator
        if newState.items != previous.items || newState.placeholder != previous.placeholder || newState.assistantIndex != previous.assistantIndex {
            rebuildItems(previous: previous)
        }
        setNeedsLayout()
    }

    private func startPulse(_ button: UIButton) {
        guard button.layer.animation(forKey: "pulse") == nil else { return }
        let pulse = CABasicAnimation(keyPath: "opacity")
        pulse.fromValue = 1
        pulse.toValue = 0.35
        pulse.duration = 0.6
        pulse.autoreverses = true
        pulse.repeatCount = .infinity
        button.layer.add(pulse, forKey: "pulse")
    }

    private func stopPulse(_ button: UIButton) {
        button.layer.removeAnimation(forKey: "pulse")
    }

    private func rebuildItems(previous: AiBarState) {
        var order = Array(state.items.indices)
        if let assistant = state.assistantIndex, order.indices.contains(assistant) {
            order.remove(at: assistant)
            order.append(assistant)
        }
        // Streaming can append a correction ahead of the reply. Keep unchanged buttons and
        // scroll position, but never give a button under a finger a different candidate.
        var keep = 0
        while keep < min(itemButtons.count, order.count) {
            let index = order[keep]
            guard itemButtons[keep].tag == index, previous.items.indices.contains(index),
                  previous.items[index] == state.items[index] else { break }
            keep += 1
        }
        while itemButtons.count > keep { itemButtons.removeLast().removeFromSuperview() }
        placeholderLabel?.removeFromSuperview()
        placeholderLabel = nil
        for index in order.dropFirst(keep) {
            let item = state.items[index]
            let button = UIButton(type: .system)
            var configuration = UIButton.Configuration.plain()
            configuration.baseForegroundColor = KeyboardTheme.text
            configuration.contentInsets = NSDirectionalEdgeInsets(top: 0, leading: 8, bottom: 0, trailing: 8)
            let repeatCorrection = state.assistantIndex != nil && index > 1 && item.role == "纠错"
            var title = AttributedString(item.label(showRole: !repeatCorrection))
            title.font = KeyboardTheme.candidateFont
            configuration.attributedTitle = title
            button.configuration = configuration
            button.tag = index
            button.accessibilityIdentifier = "oc.ai.item.\(index)"
            button.accessibilityLabel = (item.isEmoji ? "AI 表情：" : item.role.isEmpty ? "AI 候选：" : "AI \(item.role)：") + item.text
            button.addTarget(self, action: #selector(itemTapped(_:)), for: .touchUpInside)
            content.addSubview(button)
            itemButtons.append(button)
        }
        if let placeholder = state.placeholder {
            let label = UILabel()
            label.text = placeholder
            label.font = UIFont.systemFont(ofSize: 15)
            label.textColor = KeyboardTheme.secondaryText
            label.accessibilityIdentifier = "oc.ai.placeholder"
            content.addSubview(label)
            placeholderLabel = label
        }
        if keep == 0 { scroll.setContentOffset(.zero, animated: false) }
    }

    // MARK: layout

    override func layoutSubviews() {
        super.layoutSubviews()
        let height = bounds.height
        dot.frame = CGRect(x: 6, y: 0, width: 16, height: height)
        let trailing = CGFloat(tools.count) * keyWidth + 4
        for (index, tool) in tools.enumerated() {
            buttons[tool]?.frame = CGRect(x: bounds.width - trailing + 2 + CGFloat(index) * keyWidth, y: 0, width: keyWidth, height: height)
        }
        let area = CGRect(x: 24, y: 0, width: max(0, bounds.width - 24 - trailing), height: height)
        scroll.frame = area
        hintLabel.frame = area
        var x: CGFloat = 0
        for button in itemButtons {
            let width = max(40, ceil(button.sizeThatFits(CGSize(width: 10_000, height: height)).width))
            button.frame = CGRect(x: x, y: 0, width: width, height: height)
            x += width
        }
        if let label = placeholderLabel {
            let width = ceil(label.sizeThatFits(CGSize(width: 10_000, height: height)).width) + 16
            label.frame = CGRect(x: x + 8, y: 0, width: width, height: height)
            x += width + 8
        }
        content.frame = CGRect(x: 0, y: 0, width: x, height: height)
        scroll.contentSize = CGSize(width: x, height: height)
    }
}
