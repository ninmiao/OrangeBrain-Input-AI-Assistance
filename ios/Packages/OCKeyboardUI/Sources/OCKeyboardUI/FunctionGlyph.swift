// SPDX-License-Identifier: GPL-3.0-or-later
import CoreText
import OCCore
import UIKit

/// The function-key icons, drawn the same way as on Android (FunctionKeys.kt / AiStatusButton.kt):
/// every glyph lives in one 24-unit box, so all keys have the same optical size and stroke weight.
/// Images are templates; the button's tint gives the colour (indigo for 简繁 and the assistant,
/// orange for AI 表情, grey for the rest), so light and dark mode follow the trait collection.
enum FunctionGlyph {
    static let indigo = KeyboardTheme.dynamic(light: 0x565CC6, dark: 0x9EA3FF)
    static let orange = KeyboardTheme.dynamic(light: 0xE0761B, dark: 0xFFA351)
    static let amber = KeyboardTheme.dynamic(light: 0xB87900, dark: 0xF0B33C)
    static let green = KeyboardTheme.dynamic(light: 0x267348, dark: 0x5CC48A)
    static let red = KeyboardTheme.dynamic(light: 0xB3261E, dark: 0xFF8A80)

    private static let cache = NSCache<NSString, UIImage>()

    /// The colour a tool is drawn in when idle.
    static func tint(_ tool: KeyboardTool) -> UIColor {
        switch tool {
        case .script, .assistant: return indigo
        case .emoji: return orange
        default: return KeyboardTheme.secondaryText
        }
    }

    /// `side` is the drawn box in points (22 on the AI row, 26 on the function page).
    static func image(_ tool: KeyboardTool, traditional: Bool = false, side: CGFloat = 22) -> UIImage {
        let key = "\(tool.rawValue).\(traditional).\(side)" as NSString
        if let cached = cache.object(forKey: key) { return cached }
        let image = UIGraphicsImageRenderer(size: CGSize(width: side, height: side)).image { renderer in
            let ctx = renderer.cgContext
            ctx.scaleBy(x: side / 24, y: side / 24)
            UIColor.black.setStroke()
            UIColor.black.setFill()
            draw(tool, traditional: traditional, in: ctx)
        }.withRenderingMode(.alwaysTemplate)
        cache.setObject(image, forKey: key)
        return image
    }

    private static func stroke(_ path: UIBezierPath, _ width: CGFloat) {
        path.lineWidth = width
        path.lineCapStyle = .round
        path.lineJoinStyle = .round
        path.stroke()
    }

    private static func line(_ x1: CGFloat, _ y1: CGFloat, _ x2: CGFloat, _ y2: CGFloat, _ width: CGFloat) {
        let path = UIBezierPath()
        path.move(to: CGPoint(x: x1, y: y1))
        path.addLine(to: CGPoint(x: x2, y: y2))
        stroke(path, width)
    }

    private static func polygon(_ points: [(CGFloat, CGFloat)]) -> UIBezierPath {
        let path = UIBezierPath()
        for (i, p) in points.enumerated() {
            if i == 0 { path.move(to: CGPoint(x: p.0, y: p.1)) } else { path.addLine(to: CGPoint(x: p.0, y: p.1)) }
        }
        path.close()
        return path
    }

    /// A four-point star centred at (x, y): `r` to the tips, `w` the waist.
    private static func star(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ w: CGFloat) -> UIBezierPath {
        polygon([(x, y - r), (x + w, y - w), (x + r, y), (x + w, y + w), (x, y + r), (x - w, y + w), (x - r, y), (x - w, y - w)])
    }

    private static func draw(_ tool: KeyboardTool, traditional: Bool, in ctx: CGContext) {
        switch tool {
        case .script:
            // 简 outlined, 繁 filled with the character cut out: the same tile flips between them.
            let character = traditional ? "繁" : "简"
            if traditional {
                UIBezierPath(roundedRect: CGRect(x: 3, y: 3, width: 18, height: 18), cornerRadius: 5).fill()
                ctx.setBlendMode(.clear)
                glyph(character, in: ctx)
                ctx.setBlendMode(.normal)
            } else {
                stroke(UIBezierPath(roundedRect: CGRect(x: 3.9, y: 3.9, width: 16.2, height: 16.2), cornerRadius: 4.5), 1.8)
                glyph(character, in: ctx)
            }
        case .clipboard:
            stroke(UIBezierPath(roundedRect: CGRect(x: 5, y: 4.6, width: 14, height: 16.4), cornerRadius: 2.8), 1.9)
            line(8.6, 11.6, 15.4, 11.6, 1.7)
            line(8.6, 15.6, 13.2, 15.6, 1.7)
            UIBezierPath(roundedRect: CGRect(x: 8.4, y: 2.4, width: 7.2, height: 4.6), cornerRadius: 1.8).fill()
        case .settings:
            for (y, x) in [(CGFloat(6.5), CGFloat(9)), (12, 15), (17.5, 7.5)] {
                line(4, y, 20, y, 1.8)
                // The knob is hollow: clear its inside, then ring it.
                let knob = UIBezierPath(arcCenter: CGPoint(x: x, y: y), radius: 2.4, startAngle: 0, endAngle: 2 * .pi, clockwise: true)
                ctx.setBlendMode(.clear)
                knob.fill()
                ctx.setBlendMode(.normal)
                stroke(knob, 1.8)
            }
        case .hide:
            stroke(UIBezierPath(roundedRect: CGRect(x: 3.5, y: 3.5, width: 17, height: 11), cornerRadius: 2.5), 1.7)
            for x in [CGFloat(7), 10.3, 13.7, 17] {
                UIBezierPath(arcCenter: CGPoint(x: x, y: 7.4), radius: 0.95, startAngle: 0, endAngle: 2 * .pi, clockwise: true).fill()
            }
            line(8, 11, 16, 11, 1.7)
            let chevron = UIBezierPath()
            chevron.move(to: CGPoint(x: 8.5, y: 17.5))
            chevron.addLine(to: CGPoint(x: 12, y: 21))
            chevron.addLine(to: CGPoint(x: 15.5, y: 17.5))
            stroke(chevron, 1.9)
        case .assistant:
            // One large sparkle and two small ones (the Android SPARKLE path).
            polygon([(10, 2.5), (12.25, 8.75), (18.5, 11), (12.25, 13.25), (10, 19.5), (7.75, 13.25), (1.5, 11), (7.75, 8.75)]).fill()
            star(19.5, 5.5, 3.5, 0.9).fill()
            star(19, 19, 4, 1).fill()
        case .emoji:
            stroke(UIBezierPath(arcCenter: CGPoint(x: 11.5, y: 13), radius: 8.2, startAngle: 0, endAngle: 2 * .pi, clockwise: true), 1.9)
            for x in [CGFloat(8.7), 14.3] {
                UIBezierPath(arcCenter: CGPoint(x: x, y: 11.4), radius: 1.25, startAngle: 0, endAngle: 2 * .pi, clockwise: true).fill()
            }
            stroke(UIBezierPath(arcCenter: CGPoint(x: 11.5, y: 13), radius: 3.7, startAngle: 25 * .pi / 180, endAngle: 155 * .pi / 180, clockwise: true), 1.7)
            star(20.2, 3.8, 3, 0.8).fill()
        }
    }

    /// Draws a character centred on its outline (glyph path bounds), 11 units tall, so it sits
    /// optically in the middle of the tile whatever the font's ascent and descent.
    private static func glyph(_ character: String, in ctx: CGContext) {
        let font = UIFont.systemFont(ofSize: 64, weight: .semibold)
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: character, attributes: [.font: font]))
        let bounds = CTLineGetBoundsWithOptions(line, .useGlyphPathBounds)
        guard bounds.width > 0, bounds.height > 0 else { return }
        let scale = 11 / max(bounds.width, bounds.height)
        ctx.saveGState()
        ctx.translateBy(x: 12, y: 12)
        ctx.scaleBy(x: scale, y: -scale)
        ctx.textPosition = CGPoint(x: -bounds.midX, y: -bounds.midY)
        CTLineDraw(line, ctx)
        ctx.restoreGState()
    }
}
