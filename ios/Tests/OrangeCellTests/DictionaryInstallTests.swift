// SPDX-License-Identifier: GPL-3.0-or-later
import CryptoKit
import Foundation
import OCCore
import OCRime
import XCTest
import ZIPFoundation

final class DictionaryInstallTests: XCTestCase {
    func testOfflineUpdateActivatesCompiledIceAndRejectsDamagedReplacement() throws {
        let path = try XCTUnwrap(ProcessInfo.processInfo.environment["OC_RIME_SHARED"])
        let bundled = URL(fileURLWithPath: path)
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? fm.removeItem(at: root) }
        let tables = root.appendingPathComponent("cn_dicts")
        try fm.createDirectory(at: tables, withIntermediateDirectories: true)
        let file = root.appendingPathComponent("fixture.zip")
        do {
            let archive = try Archive(url: file, accessMode: .create)
            for name in ["8105", "base", "ext", "tencent", "others"] {
                let entry = "cn_dicts/" + name + ".dict.yaml"
                let table = "---\nname: \(name)\nversion: '1'\nsort: by_weight\n...\n冰\tbing\t100\n灯\tdeng\t100\n冰灯\tbing deng\t900\n"
                try Data(table.utf8).write(to: root.appendingPathComponent(entry))
                try archive.addEntry(with: entry, relativeTo: root, compressionMethod: .deflate)
            }
        }
        let bytes = try Data(contentsOf: file)
        let digest = SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined()
        let compiler = try XCTUnwrap(RimeEngine.version())
        let good = DictionaryReceipt(version: "test", sha256: digest, size: Int64(bytes.count), compiler: compiler)
        try DictionaryInstaller.install(.ice, file: file, receipt: good, root: root, bundled: bundled)
        let stage = try XCTUnwrap(good.installed(.ice, in: root, compiler: compiler))
        XCTAssertNil(good.installed(.ice, in: root, compiler: "older"))
        let ime = RimeService(configuration: .init(sharedDataDirectory: path, userDataDirectory: root.appendingPathComponent("private").path,
                                                    schemaID: DictionaryAsset.ice.schema, stagingDirectory: stage.path))
        XCTAssertNil(ime.startSync())
        XCTAssertTrue(ime.typeSync("bingdeng").candidates.contains { $0.text == "冰灯" })
        ime.stopSync()
        let bad = DictionaryReceipt(version: "bad", sha256: String(repeating: "0", count: 64), size: good.size, compiler: compiler)
        XCTAssertThrowsError(try DictionaryInstaller.install(.ice, file: file, receipt: bad, root: root, bundled: bundled))
        XCTAssertEqual(DictionaryReceipt.read(.ice, in: root), good)
    }
}
