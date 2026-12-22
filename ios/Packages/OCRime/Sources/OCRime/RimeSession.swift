// SPDX-License-Identifier: GPL-3.0-or-later
import CRime
import Foundation

/// One librime session (one composition). Not thread-safe; `RimeService` owns it
/// and calls it from its serial queue only.
final class RimeSession {
    struct Choice {
        let candidate: RimeCandidate
        let nativeIndex: Int?
    }

    /// What is shown when it differs from Rime's own list: corrections and remembered texts are in it.
    private(set) var typingChoices: [Choice] = []
    private(set) var typingInput = ""
    /// The place of the highlighted choice, when Rime would confirm another one (space, punctuation).
    private(set) var preferred: Int?
    /// The letters as they were before the current operation: what a commit stands for.
    var composedInput = ""

    func supplement(_ update: inout RimeUpdate, directory: String, limit: Int) {
        typingChoices.removeAll(keepingCapacity: true)
        typingInput = ""
        preferred = nil
        let raw = update.rawInput
        // Part of the text is already chosen when the composition holds characters.
        guard limit > 0, update.isComposing, !update.asciiMode,
              !update.preedit.unicodeScalars.contains(where: { (0x3400...0x9fff).contains($0.value) }),
              let schema = currentSchema() else {
            _ = oc_typing_candidates(directory, nil, 0, raw, nil)   // the taps still follow the letters
            return
        }
        let offered = update.candidates.map(\.text).joined(separator: "\n")
        guard let list = oc_typing_candidates(directory, schema, option("traditionalization") ? 1 : 0, raw, offered) else { return }
        for row in String(cString: list).split(separator: "\n") {
            let fields = row.split(separator: "\t", omittingEmptySubsequences: false)
            guard fields.count == 3, let index = Int(fields[2]) else { continue }
            if index < 0 {
                typingChoices.append(Choice(candidate: RimeCandidate(text: String(fields[0]), comment: String(fields[1])), nativeIndex: nil))
            } else if update.candidates.indices.contains(index) {
                typingChoices.append(Choice(candidate: update.candidates[index], nativeIndex: index))
            }
        }
        guard !typingChoices.isEmpty else { return }
        typingInput = raw
        if typingChoices.count > limit { typingChoices.removeLast(typingChoices.count - limit) }
        update.candidates = typingChoices.map(\.candidate)
        // The highlight is a place on screen: the next page starts where it would in Rime's own list.
        let place = update.highlighted
        if typingChoices.indices.contains(place), typingChoices[place].nativeIndex != place { preferred = place }
    }

    private let api: UnsafeMutablePointer<RimeApi>
    private(set) var id: RimeSessionId = 0
    /// The engine generation this session was created in (see `RimeRuntime.currentGeneration`).
    let generation: Int
    init?(generation: Int) {
        guard let api = rime_get_api() else { return nil }
        self.api = api
        self.generation = generation
        id = api.pointee.create_session()
        if id == 0 { return nil }
    }

    /// Set when the engine was finalised underneath this session. librime session ids
    /// are addresses and may be reused by the next engine, so a stale id must never be destroyed.
    private var stale = false

    func markStale() { stale = true }

    deinit { close() }

    /// Destroys the librime session now (`RimeRuntime.close` does it, which also counts the open sessions).
    func close() {
        // A session of an older engine generation is already gone (its id may even belong to a new
        // session by now), so only the current generation is destroyed.
        if id != 0, !stale, generation == RimeRuntime.currentGeneration { _ = api.pointee.destroy_session(id) }
        id = 0
    }

    // MARK: input

    /// Returns whether librime consumed the key.
    func process(_ key: RimeKey) -> Bool {
        api.pointee.process_key(id, key.code, key.mask) != 0
    }

    // A digit inside pinyin is literal input (product names, train numbers). Rime normally
    // interprets it as a candidate number. The soft keyboard already selects candidates by tap.
    func processKeyboardKey(_ key: RimeKey) -> Bool {
        guard key.mask == 0, (48...57).contains(key.code) || (65...90).contains(key.code) || (97...122).contains(key.code),
              let scalar = UnicodeScalar(UInt32(key.code)) else { return process(key) }
        let input = rawInput()
        guard !input.isEmpty, (48...57).contains(key.code) || input.utf8.contains(where: { (48...57).contains($0) }),
              input.utf8.allSatisfy({ $0 < 128 }) else { return process(key) }
        guard input.utf8.count < 300 else { return true }
        let caret = min(api.pointee.get_caret_pos(id), input.utf8.count)
        var next = input
        next.insert(Character(scalar), at: next.index(next.startIndex, offsetBy: caret))
        guard next.withCString({ api.pointee.set_input(id, $0) }) != 0 else { return false }
        api.pointee.set_caret_pos(id, caret + 1)
        return true
    }

    func selectCandidate(at index: Int) -> Bool {
        api.pointee.select_candidate(id, index) != 0
    }

    func changePage(backward: Bool) -> Bool {
        api.pointee.change_page(id, backward ? 1 : 0) != 0
    }

    func clearComposition() {
        api.pointee.clear_composition(id)
    }

    func moveCompositionCursor(by offset: Int) -> Bool {
        let input = rawInput()
        guard !input.isEmpty, offset != 0 else { return false }
        let bytes = input.utf8
        let positions = input.indices.map { bytes.distance(from: bytes.startIndex, to: $0) } + [bytes.count]
        let caret = api.pointee.get_caret_pos(id)
        let current = positions.lastIndex(where: { $0 <= caret }) ?? 0
        let distance = min(max(offset, -current), positions.count - 1 - current)
        let target = positions[current + distance]
        guard target != caret else { return false }
        api.pointee.set_caret_pos(id, target)
        return true
    }

    /// Return commits only the letters up to the caret; the ones after it would be lost.
    func moveCompositionCursorToEnd() {
        let end = rawInput().utf8.count
        if api.pointee.get_caret_pos(id) < end { api.pointee.set_caret_pos(id, end) }
    }

    /// A key no processor handles. librime commits the pending user-dictionary transaction when a key stays
    /// unhandled (`Memory::OnUnhandledKey`), so this writes what was just learned to disk without
    /// waiting for the next commit or for the session to end.
    @discardableResult
    func flushLearning() -> Bool {
        api.pointee.process_key(id, RimeSession.voidSymbol, 0) != 0
    }

    static let voidSymbol: Int32 = 0xFFFFFF

    /// The letters the person typed for the current composition (what Rime calls the input).
    func rawInput() -> String {
        guard let input = api.pointee.get_input(id) else { return "" }
        return String(cString: input)
    }

    /// The text of the candidate at `index` of the whole list, if there is one.
    func candidateText(at index: Int) -> String? {
        var iterator = RimeCandidateListIterator()
        guard api.pointee.candidate_list_begin(id, &iterator) != 0 else { return nil }
        defer { api.pointee.candidate_list_end(&iterator) }
        var position = 0
        while api.pointee.candidate_list_next(&iterator) != 0 {
            if position == index { return iterator.candidate.text.map { String(cString: $0) } }
            position += 1
        }
        return nil
    }

    @discardableResult
    func commitComposition() -> Bool {
        api.pointee.commit_composition(id) != 0
    }

    func setOption(_ name: String, _ value: Bool) {
        name.withCString { api.pointee.set_option(id, $0, value ? 1 : 0) }
    }

    func option(_ name: String) -> Bool {
        name.withCString { api.pointee.get_option(id, $0) != 0 }
    }

    func selectSchema(_ schemaID: String) -> Bool {
        schemaID.withCString { api.pointee.select_schema(id, $0) != 0 }
    }

    func currentSchema() -> String? {
        let capacity = 128
        var buffer = [CChar](repeating: 0, count: capacity)
        guard api.pointee.get_current_schema(id, &buffer, capacity) != 0 else { return nil }
        return String(cString: buffer)
    }

    // MARK: output

    /// Text to insert into the document, consumed (librime clears it).
    func takeCommit() -> String? {
        var commit = RimeCommit()
        commit.data_size = Int32(MemoryLayout<RimeCommit>.size - MemoryLayout<Int32>.size)
        guard api.pointee.get_commit(id, &commit) != 0 else { return nil }
        defer { _ = api.pointee.free_commit(&commit) }
        guard let text = commit.text else { return nil }
        let string = String(cString: text)
        return string.isEmpty ? nil : string
    }

    /// Composition and candidates. `limit` caps the number of candidates read.
    func snapshot(limit: Int, into update: inout RimeUpdate) {
        var context = RimeContext()
        context.data_size = Int32(MemoryLayout<RimeContext>.size - MemoryLayout<Int32>.size)
        if api.pointee.get_context(id, &context) != 0 {
            defer { _ = api.pointee.free_context(&context) }
            let composition = context.composition
            let preedit = composition.preedit.map { String(cString: $0) } ?? ""
            update.preedit = preedit
            update.cursor = RimeSession.characterOffset(in: preedit, byteOffset: Int(composition.cursor_pos))
            update.selectionStart = RimeSession.characterOffset(in: preedit, byteOffset: Int(composition.sel_start))
            update.selectionEnd = RimeSession.characterOffset(in: preedit, byteOffset: Int(composition.sel_end))
            update.isComposing = composition.length > 0
            update.rawInput = update.isComposing ? rawInput() : ""
            let menu = context.menu
            update.pageSize = Int(menu.page_size)
            update.pageNumber = Int(menu.page_no)
            update.isLastPage = menu.is_last_page != 0
            update.highlighted = Int(menu.page_no) * Int(menu.page_size) + Int(menu.highlighted_candidate_index)
            if update.isComposing { update.candidates = readCandidates(limit: limit) }
        }
        update.asciiMode = option("ascii_mode")
    }

    private func readCandidates(limit: Int) -> [RimeCandidate] {
        var result: [RimeCandidate] = []
        var iterator = RimeCandidateListIterator()
        guard api.pointee.candidate_list_begin(id, &iterator) != 0 else { return result }
        defer { api.pointee.candidate_list_end(&iterator) }
        while result.count < limit, api.pointee.candidate_list_next(&iterator) != 0 {
            let text = iterator.candidate.text.map { String(cString: $0) } ?? ""
            let comment = iterator.candidate.comment.map { String(cString: $0) } ?? ""
            result.append(RimeCandidate(text: text, comment: comment))
        }
        return result
    }

    /// librime reports positions as UTF-8 byte offsets.
    static func characterOffset(in string: String, byteOffset: Int) -> Int {
        let bytes = Array(string.utf8)
        let clamped = max(0, min(byteOffset, bytes.count))
        return String(decoding: bytes[0..<clamped], as: UTF8.self).count
    }
}
