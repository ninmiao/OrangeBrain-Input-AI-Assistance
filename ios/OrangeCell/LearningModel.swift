// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation
import OCCore

/// The password of the backups: in the app's own Keychain, never in the App Group.
struct BackupPassword {
    private static let account = "backup-password"

    private var stores: [any SecretStore] {
        var stores: [any SecretStore] = [KeychainSecretStore(service: "io.github.ninmiao.orangecell.backup", accessGroup: nil)]
        // Some ways of installing the app give it no usable Keychain.
        if let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first {
            stores.append(EncryptedFileSecretStore(directory: support.appendingPathComponent("secrets", isDirectory: true)))
        }
        return stores
    }

    func read() -> String? {
        for store in stores {
            if let data = try? store.get(account: Self.account), let text = String(data: data, encoding: .utf8) { return text }
        }
        return nil
    }

    func save(_ password: String) throws {
        delete()
        var failure: Error?
        for store in stores {
            do { return try store.set(Data(password.utf8), account: Self.account) } catch { failure = error }
        }
        if let failure { throw failure }
    }

    func delete() {
        for store in stores { try? store.remove(account: Self.account) }
    }
}

/// 自定义模型: whether the keyboard learns, and copies of what the keyboard learned. The keyboard keeps it in its private folder, so every step goes
/// through a request it answers when it comes up (`UserDataExchange`).
@MainActor
final class LearningModel: ObservableObject {
    static let shortestPassword = 6
    private static let askedKey = "model.asked"
    /// Up to 0.3.88 learning was on without asking, and only the backup password was asked for.
    private static let passwordAskedKey = "backup.asked"
    private static let patience: TimeInterval = 120

    @Published private(set) var message = ""
    @Published private(set) var backups: [URL] = []
    @Published private(set) var hasPassword = false
    /// The page shows a text field that brings the keyboard up.
    @Published private(set) var waiting = false
    @Published private(set) var busy = false
    @Published var asksForPassword = false
    /// The first opening: what 自定义模型 does, and whether to turn it on.
    @Published var introduces = false
    /// A backup that the saved password does not open.
    @Published var locked: Data?

    private weak var settings: AiSettingsModel?
    private let password = BackupPassword()
    private var exchange: UserDataExchange?
    private var poll: Task<Void, Never>?
    /// The switch waits for a password, or for the choice to go without one.
    private var turnsOn = false

    private var library: BackupLibrary? {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
            .map { BackupLibrary(folder: $0.appendingPathComponent("backup", isDirectory: true)) }
    }

    var ready: Bool { hasPassword || settings?.keyboard.encryptBackup == false }

    /// When the app opens: introduces 自定义模型 once, and packs the copy the keyboard made this week.
    func open(_ settings: AiSettingsModel, arguments: [String] = ProcessInfo.processInfo.arguments) {
        guard self.settings == nil else { return }
        self.settings = settings
        exchange = UserDataExchange(context: settings.context)
        let asked = UserDefaults.standard.bool(forKey: Self.askedKey)
        // The Keychain outlives the app: a password from before a reinstall is not one the person set here.
        if !asked, !UserDefaults.standard.bool(forKey: Self.passwordAskedKey) { password.delete() }
        refresh()
        noteReady()
        if !asked {
            if ready {
                // Chose a password, or backups without one, in an older version: everything stays as it was.
                markAsked()
            } else {
                if settings.keyboard.learning { settings.setKeyboard(\.learning, false) }
                introduces = !arguments.contains { $0.hasPrefix("-OC") }
            }
        }
        packWeekly()
    }

    func refresh() {
        hasPassword = password.read() != nil
        backups = library?.list() ?? []
    }

    private func markAsked() { UserDefaults.standard.set(true, forKey: Self.askedKey) }

    /// 打开 or 暂不打开 on the introduction page, and the switch in the settings.
    func turn(_ on: Bool) {
        guard !on || ready else { turnsOn = true; asksForPassword = true; return }
        markAsked()
        settings?.setKeyboard(\.learning, on)
        if !on, let exchange { exchange.remove(exchange.automatic) }
        introduces = false
    }

    /// The password sheet is gone, with or without an answer.
    func passwordClosed() {
        if turnsOn, ready { turn(true) }
        turnsOn = false
    }

    /// The keyboard learns, and makes its weekly copy, only when the app can finish the backup.
    private func noteReady() {
        guard let settings, settings.keyboard.backupReady != ready else { return }
        settings.setKeyboard(\.backupReady, ready)
    }

    func setPassword(_ value: String) -> Bool {
        do {
            try password.save(value)
        } catch {
            message = "无法保存密码，请重试"
            return false
        }
        settings?.setKeyboard(\.encryptBackup, true)
        refresh()
        noteReady()
        message = "备份密码已保存"
        return true
    }

    func setPlain() {
        settings?.setKeyboard(\.encryptBackup, false)
        noteReady()
    }

    func setEncrypted() {
        guard hasPassword else { asksForPassword = true; return }
        settings?.setKeyboard(\.encryptBackup, true)
        noteReady()
    }

    func setWeekly(_ on: Bool) {
        settings?.setKeyboard(\.weeklyBackup, on)
        if !on, let exchange { exchange.remove(exchange.automatic) }
    }

    // MARK: steps

    func backUp() {
        guard ready else { asksForPassword = true; return }
        ask(.export) { [weak self] exchange in
            let files = exchange.files(in: exchange.outgoing)
            exchange.remove(exchange.outgoing)
            await self?.pack(files, quiet: false)
        }
    }

    func forget() {
        ask(.forget) { [weak self] _ in self?.message = "已清空" }
    }

    func restore(_ url: URL) {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        do {
            let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
            guard size <= BackupFile.sizeLimit else { message = "文件太大"; return }
            let data = try Data(contentsOf: url)
            let encrypted = try BackupFile.isEncrypted(data)
            // The saved password first, so restoring on the same phone asks nothing.
            open(data, password: encrypted ? password.read() : nil, encrypted: encrypted)
        } catch {
            message = (error as? BackupFile.Unreadable)?.message ?? "无法读取这个文件"
        }
    }

    func restoreLocked(password: String) {
        guard let data = locked else { return }
        locked = nil
        Task { await decode(data, password: password, askAgain: false) }
    }

    private func open(_ data: Data, password: String?, encrypted: Bool) {
        if encrypted, password == nil { locked = data; return }
        Task { await decode(data, password: password, askAgain: encrypted) }
    }

    private func decode(_ data: Data, password: String?, askAgain: Bool) async {
        busy = true
        message = "正在读取备份…"
        let result = await Task.detached { Result { try BackupFile.read(data, password: password) } }.value
        busy = false
        switch result {
        case .success(let backup):
            guard !backup.files.isEmpty else { message = "备份里没有词库"; return }
            let counts = backup.counts
            ask(.merge, files: backup.files) { [weak self] _ in
                self?.message = "已合并 \(counts.words) 个词、\(counts.memories) 条输入"
            }
        case .failure(let error):
            if askAgain { message = "这份备份需要密码"; locked = data; return }
            message = (error as? BackupFile.Unreadable)?.message ?? "备份文件已损坏"
        }
    }

    private func pack(_ files: [String: String], quiet: Bool) async {
        guard let library else { return }
        let encrypted = settings?.keyboard.encryptBackup != false
        let secret = encrypted ? password.read() : nil
        if encrypted, secret == nil { if !quiet { message = "请先设置备份密码" }; return }
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""
        let backup = BackupFile(platform: "ios", version: version, created: Int64(Date().timeIntervalSince1970),
                                files: files.filter { BackupFile.allowed($0.key) })
        busy = true
        let result = await Task.detached { Result { try library.save(try backup.write(password: secret)) } }.value
        busy = false
        refresh()
        if quiet { return }
        switch result {
        case .success: message = "已备份 \(backup.counts.words) 个词、\(backup.counts.memories) 条输入。请点分享，存到别处一份"
        case .failure: message = "无法写入备份文件"
        }
    }

    private func packWeekly() {
        guard let exchange, let settings, settings.keyboard.modelOn else { return }
        let files = exchange.files(in: exchange.automatic)
        guard !files.isEmpty else { return }
        Task {
            await pack(files, quiet: true)
            exchange.remove(exchange.automatic)
        }
    }

    // MARK: the keyboard

    private func ask(_ action: UserDataExchange.Action, files: [String: String] = [:],
                     then finish: @escaping @MainActor (UserDataExchange) async -> Void) {
        guard !waiting, !busy else { return }
        guard let exchange else { message = "这个安装包没有共享区（App Group），键盘的数据取不出来"; return }
        guard let request = try? exchange.ask(action, files: files) else { message = "无法写入共享区"; return }
        message = "正在等待键盘…"
        waiting = true
        poll = Task {
            let deadline = Date().addingTimeInterval(Self.patience)
            var answer: Bool?
            while answer == nil, Date() < deadline {
                try? await Task.sleep(nanoseconds: 300_000_000)
                if Task.isCancelled { return }
                answer = exchange.answer(to: request)
            }
            waiting = false
            if answer == true {
                message = "正在处理…"
                await finish(exchange)
            } else if answer == false {
                message = "键盘没有完成。如果别的 App 正开着这个键盘，请先收起它再试"
            } else {
                message = "没有收到键盘的回应。请确认已切换到「橘脑一颗」，并在系统设置里打开「允许完全访问」"
            }
            exchange.cancel()
        }
    }

    func cancel() {
        guard waiting else { return }
        poll?.cancel()
        waiting = false
        exchange?.cancel()
        message = ""
    }
}
