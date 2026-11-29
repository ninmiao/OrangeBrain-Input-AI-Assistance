// SPDX-License-Identifier: GPL-3.0-or-later
import CoreText
import UIKit

/// Toolbar and keyboard symbols share an optical box; their buttons keep their full hit area.
enum FunctionIcon {
    static let side: CGFloat = 18
    private static let cache = NSCache<NSString, UIImage>()

    static func image(_ name: String, character: Bool = false) -> UIImage? {
        if let cached = cache.object(forKey: name as NSString) { return cached }
        let size = CGSize(width: side, height: side)
        let result: UIImage
        if character {
            let line = CTLineCreateWithAttributedString(NSAttributedString(string: name, attributes: [
                .font: UIFont.systemFont(ofSize: 32, weight: .regular)
            ]))
            let bounds = CTLineGetBoundsWithOptions(line, .useGlyphPathBounds)
            guard bounds.width > 0, bounds.height > 0 else { return nil }
            result = UIGraphicsImageRenderer(size: size).image { renderer in
                let ctx = renderer.cgContext
                let scale = side / max(bounds.width, bounds.height)
                ctx.translateBy(x: side / 2, y: side / 2)
                ctx.scaleBy(x: scale, y: -scale)
                ctx.textPosition = CGPoint(x: -bounds.midX, y: -bounds.midY)
                CTLineDraw(line, ctx)
            }
        } else {
            guard let image = UIImage(systemName: name, withConfiguration:
                UIImage.SymbolConfiguration(pointSize: 32, weight: .regular)) else { return nil }
            let scale = side / max(image.size.width, image.size.height)
            let w = image.size.width * scale, h = image.size.height * scale
            result = UIGraphicsImageRenderer(size: size).image { _ in
                image.draw(in: CGRect(x: (side - w) / 2, y: (side - h) / 2, width: w, height: h))
            }
        }
        let template = result.withRenderingMode(.alwaysTemplate)
        cache.setObject(template, forKey: name as NSString)
        return template
    }
}
