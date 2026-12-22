// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation

/// Settings the main app writes and the keyboard reads (App Group `config/keyboard.json`).
/// Without Full Access the keyboard cannot see the group and uses the defaults.
public enum KeyboardTool: String, CaseIterable, Sendable {
    case clipboard, script, emoji, assistant, settings, hide
    public var title: String {
        switch self {
        case .clipboard: return "剪贴板"
        case .script: return "简繁"
        case .emoji: return "AI 表情"
        case .assistant: return "AI 助手"
        case .settings: return "AI 设置"
        case .hide: return "收起键盘"
        }
    }
}

public struct KeyboardSettings: Codable, Equatable, Sendable {
    /// The 1-0 row above qwerty. On by default, as on Android.
    public var numberRow: Bool = true

    public var vibration = false
    public var sound = false
    public var popup = true
    public var swipeToDismiss = true
    public var forceDisablePrivacyKeyboard = false
    public var forceDisablePrivacyDetection = false
    /// librime near-key correction (translator/enable_correction): a letter typed on its left or right
    /// neighbour in the same row still finds the word. On by default; off selects the `_exact` schemas.
    public var nearKeyCorrection = true
    /// Height adjustment in points relative to the native portrait or landscape layout.
    public var heightOffset = 0
    public var grammarEnabled = true
    public var schema = "orangecell_wanxiang"
    public var lightAccent = "tabby"
    public var darkAccent = "tabby"
    public var appearance = "system"
    /// 自定义模型: words, slips and corrections are learned from what the person chooses, AI corrections included.
    /// Off until they turned it on in the app.
    public var learning = false
    /// Backups get the password the person set in the app; off only when they chose so.
    public var encryptBackup = true
    public var weeklyBackup = true
    /// The app can finish a backup by itself: a password is set, or none is wanted.
    public var backupReady = false

    /// What the keyboard goes by. Up to 0.3.88 `learning` was on without asking; without a choice about backups
    /// nobody has agreed to it, and it is off even before the app is opened again.
    public var modelOn: Bool { learning && backupReady }

    public init(numberRow: Bool = true) {
        self.numberRow = numberRow
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        numberRow = try c.decodeIfPresent(Bool.self, forKey: .numberRow) ?? true
        vibration = try c.decodeIfPresent(Bool.self, forKey: .vibration) ?? false
        sound = try c.decodeIfPresent(Bool.self, forKey: .sound) ?? false
        swipeToDismiss = try c.decodeIfPresent(Bool.self, forKey: .swipeToDismiss) ?? true
        forceDisablePrivacyKeyboard = try c.decodeIfPresent(Bool.self, forKey: .forceDisablePrivacyKeyboard) ?? false
        forceDisablePrivacyDetection = try c.decodeIfPresent(Bool.self, forKey: .forceDisablePrivacyDetection) ?? false
        popup = try c.decodeIfPresent(Bool.self, forKey: .popup) ?? true
        nearKeyCorrection = try c.decodeIfPresent(Bool.self, forKey: .nearKeyCorrection) ?? true
        heightOffset = max(-40, min(60, try c.decodeIfPresent(Int.self, forKey: .heightOffset) ?? 0))
        grammarEnabled = try c.decodeIfPresent(Bool.self, forKey: .grammarEnabled) ?? true
        schema = try c.decodeIfPresent(String.self, forKey: .schema) == "rime_ai_simp" ? "rime_ai_simp" : "orangecell_wanxiang"
        lightAccent = try c.decodeIfPresent(String.self, forKey: .lightAccent) ?? "tabby"
        darkAccent = try c.decodeIfPresent(String.self, forKey: .darkAccent) ?? "tabby"
        appearance = try c.decodeIfPresent(String.self, forKey: .appearance) ?? "system"
        learning = try c.decodeIfPresent(Bool.self, forKey: .learning) ?? false
        encryptBackup = try c.decodeIfPresent(Bool.self, forKey: .encryptBackup) ?? true
        weeklyBackup = try c.decodeIfPresent(Bool.self, forKey: .weeklyBackup) ?? true
        backupReady = try c.decodeIfPresent(Bool.self, forKey: .backupReady) ?? false
    }

    public static let fileName = "keyboard.json"

    public static func fileURL(in context: AppGroupContext) -> URL? {
        context.sharedDirectory("config")?.appendingPathComponent(fileName)
    }

    public static func load(in context: AppGroupContext) -> KeyboardSettings {
        guard let url = fileURL(in: context),
              let data = try? Data(contentsOf: url),
              let settings = try? JSONDecoder().decode(KeyboardSettings.self, from: data)
        else { return KeyboardSettings() }
        return settings
    }

    @discardableResult
    public func save(in context: AppGroupContext) -> Bool {
        guard let url = Self.fileURL(in: context), let data = try? JSONEncoder().encode(self) else { return false }
        return (try? data.write(to: url, options: [.atomic])) != nil
    }
}
