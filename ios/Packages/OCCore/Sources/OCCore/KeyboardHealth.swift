// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation

/// Why the keyboard "cannot load" on the phone: the system kills an extension that uses too much memory or
/// takes too long to start, and the person only sees an empty or missing keyboard. The keyboard keeps a small
/// record in the App Group (`diagnostics/keyboard-health.json`) so the next start, and the app's diagnostics
/// page, can tell what happened:
///
/// * `visible` is written when the keyboard appears and cleared when it goes away normally. If a new process
///   finds it still set, the previous process died while it was on screen (memory limit, start-up watchdog or a
///   crash): that becomes an `AbnormalExit` with the last stage and memory it reached.
/// * Memory is sampled at fixed stages (loaded, engine ready, first candidates) and at every diagnostics tick,
///   keeping the peak, so an exit can be matched with how big the process was.
/// * After an exit while the grammar model was loaded, the keyboard starts without it for a while
///   (`grammarPausedUntil`), so a model that does not fit cannot keep the keyboard from loading.
public struct KeyboardHealth: Codable, Equatable, Sendable {
    public struct Session: Codable, Equatable, Sendable {
        public var startedAt: Date
        public var processID: Int32
        public var appVersion: String
        public var grammar: Bool
        /// Last stage reached: `loaded`, `appearing`, `engine`, `candidates`, `typing`.
        public var stage: String
        /// Memory (phys_footprint, MB) at each stage, and the highest value seen in this session.
        public var stageMB: [String: Double]
        public var peakMB: Double?
        public var lastSampleAt: Date
        /// Process start to viewDidLoad (first appearance of a process only), time spent inside
        /// viewWillAppear, and viewWillAppear to viewDidAppear. iOS falls back to the system keyboard when
        /// the extension takes too long to show; these say whether that is launch or appearing.
        public var launchMs: Double?
        public var willAppearMs: Double?
        public var shownMs: Double?

        public init(startedAt: Date, processID: Int32, appVersion: String, grammar: Bool, stage: String) {
            self.startedAt = startedAt
            self.processID = processID
            self.appVersion = appVersion
            self.grammar = grammar
            self.stage = stage
            stageMB = [:]
            lastSampleAt = startedAt
        }
    }

    public struct AbnormalExit: Codable, Equatable, Sendable {
        public var detectedAt: Date
        public var session: Session
    }

    public var visible: Session?
    /// Newest last, at most `maxExits`.
    public var abnormalExits: [AbnormalExit] = []
    public var cleanSessions = 0
    public var grammarPausedUntil: Date?
    /// Sessions that ended normally but never reached viewDidAppear: the system gave up on showing the
    /// keyboard (and switched to another one) while this process stayed alive. Newest last.
    public var incompleteAppears: [Session]?
    /// The slowest launch and appearance seen (ms), to compare with the ones that failed.
    public var slowestLaunchMs: Double?
    public var slowestShownMs: Double?
    /// The highest memory any recorded session reached.
    public var peakMB: Double?

    public static let maxExits = 8
    /// How long the grammar model stays off after it was loaded when the keyboard died.
    public static let grammarPause: TimeInterval = 24 * 3600

    public init() {}

    /// A new keyboard process starts: an earlier session that never ended normally was cut off.
    public mutating func processStarted(now: Date, processID: Int32) {
        guard let previous = visible, previous.processID != processID else { return }
        abnormalExits.append(AbnormalExit(detectedAt: now, session: previous))
        if abnormalExits.count > Self.maxExits { abnormalExits.removeFirst(abnormalExits.count - Self.maxExits) }
        if previous.grammar { grammarPausedUntil = now.addingTimeInterval(Self.grammarPause) }
        visible = nil
    }

    public func grammarPaused(now: Date) -> Bool {
        grammarPausedUntil.map { now < $0 } ?? false
    }

    public mutating func appeared(now: Date, processID: Int32, appVersion: String, grammar: Bool, memoryMB: Double?) {
        var session = visible?.processID == processID ? visible! : Session(startedAt: now, processID: processID, appVersion: appVersion, grammar: grammar, stage: "appearing")
        session.grammar = grammar
        visible = session
        record(stage: "appearing", memoryMB: memoryMB, now: now)
    }

    /// Records a stage (or only the memory with `stage == nil`) for the visible session.
    public mutating func record(stage: String?, memoryMB: Double?, now: Date) {
        guard var session = visible else { return }
        if let stage {
            session.stage = stage
            if let memoryMB, session.stageMB[stage] == nil { session.stageMB[stage] = (memoryMB * 10).rounded() / 10 }
        }
        if let memoryMB {
            let rounded = (memoryMB * 10).rounded() / 10
            session.peakMB = max(session.peakMB ?? 0, rounded)
            peakMB = max(peakMB ?? 0, rounded)
        }
        session.lastSampleAt = now
        visible = session
    }

    /// The keyboard went away normally (hidden, host in the background).
    public mutating func disappeared() {
        guard let session = visible else { return }
        visible = nil
        cleanSessions += 1
        if let value = session.launchMs { slowestLaunchMs = max(slowestLaunchMs ?? 0, value.rounded()) }
        if let value = session.shownMs { slowestShownMs = max(slowestShownMs ?? 0, value.rounded()) }
        if session.stageMB["appeared"] == nil {
            var list = incompleteAppears ?? []
            list.append(session)
            if list.count > Self.maxExits { list.removeFirst(list.count - Self.maxExits) }
            incompleteAppears = list
        }
    }

    /// One line per exit for the diagnostics page.
    public var exitSummaries: [String] {
        let format = ISO8601DateFormatter()
        return abnormalExits.reversed().map { exit in
            let s = exit.session
            let memory = s.peakMB.map { String(format: "%.1f MB", $0) } ?? "?"
            return "\(format.string(from: s.startedAt)) · \(s.appVersion) · 停在 \(s.stage) · 峰值 \(memory)" + (s.grammar ? " · 语法模型开" : "")
        }
    }

    /// One line per session that was never shown.
    public var incompleteSummaries: [String] {
        let format = ISO8601DateFormatter()
        func ms(_ value: Double?) -> String { value.map { String(format: "%.0f ms", $0) } ?? "?" }
        return (incompleteAppears ?? []).reversed().map { s in
            "\(format.string(from: s.startedAt)) · 启动 \(ms(s.launchMs)) · viewWillAppear \(ms(s.willAppearMs)) · 停在 \(s.stage)"
        }
    }
}

/// Reads and writes `keyboard-health.json` (App Group when available, else the process's private folder).
public enum KeyboardHealthStore {
    static let fileName = "keyboard-health.json"

    public static func url(in context: AppGroupContext) -> URL? {
        (DiagnosticsFiles.directory(in: context) ?? DiagnosticsFiles.privateDirectory())?.appendingPathComponent(fileName)
    }

    public static func load(in context: AppGroupContext) -> KeyboardHealth {
        guard let url = url(in: context), let data = try? Data(contentsOf: url),
              let health = try? DiagnosticsFiles.decoder().decode(KeyboardHealth.self, from: data) else { return KeyboardHealth() }
        return health
    }

    @discardableResult
    public static func save(_ health: KeyboardHealth, in context: AppGroupContext) -> Bool {
        guard let url = url(in: context), let data = try? DiagnosticsFiles.encoder().encode(health) else { return false }
        return (try? data.write(to: url, options: [.atomic])) != nil
    }
}
