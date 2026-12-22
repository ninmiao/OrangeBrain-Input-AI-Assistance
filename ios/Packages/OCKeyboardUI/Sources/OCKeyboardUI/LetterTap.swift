// SPDX-License-Identifier: GPL-3.0-or-later
import CoreGraphics
import OCRime

/// Where a letter was tapped, as one cost per letter: 0 for the key that was hit, more the further away a key is.
/// The spelling correction uses it to tell a finger between two keys from one in the middle of a key.
/// The same numbers as on Android (LetterTap.kt).
enum LetterTap {
    private static let scatter: CGFloat = 0.30   // of a key pitch: how far fingers usually land from the middle
    private static let vertical: CGFloat = 1.2   // they scatter this much more up and down
    static let farAway: Float = 20

    /// `centers`: the middle of the keys a...z, `nil` for a letter that is not on screen.
    static func costs(hit: Int, at point: CGPoint, centers: [CGPoint?]) -> LetterTapCosts? {
        guard centers.count == 26, centers.indices.contains(hit), let home = centers[hit] else { return nil }
        let row = centers.enumerated().compactMap { index, center -> CGFloat? in
            guard let center, index != hit, center.y == home.y else { return nil }
            return abs(center.x - home.x)
        }
        guard let pitch = row.min(), pitch > 0 else { return nil }
        func cost(_ center: CGPoint) -> CGFloat {
            let dx = (point.x - center.x) / pitch
            let dy = (point.y - center.y) / pitch / vertical
            return (dx * dx + dy * dy) / (2 * scatter * scatter)
        }
        let own = cost(home)
        return centers.map { center in
            guard let center else { return farAway }
            return min(max(Float(cost(center) - own), 0), farAway)
        }
    }
}
