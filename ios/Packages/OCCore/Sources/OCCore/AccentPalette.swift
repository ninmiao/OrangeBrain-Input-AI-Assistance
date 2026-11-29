// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation

public struct AccentPalette: Identifiable, Sendable {
    public let id: String, name: String
    public let light: UInt32, dark: UInt32
    public static let tabby = AccentPalette(id: "tabby", name: "橘猫", light: 0xE58B42, dark: 0xF5AC69)
    public static let colors: [Self] = {
        guard let url = Bundle.main.url(forResource: "accents", withExtension: "csv"),
              let csv = try? String(contentsOf: url, encoding: .utf8) else { return [tabby] }
        let rows = csv.split(whereSeparator: \.isNewline).compactMap { line -> Self? in
            let cells = line.split(separator: ",")
            guard cells.count == 4, let light = UInt32(cells[2], radix: 16), let dark = UInt32(cells[3], radix: 16) else { return nil }
            return Self(id: String(cells[0]), name: String(cells[1]), light: light, dark: dark)
        }
        return rows.isEmpty ? [tabby] : rows
    }()
    public static func color(_ id: String) -> Self { colors.first { $0.id == id } ?? tabby }
}
