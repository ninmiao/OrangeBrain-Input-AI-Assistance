// SPDX-License-Identifier: GPL-3.0-or-later
import OCCore
import UIKit

/// The ⋯ function page: a header with the OrangeCell mark and a back key, then every function as a
/// tile (key-coloured rounded square with its icon, the name underneath, four per row). Same page as
/// the Android ⋯ window (AiKeyboardController.functionMenu), so both keyboards look and work alike.
/// AI 设置 keeps the native menu (AI mode, Policy, reset); the other tiles run their tool and close the page.
final class ToolsPanelView: UIView {
    var onTool: ((KeyboardTool) -> Void)?
    var onClose: (() -> Void)?
    var settingsMenu: UIMenu? { didSet { tiles[.settings]?.menu = settingsMenu } }

    private let scroll = UIScrollView()
    private let logo = UIImageView()
    private let title = UILabel()
    private let back = UIButton(type: .system)
    private var tiles: [KeyboardTool: UIButton] = [:]
    private var labels: [KeyboardTool: UILabel] = [:]
    private let order = KeyboardTool.allCases
    private let header: CGFloat = 40

    override init(frame: CGRect) {
        super.init(frame: frame)
        // Clear: the keyboard view's own background shows through (transparent on iOS 26, as the keys).
        backgroundColor = .clear
        accessibilityIdentifier = "oc.tools.panel"

        logo.image = Self.mark
        logo.contentMode = .scaleAspectFit
        logo.isAccessibilityElement = false
        addSubview(logo)
        title.text = "橘脑一颗 · 功能"
        title.font = UIFont.systemFont(ofSize: 15, weight: .semibold)
        title.textColor = KeyboardTheme.text
        addSubview(title)

        var back = UIButton.Configuration.plain()
        back.image = UIImage(systemName: "keyboard", withConfiguration: UIImage.SymbolConfiguration(pointSize: 14, weight: .medium))
        back.title = "返回键盘"
        back.imagePadding = 6
        back.baseForegroundColor = KeyboardTheme.text
        back.background.backgroundColor = KeyboardTheme.key
        back.background.cornerRadius = 15
        back.contentInsets = NSDirectionalEdgeInsets(top: 0, leading: 12, bottom: 0, trailing: 12)
        back.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { attributes in
            var attributes = attributes
            attributes.font = UIFont.systemFont(ofSize: 13, weight: .medium)
            return attributes
        }
        self.back.configuration = back
        self.back.accessibilityIdentifier = "oc.tools.back"
        self.back.addAction(UIAction { [weak self] _ in self?.onClose?() }, for: .touchUpInside)
        addSubview(self.back)

        scroll.showsVerticalScrollIndicator = false
        scroll.alwaysBounceVertical = false
        addSubview(scroll)

        for tool in order {
            let tile = UIButton(type: .custom)
            tile.backgroundColor = KeyboardTheme.key
            tile.layer.cornerRadius = 12
            tile.layer.cornerCurve = .continuous
            tile.layer.shadowColor = KeyboardTheme.keyShadow.cgColor
            tile.layer.shadowOpacity = 1
            tile.layer.shadowRadius = 0
            tile.layer.shadowOffset = CGSize(width: 0, height: 1)
            tile.setImage(FunctionGlyph.image(tool, side: 26), for: .normal)
            tile.tintColor = FunctionGlyph.tint(tool)
            tile.adjustsImageWhenHighlighted = false
            tile.accessibilityIdentifier = "oc.tools." + tool.rawValue
            tile.accessibilityLabel = tool.title
            tile.addAction(UIAction { [weak tile] _ in
                guard let tile else { return }
                UIView.animate(withDuration: 0.08) { tile.transform = CGAffineTransform(scaleX: 0.9, y: 0.9); tile.backgroundColor = KeyboardTheme.keyPressed }
            }, for: .touchDown)
            tile.addAction(UIAction { [weak tile] _ in
                guard let tile else { return }
                UIView.animate(withDuration: 0.22, delay: 0, usingSpringWithDamping: 0.5, initialSpringVelocity: 3) {
                    tile.transform = .identity; tile.backgroundColor = KeyboardTheme.key
                }
            }, for: [.touchUpInside, .touchUpOutside, .touchCancel])
            if tool == .settings {
                tile.showsMenuAsPrimaryAction = true
            } else {
                tile.addAction(UIAction { [weak self] _ in self?.onTool?(tool) }, for: .touchUpInside)
            }
            scroll.addSubview(tile)
            tiles[tool] = tile

            let label = UILabel()
            label.text = tool.title
            label.font = UIFont.systemFont(ofSize: 12)
            label.textColor = KeyboardTheme.text
            label.textAlignment = .center
            label.isAccessibilityElement = false
            scroll.addSubview(label)
            labels[tool] = label
        }
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    func setTraditional(_ traditional: Bool) {
        tiles[.script]?.setImage(FunctionGlyph.image(.script, traditional: traditional, side: 26), for: .normal)
        tiles[.script]?.accessibilityValue = traditional ? "繁体" : "简体"
    }

    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        for tile in tiles.values { tile.layer.shadowColor = KeyboardTheme.keyShadow.resolvedColor(with: traitCollection).cgColor }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let compact = bounds.height < 200
        let top: CGFloat = compact ? 34 : header
        logo.frame = CGRect(x: 12, y: (top - 22) / 2, width: 22, height: 22)
        title.frame = CGRect(x: 40, y: 0, width: max(bounds.width - 160, 0), height: top)
        let backWidth = ceil(back.sizeThatFits(CGSize(width: 200, height: 30)).width)
        back.frame = CGRect(x: bounds.width - backWidth - 10, y: (top - 30) / 2, width: backWidth, height: 30)

        scroll.frame = CGRect(x: 0, y: top, width: bounds.width, height: max(bounds.height - top, 0))
        // Four per row in portrait, all six in one row when the keyboard is wide and short.
        let columns = bounds.width > 560 ? order.count : 4
        let cellWidth = (bounds.width - 16) / CGFloat(columns)
        let tileSide: CGFloat = compact ? 44 : 50
        let cellHeight: CGFloat = tileSide + 26
        for (index, tool) in order.enumerated() {
            let column = index % columns, row = index / columns
            let x = 8 + cellWidth * CGFloat(column)
            let y = 4 + cellHeight * CGFloat(row)
            tiles[tool]?.frame = CGRect(x: x + (cellWidth - tileSide) / 2, y: y, width: tileSide, height: tileSide)
            labels[tool]?.frame = CGRect(x: x, y: y + tileSide + 4, width: cellWidth, height: 16)
        }
        let rows = (order.count + columns - 1) / columns
        scroll.contentSize = CGSize(width: bounds.width, height: 8 + cellHeight * CGFloat(rows))
    }

    /// The OrangeCell mark: from the app bundle when the host ships it, otherwise an orange dot with a
    /// sparkle, so the page header never comes out blank.
    private static let mark: UIImage = {
        if let image = UIImage(named: "OrangeCellMark") { return image }
        return UIGraphicsImageRenderer(size: CGSize(width: 22, height: 22)).image { _ in
            UIColor(red: 0.95, green: 0.55, blue: 0.16, alpha: 1).setFill()
            UIBezierPath(ovalIn: CGRect(x: 1, y: 1, width: 20, height: 20)).fill()
            UIColor.white.setFill()
            let path = UIBezierPath()
            for (i, p) in [(11.0, 5.0), (12.6, 9.4), (17.0, 11.0), (12.6, 12.6), (11.0, 17.0), (9.4, 12.6), (5.0, 11.0), (9.4, 9.4)].enumerated() {
                let point = CGPoint(x: p.0, y: p.1)
                if i == 0 { path.move(to: point) } else { path.addLine(to: point) }
            }
            path.close()
            path.fill()
        }
    }()
}
