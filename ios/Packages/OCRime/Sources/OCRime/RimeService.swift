// SPDX-License-Identifier: GPL-3.0-or-later
import CRime
import Foundation

/// How the user dictionary is being used by this process.
public enum UserDictionaryMode: String, Equatable, Sendable {
    /// Opened (under the cross-process lock): words are learned and kept.
    case learning
    /// Another process holds the lock: this one runs without the user dictionary and learns nothing.
    case busy
    /// No session is open (or the user dictionary is switched off by configuration).
    case off
}

/// Keeps a schema configuration open with the user dictionary switched off. librime shares one parsed
/// configuration per schema while somebody holds it, so a session created in the meantime reads
/// `enable_user_dict: false` and never opens the LevelDB.
final class SchemaConfigHold {
    private let api: UnsafeMutablePointer<RimeApi>
    private var config = RimeConfig()
    private var isOpen = false

    init?(schemaID: String) {
        guard let api = rime_get_api() else { return nil }
        self.api = api
        guard schemaID.withCString({ api.pointee.schema_open($0, &config) }) != 0 else { return nil }
        isOpen = true
        _ = "translator/enable_user_dict".withCString { api.pointee.config_set_bool(&config, $0, 0) }
    }

    deinit {
        if isOpen { _ = api.pointee.config_close(&config) }
    }
}

/// The one librime engine of the process and the one serial queue every Rime call runs on.
///
/// librime and glog are process-global. iOS may create a new keyboard controller before it has released
/// the old one, so engine lifetime must not follow any controller. Services hold *leases* while they are
/// shown and create and destroy their own *sessions*; the engine is finalised only after the last lease
/// went away and nobody asked for it again for a while (the delayed finalise belongs to the runtime, so no
/// stale controller can finalise under a new one).
///
/// The user dictionary is open exactly as long as a session is, and only under a cross-process lock. So is the
/// learner (`oc_learning_*`), which writes to it through a second librime session.
final class RimeRuntime {
    struct Configuration: Equatable {
        var sharedData: String
        var userData: String
        var modules: [String]?
        var stagingData: String? = nil
        var assetRevision: String? = nil
        var startDelay: TimeInterval = 0
    }

    static let shared = RimeRuntime()
    /// Seconds between the last lease going away and the engine being finalised (tests shorten it).
    nonisolated(unsafe) static var idleFinalizeDelay: TimeInterval = 8

    let queue = DispatchQueue(label: "io.github.ninmiao.orangecell.rime", qos: .userInteractive)

    private static let generationLock = NSLock()
    private nonisolated(unsafe) static var generationValue = 0
    /// Readable from any thread: a `RimeSession` checks it before it destroys its id.
    static var currentGeneration: Int {
        generationLock.lock(); defer { generationLock.unlock() }
        return generationValue
    }

    // Everything below is touched on `queue` only.
    private var engine: RimeEngine?
    private var configuration: Configuration?
    /// Bumped whenever the engine is (re)started or finalised; sessions of an older generation are gone.
    private(set) var generation = 0 {
        didSet {
            RimeRuntime.generationLock.lock()
            RimeRuntime.generationValue = generation
            RimeRuntime.generationLock.unlock()
        }
    }
    private var leases = 0
    private var idleToken = 0
    private var liveSessions = 0
    private var userdbLock: UserDictionaryLock?
    private(set) var userDictionaryMode = UserDictionaryMode.off

    var leaseCount: Int { leases }
    var sessionCount: Int { liveSessions }

    /// Starts the engine, or restarts it when the directories or module list changed.
    func ensureStarted(_ wanted: Configuration) -> Error? {
        if let engine, engine.isInitialized, configuration == wanted { return nil }
        finalizeLocked()
        if wanted.startDelay > 0 { Thread.sleep(forTimeInterval: wanted.startDelay) }
        let engine = RimeEngine(directories: .init(sharedData: wanted.sharedData, userData: wanted.userData,
                                                   stagingData: wanted.stagingData))
        do {
            try engine.start(modules: wanted.modules)
        } catch {
            engine.finalize()
            return error
        }
        self.engine = engine
        configuration = wanted
        generation += 1
        return nil
    }

    func finalizeLocked() {
        guard let engine else { return }
        oc_learning_stop()
        engine.finalize()
        self.engine = nil
        configuration = nil
        generation += 1
        liveSessions = 0
        userdbLock?.release()
        userdbLock = nil
        userDictionaryMode = .off
    }

    var isRunning: Bool { engine?.isInitialized == true }

    // MARK: leases

    func retainLease() {
        leases += 1
        idleToken += 1   // a pending idle finalise is void
    }

    func releaseLease() {
        leases = max(0, leases - 1)
        guard leases == 0 else { return }
        idleToken += 1
        let token = idleToken
        queue.asyncAfter(deadline: .now() + Self.idleFinalizeDelay) { [self] in
            guard token == idleToken, leases == 0, liveSessions == 0 else { return }
            finalizeLocked()
        }
    }

    // MARK: sessions and the user dictionary

    /// Opens a session. The first session of the process takes the cross-process lock; without it the
    /// session is created while the schema configuration says "no user dictionary".
    func openSession(_ service: RimeServiceConfiguration) -> RimeSession? {
        var tookLock = false
        if liveSessions == 0 {
            userdbLock?.release()
            userdbLock = nil
            if service.useUserDictionary {
                if let lock = UserDictionaryLock.acquire(path: service.userDictionaryLockPath, timeout: 0.3) {
                    userdbLock = lock
                    userDictionaryMode = .learning
                    tookLock = true
                } else {
                    userDictionaryMode = .busy
                }
            } else {
                userDictionaryMode = .off
            }
        }
        let schemaIDs = Set(["orangecell_wanxiang", "orangecell_wanxiang_lts", "rime_ai_simp", service.userDictionarySchema])
        let holds = userDictionaryMode == .learning ? [] : schemaIDs.compactMap { SchemaConfigHold(schemaID: $0) }
        defer { withExtendedLifetime(holds) {} }
        guard let session = RimeSession(generation: generation) else {
            if tookLock { userdbLock?.release(); userdbLock = nil; userDictionaryMode = .off }
            return nil
        }
        if let id = service.schemaID, session.currentSchema() != id {
            _ = session.selectSchema(id)
        }
        // Another keyboard process may have learned in the meantime: its file is read again.
        if tookLock { oc_learning_start(service.sharedDataDirectory, service.personalPath) }
        liveSessions += 1
        return session
    }

    /// Closes a session. The last one takes the learner along: it keeps what is waiting and closes its own
    /// session, so librime closes the LevelDB, and only then the lock goes.
    func close(_ session: RimeSession) {
        guard session.generation == generation else { return session.markStale() }
        if liveSessions <= 1 { oc_learning_stop() }
        session.close()
        liveSessions = max(0, liveSessions - 1)
        if liveSessions == 0 {
            userdbLock?.release()
            userdbLock = nil
            userDictionaryMode = .off
        }
    }

    /// Copies learned data out or in: nobody types meanwhile, in this process or another one.
    func perform(_ action: UserDataAction, service: RimeServiceConfiguration, engine wanted: Configuration) -> Bool {
        guard liveSessions == 0 else { return false }
        retainLease()
        defer { releaseLease() }
        guard ensureStarted(wanted) == nil,
              let lock = UserDictionaryLock.acquire(path: service.userDictionaryLockPath, timeout: 2) else { return false }
        defer { lock.release() }
        // librime writes its own copy first; only the one in the folder that was asked for is wanted.
        defer { try? FileManager.default.removeItem(atPath: (service.userDataDirectory as NSString).appendingPathComponent("sync")) }
        switch action {
        case .export(let folder): return oc_userdata_export(service.personalPath, folder) != 0
        case .merge(let folder): return oc_userdata_import(service.personalPath, folder) != 0
        case .forget: return oc_userdata_forget(service.personalPath) != 0
        }
    }
}

/// Thread-safe front door to librime for one keyboard (one session at a time). Every call runs on the shared
/// serial queue, so key presses are processed in order and never concurrently, whichever thread they come
/// from. The asynchronous methods deliver on the main queue in the order they were issued; the `Sync`
/// variants block the caller (tests, tools).
///
/// `start` (keyboard shown) takes a lease and opens the session; `deactivate` (keyboard hidden) closes the
/// session, which closes and flushes the user dictionary, and gives the lease back.
public final class RimeService {
    public let configuration: RimeServiceConfiguration
    private let runtime = RimeRuntime.shared
    // Touched on the runtime queue only.
    private var session: RimeSession?
    private var sessionGeneration = -1
    private var lastError: Error?
    private var leased = false
    private var traditional: Bool?
    private var asciiMode: Bool?
    private var learning = true
    /// The composition holds something picked from further down the list.
    private var picked = false

    public init(configuration: RimeServiceConfiguration) {
        self.configuration = configuration
    }

    deinit {
        // On the Rime queue: the session goes (and with it the user dictionary), the lease goes back. The
        // engine stays up; another controller may already be using it.
        let leftover = session
        let wasLeased = leased
        runtime.queue.async { [runtime] in
            if let leftover { runtime.close(leftover) }
            if wasLeased { runtime.releaseLease() }
        }
    }

    private var runtimeConfiguration: RimeRuntime.Configuration {
        .init(sharedData: configuration.sharedDataDirectory, userData: configuration.userDataDirectory,
              modules: configuration.modules, stagingData: configuration.stagingDirectory,
              assetRevision: configuration.assetRevision, startDelay: configuration.startDelay)
    }

    // MARK: lifecycle

    /// Starts the engine and opens the session now (otherwise they start with the first key). Completion on main.
    public func start(completion: ((Error?) -> Void)? = nil) {
        scheduleStart(completion.map { handler in { error, _ in handler(error) } })
    }

    public func start(reportingDictionaryMode completion: @escaping (Error?, UserDictionaryMode) -> Void) {
        scheduleStart(completion)
    }

    private func scheduleStart(_ completion: ((Error?, UserDictionaryMode) -> Void)?) {
        runtime.queue.async { [self] in
            let error = startLocked()
            let mode = runtime.userDictionaryMode
            if let completion { DispatchQueue.main.async { completion(error, mode) } }
        }
    }

    @discardableResult
    public func startSync() -> Error? {
        runtime.queue.sync { startLocked() }
    }

    /// The keyboard went away: closes the session (the user dictionary is flushed and closed) and gives the
    /// lease back. The engine itself is finalised later, by the runtime, if nobody needs it.
    public func deactivate(completion: (() -> Void)? = nil) {
        runtime.queue.async { [self] in
            deactivateLocked()
            if let completion { DispatchQueue.main.async { completion() } }
        }
    }

    public func deactivateSync() {
        runtime.queue.sync { deactivateLocked() }
    }

    /// Explicit stop: deactivate and finalise the engine now when nobody else uses it (tests, tools).
    public func stop(completion: (() -> Void)? = nil) {
        runtime.queue.async { [self] in
            stopLocked()
            if let completion { DispatchQueue.main.async { completion() } }
        }
    }

    public func stopSync() {
        runtime.queue.sync { stopLocked() }
    }

    public var isRunning: Bool {
        runtime.queue.sync { runtime.isRunning && session != nil && sessionGeneration == runtime.generation }
    }

    public var startError: Error? {
        runtime.queue.sync { lastError }
    }

    /// Whether this process learns (`learning`) or runs without the user dictionary (`busy`).
    public var userDictionaryMode: UserDictionaryMode {
        runtime.queue.sync { runtime.userDictionaryMode }
    }

    /// Releases memory when the system asks for it, unless a composition is in progress: the session
    /// (and the dictionary mapped by it) goes, the next key opens a new one.
    public func handleMemoryWarning() {
        runtime.queue.async { [self] in
            oc_typing_release()
            guard session != nil, sessionGeneration == runtime.generation else { return }
            var probe = RimeUpdate()
            session?.snapshot(limit: 0, into: &probe)
            if !probe.isComposing { closeSessionLocked() }
        }
    }

    // MARK: learning (shared/native-core/src/learner.h)

    /// Off: nothing is learned from corrections and nothing learned from them is used (a setting, private fields).
    public func setLearning(_ enabled: Bool) {
        runtime.queue.async { self.learning = enabled }
    }

    /// An AI correction of the letters `raw` was adopted.
    public func learnCorrection(of raw: String, as text: String) {
        runtime.queue.async {
            guard let session = self.session, self.sessionGeneration == self.runtime.generation else { return }
            self.learn(raw, as: text, source: 2, teach: true, in: session)
        }
    }

    /// The person deletes the text that was just committed: it was not what they wanted.
    public func withdrawLearning() {
        runtime.queue.async { oc_learning_withdraw() }
    }

    /// Copies learned data out or in. The session closes for it; the next key or `start` opens it again.
    /// Completion on main, with `false` when anything failed or another keyboard process holds the dictionary.
    public func perform(_ action: UserDataAction, completion: @escaping (Bool) -> Void) {
        runtime.queue.async {
            let done = self.performLocked(action)
            DispatchQueue.main.async { completion(done) }
        }
    }

    /// `onlyWhenClosed`: gives up when this keyboard is on screen again, instead of closing its session.
    public func performSync(_ action: UserDataAction, onlyWhenClosed: Bool = false) -> Bool {
        runtime.queue.sync { onlyWhenClosed && session != nil ? false : performLocked(action) }
    }

    /// Waits for what `learnCorrection` and the like put on the queue, and keeps it at once (tests).
    func settleSync() {
        runtime.queue.sync {
            guard session != nil else { return }
            closeSessionLocked()
            _ = startLocked()
        }
    }

    // MARK: typing, asynchronous (completion on main, in issue order)

    /// `tap`: where the finger was, for a letter of the touch keyboard.
    public func process(_ key: RimeKey, literalDigits: Bool = false, tap: LetterTapCosts? = nil,
                        completion: @escaping (RimeUpdate) -> Void) {
        deliver(completion) { self.processLocked(key, literalDigits: literalDigits, tap: tap) }
    }

    public func moveCompositionCursor(by offset: Int, completion: @escaping (RimeUpdate) -> Void) {
        deliver(completion) {
            guard let session = self.activeSession() else { return Self.failedUpdate }
            return self.finish(session, handled: session.moveCompositionCursor(by: offset))
        }
    }

    /// Selects the candidate at `index`. With `expecting`, nothing is selected when the candidate at that
    /// index is not the one the person saw (the list moved on in the meantime).
    public func select(candidateAt index: Int, expecting: String? = nil, completion: @escaping (RimeUpdate) -> Void) {
        deliver(completion) { self.selectLocked(index, expecting: expecting) }
    }

    public func changePage(backward: Bool, completion: @escaping (RimeUpdate) -> Void) {
        deliver(completion) { self.changePageLocked(backward) }
    }

    public func clear(completion: @escaping (RimeUpdate) -> Void) {
        deliver(completion) { self.clearLocked() }
    }

    /// Confirms the current composition before a literal insert, including any raw tail.
    public func commitComposition(completion: @escaping (RimeUpdate) -> Void) {
        deliver(completion) {
            guard let session = self.activeSession() else { return Self.failedUpdate }
            if let place = session.preferred { return self.selectLocked(place, expecting: nil) }
            let raw = session.rawInput()
            let handled = session.commitComposition()
            var update = self.finish(session, handled: handled)
            if update.commit == nil, !raw.isEmpty { update.commit = raw }
            return update
        }
    }

    public func setTraditional(_ enabled: Bool, completion: @escaping (RimeUpdate) -> Void) {
        deliver(completion) {
            let session = self.activeSession()
            self.traditional = enabled
            guard let session else { return Self.failedUpdate }
            session.setOption("traditionalization", enabled)
            return self.finish(session, handled: true)
        }
    }

    public func setAsciiMode(_ enabled: Bool, completion: @escaping (RimeUpdate) -> Void) {
        deliver(completion) { self.setAsciiModeLocked(enabled) }
    }

    public func refresh(completion: @escaping (RimeUpdate) -> Void) {
        deliver(completion) { self.refreshLocked() }
    }

    /// The state again with up to `limit` candidates (the expanded candidate grid asks for more than the bar shows).
    public func refresh(limit: Int, completion: @escaping (RimeUpdate) -> Void) {
        deliver(completion) { self.refreshLocked(limit: limit) }
    }

    // MARK: typing, synchronous

    public func processSync(_ key: RimeKey) -> RimeUpdate { runtime.queue.sync { processLocked(key) } }
    public func selectSync(candidateAt index: Int) -> RimeUpdate { runtime.queue.sync { selectLocked(index, expecting: nil) } }
    public func changePageSync(backward: Bool) -> RimeUpdate { runtime.queue.sync { changePageLocked(backward) } }
    public func clearSync() -> RimeUpdate { runtime.queue.sync { clearLocked() } }
    public func setAsciiModeSync(_ enabled: Bool) -> RimeUpdate { runtime.queue.sync { setAsciiModeLocked(enabled) } }
    public func refreshSync() -> RimeUpdate { runtime.queue.sync { refreshLocked() } }

    /// Types a whole string key by key (letters, punctuation) and returns the last
    /// update, with every commit that happened along the way concatenated.
    public func typeSync(_ text: String) -> RimeUpdate {
        runtime.queue.sync {
            var last = RimeUpdate()
            var committed = ""
            for character in text {
                guard let key = RimeKey.character(character) else { continue }
                last = processLocked(key)
                if let commit = last.commit { committed += commit }
            }
            last.commit = committed.isEmpty ? nil : committed
            return last
        }
    }

    // MARK: implementation (runtime queue only)

    private func deliver(_ completion: @escaping (RimeUpdate) -> Void, _ work: @escaping () -> RimeUpdate) {
        runtime.queue.async {
            let update = work()
            DispatchQueue.main.async { completion(update) }
        }
    }

    private func startLocked() -> Error? {
        if !leased {
            runtime.retainLease()
            leased = true
        }
        if let error = runtime.ensureStarted(runtimeConfiguration) {
            lastError = error
            session?.markStale()
            session = nil
            return error
        }
        if session != nil, sessionGeneration == runtime.generation { return nil }
        session?.markStale()   // the engine was restarted since this session was created
        session = nil
        guard let fresh = runtime.openSession(configuration) else {
            lastError = RimeEngineError.sessionUnavailable
            return lastError
        }
        if let traditional { fresh.setOption("traditionalization", traditional) }
        if let asciiMode { fresh.setOption("ascii_mode", asciiMode) }
        session = fresh
        sessionGeneration = runtime.generation
        lastError = nil
        return nil
    }

    /// Destroys this service's librime session: the user dictionary is flushed and closed.
    private func closeSessionLocked() {
        if let session { runtime.close(session) }
        session = nil
        picked = false
    }

    private func deactivateLocked() {
        closeSessionLocked()
        if leased {
            runtime.releaseLease()
            leased = false
        }
    }

    private func stopLocked() {
        deactivateLocked()
        if runtime.leaseCount == 0 { runtime.finalizeLocked() }
    }

    private func performLocked(_ action: UserDataAction) -> Bool {
        closeSessionLocked()
        return runtime.perform(action, service: configuration, engine: runtimeConfiguration)
    }

    /// What a key gets back when the engine or its session cannot start: nothing handled, `engineFailed` set.
    private static var failedUpdate: RimeUpdate {
        var update = RimeUpdate()
        update.engineFailed = true
        return update
    }

    private func activeSession() -> RimeSession? {
        _ = startLocked()
        oc_learning_enable(learning ? 1 : 0)
        return session
    }

    /// `typed` became `text`. Nothing is kept for a moment, so deleting the text right away takes it back.
    private func learn(_ typed: String, as text: String, source: Int32, teach: Bool, in session: RimeSession) {
        guard learning, typed.utf8.count > 1, let schema = session.currentSchema() else { return }
        oc_learning_enable(1)
        oc_learning_chosen(schema, session.option("traditionalization") ? 1 : 0, typed, text, source, teach ? 1 : 0)
        runtime.queue.asyncAfter(deadline: .now() + .milliseconds(Int(OC_LEARNING_SETTLE_MS) + 100)) { _ = oc_learning_settle() }
    }

    /// The state after an operation. A commit is followed by the flush key, so what was learned is
    /// on disk before the next key (a killed keyboard process keeps it).
    private func finish(_ session: RimeSession, handled: Bool, limit: Int? = nil) -> RimeUpdate {
        var update = RimeUpdate()
        update.handled = handled
        update.commit = session.takeCommit()
        if let commit = update.commit {
            learn(session.composedInput, as: commit, source: picked ? 1 : 0, teach: false, in: session)
        }
        let count = limit ?? configuration.maxCandidates
        session.snapshot(limit: count, into: &update)
        session.supplement(&update, directory: configuration.sharedDataDirectory, limit: count)
        session.composedInput = update.rawInput
        if !update.isComposing { picked = false }
        if update.commit != nil { session.flushLearning() }
        return update
    }

    /// Space and punctuation confirm the first candidate. Letters and digits continue the input, and with candidates
    /// on screen `'` separates syllables while `-`, `=` and `.` turn the page (key_bindings.yaml).
    private static func confirms(_ key: RimeKey) -> Bool {
        guard key.mask == 0, (32...126).contains(key.code), let scalar = UnicodeScalar(UInt32(key.code)) else { return false }
        return !CharacterSet.alphanumerics.contains(scalar) && !"'-=.".unicodeScalars.contains(scalar)
    }

    private func processLocked(_ key: RimeKey, literalDigits: Bool = false, tap: LetterTapCosts? = nil) -> RimeUpdate {
        guard let session = activeSession() else { return Self.failedUpdate }
        if let place = session.preferred, Self.confirms(key) {
            // Rime does not know the candidate on screen and would confirm its own.
            let chosen = selectLocked(place, expecting: nil)
            guard key != .space, let text = chosen.commit else { return chosen }
            var next = finish(session, handled: session.process(key))
            next.commit = text + (next.commit ?? "")
            return next
        }
        if key.mask == 0, (97...122).contains(key.code) {
            let costs = tap?.count == 26 ? tap! : []
            costs.withUnsafeBufferPointer { oc_learning_tap(CChar(key.code), costs.isEmpty ? nil : $0.baseAddress) }
        }
        if key == .enter { session.moveCompositionCursorToEnd() }
        return finish(session, handled: literalDigits ? session.processKeyboardKey(key) : session.process(key))
    }

    private func selectLocked(_ index: Int, expecting: String?) -> RimeUpdate {
        guard let session = activeSession() else { return Self.failedUpdate }
        if !session.typingChoices.isEmpty {
            guard session.typingChoices.indices.contains(index), session.rawInput() == session.typingInput else {
                return finish(session, handled: false)
            }
            let choice = session.typingChoices[index]
            if let expecting, expecting != choice.candidate.text { return finish(session, handled: false) }
            if let native = choice.nativeIndex {
                guard session.candidateText(at: native) == choice.candidate.text else {
                    return finish(session, handled: false)
                }
                picked = picked || index > 0
                return finish(session, handled: session.selectCandidate(at: native))
            }
            learn(session.typingInput, as: choice.candidate.text, source: index > 0 ? 1 : 0, teach: true, in: session)
            session.clearComposition()
            var selected = finish(session, handled: true)
            selected.commit = choice.candidate.text
            return selected
        }
        if let expecting, session.candidateText(at: index) != expecting {
            return finish(session, handled: false)
        }
        picked = picked || index > 0
        return finish(session, handled: session.selectCandidate(at: index))
    }

    private func changePageLocked(_ backward: Bool) -> RimeUpdate {
        guard let session = activeSession() else { return Self.failedUpdate }
        return finish(session, handled: session.changePage(backward: backward))
    }

    private func clearLocked() -> RimeUpdate {
        guard let session = activeSession() else { return Self.failedUpdate }
        session.clearComposition()
        return finish(session, handled: true)
    }

    private func setAsciiModeLocked(_ enabled: Bool) -> RimeUpdate {
        let session = activeSession()
        asciiMode = enabled
        guard let session else { return Self.failedUpdate }
        session.setOption("ascii_mode", enabled)
        return finish(session, handled: true)
    }

    private func refreshLocked(limit: Int? = nil) -> RimeUpdate {
        guard let session = activeSession() else { return Self.failedUpdate }
        return finish(session, handled: true, limit: limit)
    }
}
