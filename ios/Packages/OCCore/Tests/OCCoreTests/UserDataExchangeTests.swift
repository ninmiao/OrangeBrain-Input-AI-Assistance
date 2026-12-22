// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation
import XCTest
@testable import OCCore

/// The app asks, the keyboard answers the next time it appears, and nothing readable stays behind.
final class UserDataExchangeTests: XCTestCase {
    private func makeExchange() throws -> (UserDataExchange, URL) {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("oc-exchange-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: root) }
        return (UserDataExchange(root: root), root)
    }

    private func fill(_ folder: URL, _ files: [String: String]) -> Bool {
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            for (name, text) in files { try Data(text.utf8).write(to: folder.appendingPathComponent(name)) }
            return true
        } catch {
            return false
        }
    }

    private func names(_ root: URL) throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: root.path).sorted()
    }

    func testAnExportIsAnsweredOnceAndLeavesNothingReadable() throws {
        let (exchange, root) = try makeExchange()
        XCTAssertNil(exchange.claim(), "nobody asked")
        let request = try exchange.ask(.export)
        XCTAssertNil(exchange.answer(to: request))
        let claimed = try XCTUnwrap(exchange.claim())
        XCTAssertEqual(claimed.id, request.id)
        XCTAssertEqual(claimed.action, .export)
        XCTAssertNil(exchange.claim(), "a second keyboard process gets nothing")
        XCTAssertTrue(fill(exchange.outgoing, ["personal.tsv": "text\ta\tb\t1\t2\n"]))
        XCTAssertTrue(exchange.weeklyIsDue())
        exchange.finish(claimed, done: true)
        XCTAssertFalse(exchange.weeklyIsDue(), "a copy that was asked for counts as this week's")
        XCTAssertEqual(exchange.answer(to: request), true)
        XCTAssertEqual(exchange.files(in: exchange.outgoing), ["personal.tsv": "text\ta\tb\t1\t2\n"])
        exchange.cancel()
        XCTAssertEqual(try names(root), ["exported-at"])
    }

    func testAMergeBringsItsFilesAndTheKeyboardRemovesThem() throws {
        let (exchange, root) = try makeExchange()
        let request = try exchange.ask(.merge, files: ["personal.tsv": "one", "../outside.txt": "two", ".hidden": "three"])
        XCTAssertEqual(exchange.files(in: exchange.incoming), ["personal.tsv": "one"], "only plain file names are written")
        let claimed = try XCTUnwrap(exchange.claim())
        exchange.finish(claimed, done: false)
        XCTAssertEqual(exchange.answer(to: request), false)
        XCTAssertFalse(FileManager.default.fileExists(atPath: exchange.incoming.path))
        XCTAssertTrue(exchange.weeklyIsDue(), "a merge is not a copy")
        // The next request does not see the old answer.
        let next = try exchange.ask(.forget)
        XCTAssertNil(exchange.answer(to: next))
        exchange.cancel()
        XCTAssertEqual(try names(root), [])
    }

    func testAnOldRequestIsDropped() throws {
        let (exchange, _) = try makeExchange()
        _ = try exchange.ask(.merge, files: ["personal.tsv": "one"], now: Date(timeIntervalSinceNow: -3600))
        XCTAssertNil(exchange.claim())
        XCTAssertFalse(FileManager.default.fileExists(atPath: exchange.incoming.path), "its files go too")
    }

    func testTheWeeklyCopyIsCompleteOrAbsent() throws {
        let (exchange, root) = try makeExchange()
        let now = Date()
        XCTAssertTrue(exchange.weeklyIsDue(now: now))
        exchange.exportWeekly(now: now) { folder in _ = self.fill(folder, ["personal.tsv": "half"]); return false }
        XCTAssertEqual(try names(root), [])
        XCTAssertTrue(exchange.weeklyIsDue(now: now), "a failed copy is tried again")
        exchange.exportWeekly(now: now) { self.fill($0, ["personal.tsv": "whole"]) }
        XCTAssertEqual(exchange.files(in: exchange.automatic), ["personal.tsv": "whole"])
        XCTAssertEqual(try names(root), ["exported-at", "weekly"])
        XCTAssertFalse(exchange.weeklyIsDue(now: now.addingTimeInterval(6 * 24 * 3600)))
        XCTAssertTrue(exchange.weeklyIsDue(now: now.addingTimeInterval(8 * 24 * 3600)))
        // Asking for something else leaves the weekly copy for the app.
        _ = try exchange.ask(.export)
        exchange.cancel()
        XCTAssertEqual(exchange.files(in: exchange.automatic), ["personal.tsv": "whole"])
    }

    func testTheModelIsOffByDefaultAndItsBackupsAreEncrypted() throws {
        for settings in [KeyboardSettings(), try JSONDecoder().decode(KeyboardSettings.self, from: Data("{\"numberRow\":true}".utf8))] {
            XCTAssertFalse(settings.learning)
            XCTAssertFalse(settings.modelOn)
            XCTAssertTrue(settings.encryptBackup)
            XCTAssertTrue(settings.weeklyBackup)
            XCTAssertFalse(settings.backupReady, "no copy before the person chose a password or none")
        }
        var changed = KeyboardSettings()
        changed.learning = true
        XCTAssertFalse(changed.modelOn, "on in an older version, where nobody was asked")
        changed.backupReady = true
        XCTAssertTrue(changed.modelOn)
        changed.encryptBackup = false
        let read = try JSONDecoder().decode(KeyboardSettings.self, from: JSONEncoder().encode(changed))
        XCTAssertEqual(read, changed)
    }
}