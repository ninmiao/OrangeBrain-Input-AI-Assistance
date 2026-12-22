// SPDX-License-Identifier: GPL-3.0-or-later
import XCTest
@testable import OCCore

/// The same two files Android and Windows read in their tests (tests/backup/make_fixtures.py wrote them).
final class BackupFileTests: XCTestCase {
    private func fixture(_ name: String) throws -> Data {
        let folder = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("tests/backup")
        return try Data(contentsOf: folder.appendingPathComponent(name))
    }

    private func message(_ work: () throws -> Void) -> String? {
        do { try work(); return nil } catch { return (error as? BackupFile.Unreadable)?.message ?? "\(error)" }
    }

    func testFilesOfTheOtherSystemsAreRead() throws {
        let plain = try fixture("plain.ocbackup"), encrypted = try fixture("encrypted.ocbackup")
        XCTAssertFalse(try BackupFile.isEncrypted(plain))
        XCTAssertTrue(try BackupFile.isEncrypted(encrypted))
        let backup = try BackupFile.read(plain, password: nil)
        // é as one character and as e with an accent: the same password.
        for password in ["橘脑 Caf\u{E9} 123", "橘脑 Cafe\u{301} 123"] {
            XCTAssertEqual(try BackupFile.read(encrypted, password: password).files, backup.files)
        }
        XCTAssertEqual(backup.created, 1_766_000_000)
        XCTAssertTrue(try XCTUnwrap(backup.files[BackupFile.personal]).contains("text\tzongguo\t中国\t2\t1766000000"))
        XCTAssertTrue(try XCTUnwrap(backup.files["orangecell_wanxiang.userdb.txt"]).contains("橘脑一颗"))
        XCTAssertGreaterThan(backup.counts.words, 0)
        XCTAssertGreaterThan(backup.counts.memories, 0)
        XCTAssertNotNil(message { _ = try BackupFile.read(encrypted, password: "wrong password") })
        XCTAssertNotNil(message { _ = try BackupFile.read(encrypted, password: nil) })
    }

    func testWhatIsWrittenIsReadBackAndNothingLeaks() throws {
        let backup = BackupFile(platform: "ios", version: "0.3.0", created: 1_766_000_001,
                                files: ["personal.tsv": "text\tzongguo\t中国\t2\t1766000000\n", "rime_ice.userdb.txt": "zhong guo \t中国\tc=1\n"])
        XCTAssertEqual(try BackupFile.read(backup.write(password: nil), password: nil), backup)
        let data = try backup.write(password: "橘脑 123", rounds: 2000)
        XCTAssertEqual(try BackupFile.read(data, password: "橘脑 123"), backup)
        for text in ["中国", "zongguo", "OrangeCell"] { XCTAssertNil(data.range(of: Data(text.utf8)), text) }
        XCTAssertNotEqual(data, try backup.write(password: "橘脑 123", rounds: 2000), "a new salt every time")
        // Any changed byte is noticed, in the header too.
        for index in [8, 12, 30, 60, data.count - 1] {
            var damaged = data
            damaged[index] ^= 1
            XCTAssertNotNil(message { _ = try BackupFile.read(damaged, password: "橘脑 123") }, "byte \(index)")
        }
        XCTAssertNotNil(message { _ = try BackupFile.isEncrypted(Data("not a backup at all, only some text in a file".utf8)) })
        XCTAssertNotNil(message { _ = try BackupFile.isEncrypted(Data()) })
        var newer = data
        newer[6] = 2
        XCTAssertEqual(message { _ = try BackupFile.isEncrypted(newer) }, BackupFile.Unreadable.newer.message)
    }

    func testOnlyKnownFileNamesAreTaken() throws {
        let names = ["personal.tsv", "orangecell_wanxiang.userdb.txt", "../evil.userdb.txt", "a/b.userdb.txt", ".userdb.txt", ".x.userdb.txt", "default.yaml"]
        let backup = BackupFile(platform: "ios", version: "", created: 0, files: Dictionary(uniqueKeysWithValues: names.map { ($0, "x") }))
        let read = try BackupFile.read(backup.write(password: nil), password: nil)
        XCTAssertEqual(read.files.keys.sorted(), ["orangecell_wanxiang.userdb.txt", "personal.tsv"])
        XCTAssertFalse(BackupFile.allowed(String(repeating: "a", count: 82) + ".userdb.txt"))
        XCTAssertTrue(BackupFile.allowed(String(repeating: "a", count: 81) + ".userdb.txt"))
    }

    func testTheFolderKeepsFiveOfItsOwnAndEverythingElse() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("oc-backups-\(UUID().uuidString)", isDirectory: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: folder) }
        let library = BackupLibrary(folder: folder)
        XCTAssertEqual(library.list(), [])
        let start = Date(timeIntervalSince1970: 1_766_000_000)
        func save(_ number: Int) throws -> URL {
            let day = start.addingTimeInterval(Double(number) * 86_400)
            let file = try library.save(Data([UInt8(number)]), now: day)
            try FileManager.default.setAttributes([.modificationDate: day], ofItemAtPath: file.path)
            return file
        }
        let first = try save(0)
        XCTAssertTrue(first.lastPathComponent.hasPrefix("OrangeCell-ios-2025"), first.lastPathComponent)
        let copied = folder.appendingPathComponent("OrangeCell-android-20250101-000000.ocbackup")
        try Data([1]).write(to: copied)
        try FileManager.default.setAttributes([.modificationDate: start.addingTimeInterval(-86_400)], ofItemAtPath: copied.path)
        var newest = first
        for number in 1...6 { newest = try save(number) }
        let names = library.list().map(\.lastPathComponent)
        XCTAssertEqual(names.first, newest.lastPathComponent)
        XCTAssertEqual(names.filter { $0.hasPrefix("OrangeCell-ios-") }.count, 5)
        XCTAssertEqual(names.last, copied.lastPathComponent, "a file from another system stays")
        XCTAssertFalse(names.contains(first.lastPathComponent))
    }
}