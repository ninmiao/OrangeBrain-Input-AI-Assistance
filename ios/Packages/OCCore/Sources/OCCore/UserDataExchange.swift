// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation

/// App Group `exchange/`. What the keyboard learned is in its private folder, which the app cannot read, so the app
/// leaves a request here and the keyboard answers the next time it appears (docs/ai/personal-model-design.md,
/// section 4.3). Without Full Access the keyboard sees nothing of this folder and no answer comes.
///
/// The folder holds readable text only between the two steps; whoever takes the files deletes them.
public struct UserDataExchange: Sendable {
    public enum Action: String, Codable, Sendable { case export, merge, forget }

    public struct Request: Codable, Equatable, Sendable {
        public var id: String
        public var action: Action
        public var created: Date
    }

    public struct Reply: Codable, Equatable, Sendable {
        public var id: String
        public var done: Bool
    }

    /// An older request is dropped: the person has long left the page that waited for it.
    static let patience: TimeInterval = 10 * 60
    static let weekly: TimeInterval = 7 * 24 * 60 * 60

    private let root: URL
    /// Files the keyboard copied out.
    public var outgoing: URL { root.appendingPathComponent("out", isDirectory: true) }
    /// Files the keyboard is to take in.
    public var incoming: URL { root.appendingPathComponent("in", isDirectory: true) }
    /// The weekly copy that waits for the app.
    public var automatic: URL { root.appendingPathComponent("weekly", isDirectory: true) }
    private var request: URL { root.appendingPathComponent("request.json") }
    private var reply: URL { root.appendingPathComponent("reply.json") }
    private var stamp: URL { root.appendingPathComponent("exported-at") }

    public init?(context: AppGroupContext) {
        guard let root = context.sharedDirectory("exchange") else { return nil }
        self.root = root
        #if canImport(Darwin)
        var marked = root
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? marked.setResourceValues(values)
        #endif
    }

    init(root: URL) { self.root = root }

    // MARK: the app

    /// Leaves a request. `files` go along with `merge`.
    public func ask(_ action: Action, files: [String: String] = [:], now: Date = Date()) throws -> Request {
        cancel()
        if action == .merge {
            try FileManager.default.createDirectory(at: incoming, withIntermediateDirectories: true)
            for (name, text) in files {
                guard !name.isEmpty, !name.contains("/"), !name.hasPrefix(".") else { continue }
                try Data(text.utf8).write(to: incoming.appendingPathComponent(name), options: [.atomic])
            }
        }
        let next = Request(id: UUID().uuidString, action: action, created: now)
        try JSONEncoder().encode(next).write(to: request, options: [.atomic])
        return next
    }

    /// `nil` while the keyboard has not answered.
    public func answer(to asked: Request) -> Bool? {
        guard let data = try? Data(contentsOf: reply), let found = try? JSONDecoder().decode(Reply.self, from: data),
              found.id == asked.id else { return nil }
        return found.done
    }

    public func remove(_ folder: URL) { try? FileManager.default.removeItem(at: folder) }

    public func files(in folder: URL) -> [String: String] {
        var files: [String: String] = [:]
        for name in (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? [] {
            if let text = try? String(contentsOf: folder.appendingPathComponent(name), encoding: .utf8) { files[name] = text }
        }
        return files
    }

    /// Withdraws the request and removes everything that went with it.
    public func cancel() {
        for url in [request, reply, incoming, outgoing] { try? FileManager.default.removeItem(at: url) }
    }

    // MARK: the keyboard

    /// Takes the waiting request, if there is one. Only one keyboard process gets it.
    public func claim(now: Date = Date()) -> Request? {
        guard let data = try? Data(contentsOf: request) else { return nil }
        guard (try? FileManager.default.removeItem(at: request)) != nil,
              let found = try? JSONDecoder().decode(Request.self, from: data) else { return nil }
        guard abs(now.timeIntervalSince(found.created)) < Self.patience else { cancel(); return nil }
        try? FileManager.default.removeItem(at: outgoing)
        return found
    }

    public func finish(_ asked: Request, done: Bool, now: Date = Date()) {
        if asked.action == .merge { try? FileManager.default.removeItem(at: incoming) }
        if asked.action == .export, done { markExported(now) }
        try? JSONEncoder().encode(Reply(id: asked.id, done: done)).write(to: reply, options: [.atomic])
    }

    /// The last copy, asked for or automatic, is more than a week old.
    public func weeklyIsDue(now: Date = Date()) -> Bool {
        guard let text = try? String(contentsOf: stamp, encoding: .utf8), let last = TimeInterval(text) else { return true }
        return abs(now.timeIntervalSince1970 - last) >= Self.weekly
    }

    /// `export` fills the folder it is given. The copy appears complete or not at all.
    public func exportWeekly(now: Date = Date(), _ export: (URL) -> Bool) {
        let part = root.appendingPathComponent("weekly.part", isDirectory: true)
        try? FileManager.default.removeItem(at: part)
        defer { try? FileManager.default.removeItem(at: part) }
        guard export(part) else { return }
        try? FileManager.default.removeItem(at: automatic)
        guard (try? FileManager.default.moveItem(at: part, to: automatic)) != nil else { return }
        markExported(now)
    }

    private func markExported(_ now: Date) {
        try? Data(String(Int(now.timeIntervalSince1970)).utf8).write(to: stamp, options: [.atomic])
    }
}
