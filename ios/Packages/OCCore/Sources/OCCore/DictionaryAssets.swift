// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation

public enum DictionaryAsset: String, CaseIterable, Codable, Sendable {
    case wanxiang, ice, grammar
    public var title: String {
        switch self { case .wanxiang: return "万象词表"; case .ice: return "雾凇词表"; case .grammar: return "万象语法模型" }
    }
    public var schema: String { self == .ice ? "rime_ai_simp" : "orangecell_wanxiang" }
    public var repository: String {
        switch self { case .wanxiang: return "amzxyz/rime-wanxiang"; case .ice: return "iDvel/rime-ice"; case .grammar: return "amzxyz/rime-wanxiang-data" }
    }
    public var filename: String {
        switch self { case .wanxiang: return "rime-wanxiang-base.zip"; case .ice: return "cn_dicts.zip"; case .grammar: return "wanxiang-lts-zh-hans.gram" }
    }
}

public struct DictionaryReceipt: Codable, Equatable, Sendable {
    public let version: String
    public let sha256: String
    public let size: Int64
    public let revision: UUID
    public let compiler: String
    public init(version: String, sha256: String, size: Int64, revision: UUID = UUID(), compiler: String) {
        self.version = version; self.sha256 = sha256; self.size = size; self.revision = revision; self.compiler = compiler
    }
    public static func validDigest(_ text: String) -> Bool {
        text.utf8.count == 64 && text.utf8.allSatisfy { (48...57).contains($0) || (97...102).contains($0) }
    }
    public func directory(in root: URL, kind: DictionaryAsset) -> URL {
        root.appendingPathComponent(kind.rawValue).appendingPathComponent(revision.uuidString)
    }
    public static func read(_ kind: DictionaryAsset, in root: URL) -> Self? {
        let url = root.appendingPathComponent(kind.rawValue).appendingPathComponent("active.json")
        guard let data = try? Data(contentsOf: url), let r = try? JSONDecoder().decode(Self.self, from: data),
              validDigest(r.sha256), r.size > 0 else { return nil }
        return r
    }
    public func publish(_ kind: DictionaryAsset, in root: URL) throws {
        let file = root.appendingPathComponent(kind.rawValue).appendingPathComponent("active.json")
        try JSONEncoder().encode(self).write(to: file, options: .atomic)
    }
    public func installed(_ kind: DictionaryAsset, in root: URL, compiler: String) -> URL? {
        let dir = directory(in: root, kind: kind)
        if kind == .grammar {
            let file = dir.appendingPathComponent(kind.filename)
            guard let length = try? file.resourceValues(forKeys: [.fileSizeKey]).fileSize,
                  Int64(length) == size else { return nil }
            return file
        }
        let build = dir.appendingPathComponent("build")
        let dict = "orangecell_\(kind.rawValue)_d_" + sha256.prefix(12)
        let required = [kind.schema + ".schema.yaml", dict + ".prism.bin", dict + ".table.bin"] +
            (kind == .wanxiang ? ["orangecell_wanxiang_lts.schema.yaml"] : [])
        guard self.compiler == compiler, required.allSatisfy({
            ((try? build.appendingPathComponent($0).resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0) > 0
        }) else { return nil }
        return build
    }
}
