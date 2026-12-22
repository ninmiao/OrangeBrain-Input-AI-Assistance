// SPDX-License-Identifier: GPL-3.0-or-later
import Darwin
import UIKit
import XCTest
@testable import OCKeyboardUI
@testable import OCRime

/// Respelling, learning from what was chosen and copies of it, with the dictionary CI compiles. The same checks run
/// on Windows against the C interface (windows/tests/ios_typing_test.cpp); these add the Swift side.
final class LearningTests: XCTestCase {
    private let word = "橘脑一颗"
    private let sentence = "今天晚上一起吃饭"
    /// `j` for `n`, from the row above: librime's own correction only knows neighbours in the same row.
    private let slip = "jintianwanshajgyiqichifan"

    private func temporaryDirectory() -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("oc-learn-\(UUID().uuidString)", isDirectory: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: url) }
        return url
    }

    private func makeConfiguration(_ user: URL, schema: String = "orangecell_wanxiang") throws -> RimeServiceConfiguration {
        guard let shared = ProcessInfo.processInfo.environment["OC_RIME_SHARED"], !shared.isEmpty else {
            throw XCTSkip("OC_RIME_SHARED is not set")
        }
        return RimeServiceConfiguration(sharedDataDirectory: shared, userDataDirectory: user.path, schemaID: schema, userDictionarySchema: schema)
    }

    private func makeService(_ user: URL, schema: String = "orangecell_wanxiang") throws -> RimeService {
        let service = RimeService(configuration: try makeConfiguration(user, schema: schema))
        XCTAssertNil(service.startSync())
        return service
    }

    private func typed(_ letters: String, _ service: RimeService) -> [RimeCandidate] {
        defer { _ = service.clearSync() }
        return service.typeSync(letters).candidates
    }

    private func personal(_ user: URL) -> String {
        (try? String(contentsOf: user.appendingPathComponent("personal.tsv"), encoding: .utf8)) ?? ""
    }

    private func process(_ letter: Character, tap: LetterTapCosts?, _ service: RimeService) throws -> RimeUpdate {
        let answered = expectation(description: "key \(letter)")
        var result = RimeUpdate()
        service.process(try XCTUnwrap(RimeKey.character(letter)), tap: tap) { result = $0; answered.fulfill() }
        wait(for: [answered], timeout: 10)
        return result
    }

    func testAWholeSentenceWithASlipIsRespelledAndCommitsWithSpace() throws {
        let service = try makeService(temporaryDirectory())
        defer { service.stopSync() }
        let update = service.typeSync(slip)
        XCTAssertEqual(update.candidates.first?.text, sentence)
        XCTAssertTrue(update.candidates.first?.comment.contains("wanshangyiqichifan") == true, "it says which pinyin it took")
        XCTAssertEqual(update.rawInput, slip, "what was typed stays")
        let committed = service.processSync(.space)
        XCTAssertEqual(committed.commit, sentence)
        XCTAssertFalse(committed.isComposing)
        XCTAssertEqual(typed("nihao", service).first?.text, "你好")
    }

    /// librime's own correction puts other words in front of a finished syllable (`mu`: 你).
    func testAFinishedSyllableKeepsTheOrderWithoutCorrection() throws {
        let syllables = ["mu", "bu", "lu", "shou", "jing", "zhao", "wo", "ma"]
        let exact = try makeService(temporaryDirectory(), schema: "orangecell_wanxiang_exact")
        let wanted = syllables.map { typed($0, exact).first?.text ?? "" }
        exact.stopSync()
        let service = try makeService(temporaryDirectory())
        defer { service.stopSync() }
        for (syllable, character) in zip(syllables, wanted) {
            let update = service.typeSync(syllable)
            XCTAssertEqual(update.candidates.first?.text, character, syllable)
            XCTAssertEqual(character.count, 1, syllable)
            XCTAssertEqual(service.processSync(.space).commit, character, "space takes what is shown first")
        }
    }

    func testWithTheCorrectionOffNothingIsRespelled() throws {
        let service = try makeService(temporaryDirectory(), schema: "orangecell_wanxiang_exact")
        defer { service.stopSync() }
        XCTAssertFalse(typed(slip, service).contains { $0.comment.contains("→") })
    }

    func testAnAiCorrectionIsLearnedAndDeletingItRightAwayTakesItBack() throws {
        let user = temporaryDirectory()
        let service = try makeService(user)
        defer { service.stopSync() }
        XCTAssertFalse(typed("junaoyike", service).contains { $0.text == word })

        service.learnCorrection(of: "junsoyike", as: word)
        service.withdrawLearning()
        service.settleSync()
        XCTAssertFalse(typed("junaoyike", service).contains { $0.text == word }, "deleted: not learned")
        XCTAssertFalse(personal(user).contains("junsoyike"))

        service.learnCorrection(of: "junsoyike", as: word)
        service.settleSync()
        XCTAssertEqual(typed("junaoyike", service).first?.text, word, "the right pinyin finds the new word")
        XCTAssertTrue(typed("junsoyike", service).contains { $0.text == word }, "the same slip finds it")
        XCTAssertTrue(personal(user).contains("junsoyike"))
    }

    func testNothingIsLearnedWhileLearningIsOff() throws {
        let user = temporaryDirectory()
        let service = try makeService(user)
        defer { service.stopSync() }
        service.setLearning(false)
        service.learnCorrection(of: "junsoyike", as: word)
        service.settleSync()
        XCTAssertFalse(typed("junaoyike", service).contains { $0.text == word })
        XCTAssertFalse(personal(user).contains("junsoyike"))
        XCTAssertEqual(typed(slip, service).first?.text, sentence, "the correction itself still works")
    }

    func testATapBetweenTwoKeysDecidesWhatWasMeant() throws {
        let service = try makeService(temporaryDirectory())
        defer { service.stopSync() }
        func type(_ letters: String, p other: Float) throws -> [RimeCandidate] {
            var update = RimeUpdate()
            for letter in letters {
                var costs = LetterTapCosts(repeating: 20, count: 26)
                costs[Int(letter.asciiValue!) - 97] = 0
                if letter == "p" { costs[14] = other }
                update = try process(letter, tap: costs, service)
            }
            _ = service.clearSync()
            return update.candidates
        }
        XCTAssertEqual(try type("wpmen", p: 0.3).first?.text, "我们")
    }

    func testWhatWasLearnedMovesToAnotherPhone() throws {
        let user = temporaryDirectory(), other = temporaryDirectory(), copy = temporaryDirectory()
        let service = try makeService(user)
        service.learnCorrection(of: "junsoyike", as: word)
        XCTAssertFalse(service.performSync(.export(to: copy.path), onlyWhenClosed: true), "the keyboard is on screen")
        XCTAssertTrue(service.performSync(.export(to: copy.path)))
        let names = try FileManager.default.contentsOfDirectory(atPath: copy.path).sorted()
        XCTAssertEqual(names, ["orangecell_wanxiang.userdb.txt", "personal.tsv"])
        XCTAssertTrue(try String(contentsOf: copy.appendingPathComponent(names[0]), encoding: .utf8).contains(word))
        XCTAssertFalse(FileManager.default.fileExists(atPath: user.appendingPathComponent("sync").path), "no second readable copy")
        XCTAssertEqual(typed("junaoyike", service).first?.text, word, "typing goes on after a backup")

        XCTAssertTrue(service.performSync(.forget))
        XCTAssertFalse(personal(user).contains("junsoyike"))
        XCTAssertEqual(typed("junaoyike", service).first?.text, word, "Rime's own words stay")
        service.stopSync()

        let fresh = try makeService(other)
        XCTAssertFalse(typed("junaoyike", fresh).contains { $0.text == word })
        XCTAssertTrue(fresh.performSync(.merge(from: copy.path)))
        XCTAssertTrue(fresh.performSync(.merge(from: copy.path)), "twice changes nothing")
        XCTAssertEqual(typed("junaoyike", fresh).first?.text, word)
        XCTAssertTrue(typed("junsoyike", fresh).contains { $0.text == word })
        XCTAssertFalse(fresh.performSync(.merge(from: other.appendingPathComponent("none").path)))
        fresh.stopSync()
    }

    /// iOS kills a process that keeps a locked file open in the background, so the learner must not hold the dictionary.
    func testHidingTheKeyboardClosesTheDictionaryTheLearnerUses() throws {
        let user = temporaryDirectory()
        let service = try makeService(user)
        defer { service.stopSync() }
        service.learnCorrection(of: "junsoyike", as: word)
        _ = typed(slip, service)   // opens the second session
        service.deactivateSync()
        var open: [String] = []
        var buffer = [CChar](repeating: 0, count: Int(MAXPATHLEN))
        for descriptor in 0..<2048 where fcntl(Int32(descriptor), F_GETPATH, &buffer) != -1 {
            open.append(String(cString: buffer))
        }
        XCTAssertEqual(open.filter { $0.contains(user.lastPathComponent) }, [])
        XCTAssertTrue(personal(user).contains("junsoyike"), "what was waiting is kept")
    }

    func testWhileAnotherKeyboardHoldsTheDictionaryNothingIsLearned() throws {
        let user = temporaryDirectory()
        let configuration = try makeConfiguration(user)
        try FileManager.default.createDirectory(at: user, withIntermediateDirectories: true)
        let lock = try XCTUnwrap(UserDictionaryLock.acquire(path: configuration.userDictionaryLockPath, timeout: 0.1))
        let service = RimeService(configuration: configuration)
        XCTAssertNil(service.startSync())
        XCTAssertEqual(service.userDictionaryMode, .busy)
        service.learnCorrection(of: "junsoyike", as: word)
        _ = typed("nihao", service)
        service.deactivateSync()
        XCTAssertFalse(service.performSync(.export(to: temporaryDirectory().path)))
        XCTAssertFalse(personal(user).contains("junsoyike"))
        lock.release()
        service.stopSync()
    }
}

/// Where the finger was, and the margin beside A and L.
@MainActor
final class LetterTapTests: XCTestCase {
    /// Rows of a phone keyboard: ten, nine and seven keys of the same width.
    private var centers: [CGPoint?] {
        var centers = [CGPoint?](repeating: nil, count: 26)
        for (row, letters) in ["qwertyuiop", "asdfghjkl", "zxcvbnm"].enumerated() {
            let left: CGFloat = [20, 40, 80][row]
            for (index, letter) in letters.enumerated() {
                centers[Int(letter.asciiValue!) - 97] = CGPoint(x: left + CGFloat(index) * 40, y: 25 + CGFloat(row) * 54)
            }
        }
        return centers
    }

    private func costs(_ letter: Character, _ dx: CGFloat, _ dy: CGFloat = 0) throws -> LetterTapCosts {
        let hit = Int(letter.asciiValue!) - 97
        let home = try XCTUnwrap(centers[hit])
        return try XCTUnwrap(LetterTap.costs(hit: hit, at: CGPoint(x: home.x + dx, y: home.y + dy), centers: centers))
    }

    func testCostsFollowTheDistance() throws {
        let p = 15, o = 14
        let middle = try costs("p", 0), edge = try costs("p", -18)
        XCTAssertEqual(middle.count, 26)
        XCTAssertEqual(middle[p], 0)
        XCTAssertGreaterThan(middle[o], 5, "in the middle of P: O is unlikely")
        XCTAssertLessThan(edge[o], 1, "at its edge: O is almost as likely")
        XCTAssertEqual(edge[p], 0)
        XCTAssertTrue(middle.allSatisfy { (0...LetterTap.farAway).contains($0) })
        XCTAssertNil(LetterTap.costs(hit: 0, at: .zero, centers: []))
    }

    private final class Finger: UITouch {
        var point = CGPoint.zero
        weak var keyboard: UIView?
        override func location(in view: UIView?) -> CGPoint {
            guard let view, let keyboard else { return point }
            return keyboard.convert(point, to: view)
        }
    }

    /// The tap goes to A (nearest key), and used to be dropped because it is more than 12 points away from it.
    func testATapInTheMarginBesideAIsTyped() throws {
        let keyboard = UIView(frame: CGRect(x: 0, y: 0, width: 390, height: 200))
        let key = KeyButton(spec: KeySpec(id: "a", action: .character("a"), title: "A", weight: 1, style: .normal))
        key.frame = CGRect(x: 40, y: 50, width: 34, height: 44)
        keyboard.addSubview(key)
        var taps = 0
        key.onTap = { _ in taps += 1 }
        func tap(from start: CGPoint, to end: CGPoint) {
            let finger = Finger()
            finger.keyboard = keyboard
            finger.point = start
            guard key.beginTracking(finger, with: nil) else { return }
            finger.point = end
            _ = key.continueTracking(finger, with: nil)
            key.endTracking(finger, with: nil)
        }
        tap(from: CGPoint(x: 5, y: 70), to: CGPoint(x: 7, y: 71))
        XCTAssertEqual(taps, 1, "35 points left of A")
        XCTAssertEqual(key.touchDown, CGPoint(x: 5, y: 70))
        tap(from: CGPoint(x: 55, y: 70), to: CGPoint(x: 55, y: 70))
        XCTAssertEqual(taps, 2)
        tap(from: CGPoint(x: 55, y: 70), to: CGPoint(x: 150, y: 70))
        XCTAssertEqual(taps, 2, "the finger left the key")
    }
}