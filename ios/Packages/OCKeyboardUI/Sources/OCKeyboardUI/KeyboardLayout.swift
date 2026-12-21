// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation
import OCCore

public enum InputMode: Equatable {
    case chinese   // 中: letters go to Rime, `ascii_mode` off
    case english   // EN: letters are inserted directly, `ascii_mode` on
}

public enum Panel: Equatable {
    case letters, numbers, symbols, asciiSymbols
    /// The number, phone or decimal pad of a field that only takes digits.
    case numeric
}

public enum ShiftState: Equatable {
    case off, once, locked
}

enum KeyAction: Equatable {
    case character(String)
    case literal(String)
    case urlShortcut(String)
    case space
    case enter
    case delete
    case shift
    case panel(Panel)
    case language
    case globe
}

enum KeyStyle: Equatable {
    case normal      // white letter key
    case modifier    // grey function key
    case accent      // orange (return key when it triggers an action)
}

struct KeySpec: Equatable {
    let id: String
    let action: KeyAction
    let title: String
    let weight: CGFloat
    let style: KeyStyle
    /// False greys the key out and ignores touches (the return key of an empty field that asks for that).
    var enabled = true
}

enum RowItem {
    case key(KeySpec)
    case spacer(CGFloat)

    var weight: CGFloat {
        switch self {
        case .key(let spec): return spec.weight
        case .spacer(let weight): return weight
        }
    }
}

/// The key rows for a panel. Weights are relative widths like in the Android theme
/// (letters 10, shift / delete 15, a half-width spacer 5), so the layout adapts to any width.
struct KeyboardLayout {
    let panel: Panel
    let mode: InputMode
    let shift: ShiftState
    let returnKind: ReturnKeyKind
    let showGlobe: Bool
    /// Shows the digit row above QWERTY and reserves an extra row on the symbol panels.
    var numberRow = true
    /// What the host field is (email, URL, digits only, ...).
    var traits = TextTraits()

    var rows: [[RowItem]] {
        switch panel {
        case .letters: return letterRows
        case .numbers: return numberRows
        case .symbols: return symbolRows
        case .asciiSymbols: return asciiSymbolRows
        case .numeric: return numericRows
        }
    }

    // MARK: letters

    private var letterRows: [[RowItem]] {
        let uppercase = mode == .english && shift != .off
        // Chinese mode labels the letters in capitals (like WeChat's keyboard); pinyin is still typed lowercase.
        let capitalTitles = uppercase || mode == .chinese
        func letter(_ c: Character) -> RowItem {
            let text = String(c)
            return .key(KeySpec(id: text, action: .character(uppercase ? text.uppercased() : text),
                                title: capitalTitles ? text.uppercased() : text, weight: 10, style: .normal))
        }
        let top = "qwertyuiop".map(letter)
        let middle = [RowItem.spacer(5)] + "asdfghjkl".map(letter) + [.spacer(5)]
        let bottom = [shiftKey] + "zxcvbnm".map(letter) + [deleteKey]
        let digits: [[RowItem]] = numberRow
            ? [Array("1234567890").map { RowItem.key(KeySpec(id: "d\($0)", action: .character(String($0)), title: String($0),
                                                              weight: 10, style: .normal)) }]
            : []
        return digits + [top, middle, bottom, bottomRow(panelKey: numbersKey)]
    }

    // MARK: numbers and symbols

    private var chinese: Bool { mode == .chinese }
    private var symbolDigits: [RowItem] { symbolKeys(["1", "2", "3", "4", "5", "6", "7", "8", "9", "0"]) }

    private func symbolKeys(_ symbols: [String], weight: CGFloat = 10, legends: [String: String] = [:],
                            action: (String) -> KeyAction = KeyAction.character) -> [RowItem] {
        symbols.map {
            .key(KeySpec(id: "sym.\($0)", action: action($0), title: legends[$0] ?? $0, weight: weight, style: .normal))
        }
    }

    /// A key whose legend is `title` and which sends `send` (ASCII: Rime's punctuator turns it into the
    /// Chinese mark in 中 mode, with pairs for quotes and a candidate list where there are several).
    private func punctuationKeys(_ keys: [(title: String, send: String)], weight: CGFloat = 10) -> [RowItem] {
        keys.map { .key(KeySpec(id: "sym.\($0.title)", action: .character($0.send), title: $0.title, weight: weight, style: .normal)) }
    }

    // Keep the panel and delete keys aligned across all three Chinese pages. A decimal point
    // bypasses Rime's punctuator, while the adjacent Chinese full stop keeps its original mapping.
    private var punctuationWidth: CGFloat { chinese ? 70.0 / 6.0 : 14 }

    private var punctuationRow: [RowItem] {
        guard chinese else { return symbolKeys([".", ",", "?", "!", "'"], weight: punctuationWidth) }
        return symbolKeys(["."], weight: punctuationWidth, action: KeyAction.literal)
            + punctuationKeys([("。", "."), ("，", ","), ("、", "\\"), ("？", "?"), ("！", "!")], weight: punctuationWidth)
    }

    private var numberRows: [[RowItem]] {
        let second = symbolKeys(["-", "/", ":", ";", "(", ")", "$", "&", "@", "\""],
                                legends: chinese ? ["/": "／", ":": "：", ";": "；", "(": "（", ")": "）", "$": "￥", "\"": "“”"] : [:])
        let extra = numberRow ? [symbolKeys(["+", "=", "%", "#", "*", "_", "<", ">", "[", "]"])] : []
        return [symbolDigits] + extra + [second, [symbolsKey] + punctuationRow + [deleteKey], bottomRow(panelKey: lettersKey)]
    }

    private var symbolRows: [[RowItem]] {
        let first = symbolKeys(["[", "]", "{", "}", "#", "%", "^", "*", "+", "="])
        let second = symbolKeys(["_", "\\", "|", "~", "<", ">", "€", "£", "¥", "•"])
        let digits = numberRow ? [symbolDigits] : []
        let next = chinese ? asciiSymbolsKey : numbersKey15
        return digits + [first, second, [next] + punctuationRow + [deleteKey], bottomRow(panelKey: lettersKey)]
    }

    private var asciiSymbolRows: [[RowItem]] {
        let digits = numberRow ? [symbolDigits] : []
        let first = symbolKeys(["-", "/", ":", ";", "(", ")", "$", "&", "@", "\""], action: KeyAction.literal)
        let second = symbolKeys(["[", "]", "{", "}", "#", "*", "_", "\\", "+", "="], action: KeyAction.literal)
        let third = symbolKeys([".", ",", "?", "!", "'"] + (chinese ? ["~"] : []), weight: punctuationWidth, action: KeyAction.literal)
        return digits + [first, second, [numbersKey15] + third + [deleteKey], bottomRow(panelKey: lettersKey)]
    }

    // MARK: number, phone and decimal pad

    private var numericRows: [[RowItem]] {
        func key(_ text: String, style: KeyStyle = .normal, weight: CGFloat = 10) -> RowItem {
            .key(KeySpec(id: "d\(text)", action: .character(text), title: text, weight: weight, style: style))
        }
        let corner: [RowItem]
        switch traits.layout {
        case .decimalPad: corner = [key("."), key("0"), .spacer(10)]
        case .phonePad: corner = [key("*"), key("0"), key("#")]
        default: corner = [.spacer(10), key("0"), .spacer(10)]
        }
        let side: [RowItem]
        if traits.layout == .phonePad {
            side = [key("+", style: .modifier, weight: 14)]
        } else if showGlobe {
            side = [.key(KeySpec(id: "globe", action: .globe, title: "sf:globe", weight: 14, style: .modifier))]
        } else {
            side = [.spacer(14)]
        }
        return [
            [key("1"), key("2"), key("3"), deleteKeyWide],
            [key("4"), key("5"), key("6"), .key(KeySpec(id: "space", action: .space, title: "sf:space", weight: 14, style: .modifier))],
            [key("7"), key("8"), key("9"), .key(KeySpec(id: "return", action: .enter, title: returnKind.title ?? "sf:return.left", weight: 14,
                                                       style: .accent, enabled: traits.returnEnabled))],
            corner + side,
        ]
    }

    private var deleteKeyWide: RowItem {
        .key(KeySpec(id: "delete", action: .delete, title: "sf:delete.left", weight: 14, style: .modifier))
    }

    // MARK: shared keys

    private var shiftKey: RowItem {
        let enabled = mode == .english
        let title: String
        switch shift {
        case .off: title = "sf:shift"
        case .once: title = "sf:shift.fill"
        case .locked: title = "sf:capslock.fill"
        }
        return .key(KeySpec(id: enabled ? "shift" : "shift-disabled", action: .shift, title: title, weight: 15, style: .modifier))
    }

    private var deleteKey: RowItem {
        .key(KeySpec(id: "delete", action: .delete, title: "sf:delete.left", weight: 15, style: .modifier))
    }

    private var numbersKey: RowItem {
        .key(KeySpec(id: "numbers", action: .panel(.numbers), title: "123", weight: 12, style: .modifier))
    }

    private var numbersKey15: RowItem {
        .key(KeySpec(id: "numbers", action: .panel(.numbers), title: "123", weight: 15, style: .modifier))
    }

    private var symbolsKey: RowItem {
        .key(KeySpec(id: "symbols", action: .panel(.symbols), title: "#+=", weight: 15, style: .modifier))
    }

    private var asciiSymbolsKey: RowItem {
        .key(KeySpec(id: "ascii-symbols", action: .panel(.asciiSymbols), title: "ASCII", weight: 15, style: .modifier))
    }

    private var lettersKey: RowItem {
        .key(KeySpec(id: "letters", action: .panel(.letters), title: "ABC", weight: 12, style: .modifier))
    }

    private func bottomRow(panelKey: RowItem) -> [RowItem] {
        var row: [RowItem] = [panelKey]
        if showGlobe {
            row.append(.key(KeySpec(id: "globe", action: .globe, title: "sf:globe", weight: 10, style: .modifier)))
        }
        var spaceWeight: CGFloat = showGlobe ? 36 : 46
        if traits.forcesEnglish {
            // Latin-only field: no 中 / EN key, the space bar takes its place.
            spaceWeight += 12
        } else {
            row.append(.key(KeySpec(id: "language", action: .language, title: chinese ? "中" : "EN", weight: 12, style: .modifier)))
        }
        let extras: [String]
        switch traits.layout {
        case .email: extras = ["@", "."]
        case .url: extras = [".", "/"]
        default: extras = []
        }
        for extra in extras {
            let url = traits.layout == .url
            let id = url ? "url.\(extra)" : "sym.\(extra)"
            let action: KeyAction = url ? .urlShortcut(extra) : .character(extra)
            row.append(.key(KeySpec(id: id, action: action, title: extra, weight: 10, style: .normal)))
            spaceWeight -= 10
        }
        row.append(.key(KeySpec(id: "space", action: .space, title: chinese ? "空格" : "space", weight: spaceWeight, style: .normal)))
        row.append(.key(KeySpec(id: "return", action: .enter, title: returnKind.title ?? "sf:return.left",
                                weight: 22, style: .accent, enabled: traits.returnEnabled)))
        return row
    }
}
