// SPDX-License-Identifier: GPL-3.0-or-later
import CryptoKit
import Foundation
import OCCore
import OCRime
import ZIPFoundation

enum DictionaryInstaller {
    struct Download {
        let url: URL
        let receipt: DictionaryReceipt
    }
    private struct Release: Decodable {
        let tag_name: String
        let assets: [Asset]
        struct Asset: Decodable { let name: String; let size: Int64; let digest: String?; let browser_download_url: URL }
    }

    static func discover(_ kind: DictionaryAsset, compiler: String) async throws -> Download {
        let route = kind == .grammar ? "tags/LTS" : "latest"
        let url = URL(string: "https://api.github.com/repos/\(kind.repository)/releases/\(route)")!
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 25)
        request.setValue("OrangeCell-iOS", forHTTPHeaderField: "User-Agent")
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
            throw AiStoreError("GitHub 返回 HTTP \((response as? HTTPURLResponse)?.statusCode ?? 0)，请稍后重试。")
        }
        let release = try JSONDecoder().decode(Release.self, from: data)
        guard let asset = release.assets.first(where: { $0.name == kind.filename }),
              let digest = asset.digest, digest.hasPrefix("sha256:"), (1...800_000_000).contains(asset.size),
              DictionaryReceipt.validDigest(String(digest.dropFirst(7))),
              asset.browser_download_url.absoluteString.hasPrefix("https://github.com/\(kind.repository)/releases/download/") else {
            throw AiStoreError("上游发布缺少 \(kind.filename) 或有效的 SHA-256。")
        }
        return Download(url: asset.browser_download_url, receipt: .init(version: release.tag_name, sha256: String(digest.dropFirst(7)),
                                                                       size: asset.size, compiler: compiler))
    }

    static func verify(_ url: URL, receipt: DictionaryReceipt) throws {
        let length = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
        guard Int64(length) == receipt.size else { throw AiStoreError("文件大小不匹配，请重试下载。") }
        var sha = SHA256()
        let stream = try FileHandle(forReadingFrom: url)
        defer { try? stream.close() }
        while let chunk = try stream.read(upToCount: 512 * 1024), !chunk.isEmpty {
            try Task.checkCancellation()
            sha.update(data: chunk)
        }
        let digest = sha.finalize().map { String(format: "%02x", $0) }.joined()
        guard digest == receipt.sha256 else { throw AiStoreError("SHA-256 校验失败。") }
    }

    static func install(_ kind: DictionaryAsset, file: URL, receipt: DictionaryReceipt, root: URL, bundled: URL) throws {
        try verify(file, receipt: receipt)
        let fm = FileManager.default
        let revision = receipt.directory(in: root, kind: kind)
        try fm.createDirectory(at: revision, withIntermediateDirectories: true)
        var published = false
        defer { if !published { try? fm.removeItem(at: revision) } }
        let saved = revision.appendingPathComponent(kind.filename)
        // Preserve the verified archive for an offline redeploy. A local clone avoids doubling the grammar on APFS.
        do { try fm.linkItem(at: file, to: saved) } catch { try fm.copyItem(at: file, to: saved) }
        if kind != .grammar { try compile(kind, archive: saved, revision: revision, receipt: receipt, bundled: bundled) }
        try Task.checkCancellation()
        guard receipt.installed(kind, in: root, compiler: receipt.compiler) != nil else { throw AiStoreError("部署产物不完整。") }
        let previous = DictionaryReceipt.read(kind, in: root)
        try receipt.publish(kind, in: root)
        published = true
        // Keep the previous generation for keyboard processes already reading it.
        let parent = revision.deletingLastPathComponent()
        for url in (try? fm.contentsOfDirectory(at: parent, includingPropertiesForKeys: nil)) ?? [] {
            guard let id = UUID(uuidString: url.lastPathComponent), id != receipt.revision, id != previous?.revision else { continue }
            try? fm.removeItem(at: url)
        }
    }

    private static func compile(_ kind: DictionaryAsset, archive: URL, revision: URL, receipt: DictionaryReceipt, bundled: URL) throws {
        let fm = FileManager.default
        let work = revision.appendingPathComponent("work"), output = revision.appendingPathComponent("build")
        let src = work.appendingPathComponent("src"), user = work.appendingPathComponent("user")
        defer { try? fm.removeItem(at: work) }
        for dir in [src, user, output] { try fm.createDirectory(at: dir, withIntermediateDirectories: true) }
        for f in ["default.yaml", "key_bindings.yaml", "punctuation.yaml", "symbols.yaml"] {
            try fm.copyItem(at: bundled.appendingPathComponent(f), to: src.appendingPathComponent(f))
        }
        let wan = kind == .wanxiang
        let dict = "orangecell_\(kind.rawValue)_d_" + receipt.sha256.prefix(12)
        let names = wan ? ["zi", "jichu", "cuoyin", "duoyin", "diming", "mingren", "yiren"] : ["8105", "base", "ext", "tencent", "others"]
        let paths = names.map { (wan ? "dicts/" : "cn_dicts/") + $0 }
        let expected = Set(paths.map { $0 + ".dict.yaml" } + (wan ? ["wanxiang_algebra.yaml"] : []))
        let zip = try Archive(url: archive, accessMode: .read)
        var seen = Set<String>(), total = 0
        for entry in zip where expected.contains(entry.path) {
            try Task.checkCancellation()
            guard entry.type == .file, seen.insert(entry.path).inserted, entry.uncompressedSize > 0,
                  entry.uncompressedSize <= UInt64(200_000_000 - total) else { throw AiStoreError("词库条目无效。") }
            let destination = entry.path == "wanxiang_algebra.yaml" ? src.appendingPathComponent(dict + "_algebra.yaml") :
                src.appendingPathComponent(dict + "_data/" + entry.path)
            try fm.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
            guard fm.createFile(atPath: destination.path, contents: nil) else { throw AiStoreError("无法写入词表。") }
            let handle = try FileHandle(forWritingTo: destination)
            defer { try? handle.close() }
            var written = 0
            let crc = try zip.extract(entry) { chunk in
                try Task.checkCancellation()
                guard chunk.count <= 200_000_000 - total else { throw AiStoreError("词库展开后过大。") }
                try handle.write(contentsOf: chunk)
                total += chunk.count; written += chunk.count
            }
            guard crc == entry.checksum, UInt64(written) == entry.uncompressedSize else { throw AiStoreError("词表 CRC 或大小不匹配。") }
        }
        guard seen == expected else { throw AiStoreError("上游压缩包缺少必需的词表。") }
        let templates = bundled.appendingPathComponent("templates")
        func template(_ name: String) throws -> String { try String(contentsOf: templates.appendingPathComponent(name), encoding: .utf8) }
        func save(_ text: String, _ dir: URL, _ name: String) throws {
            try text.write(to: dir.appendingPathComponent(name), atomically: true, encoding: .utf8)
        }
        let imports = paths.map { "  - \(dict)_data/\($0)" }.joined(separator: "\n")
        let extra = wan ? "" : try template("ice-extra-entries.txt")
        try save("---\nname: \(dict)\nversion: '1'\nsort: by_weight\nuse_preset_vocabulary: false\nimport_tables:\n\(imports)\n...\n" + extra, src, dict + ".dict.yaml")
        let schema = try template("orangecell_\(kind.rawValue).schema.yaml")
            .replacingOccurrences(of: "@@DICT@@", with: dict).replacingOccurrences(of: "@@VERSION@@", with: "1000.0")
        try save(schema, src, kind.schema + ".schema.yaml")
        var schemas = [kind.schema]
        if wan {
            let lts = "orangecell_wanxiang_lts"
            let alternate = schema.replacingOccurrences(of: "schema_id: \(kind.schema)\n", with: "schema_id: \(lts)\n")
            try save(alternate + "\n" + (try template("grammar.yaml")), src, lts + ".schema.yaml")
            schemas.append(lts)
        }
        // 「邻键纠错」 off selects these: the same schemas with librime's corrector disabled.
        for base in Array(schemas) {
            let text = try String(contentsOf: src.appendingPathComponent(base + ".schema.yaml"), encoding: .utf8)
            let exact = text.replacingOccurrences(of: "schema_id: \(base)\n", with: "schema_id: \(base)_exact\n")
                .replacingOccurrences(of: "enable_correction: true", with: "enable_correction: false")
            try save(exact, src, base + "_exact.schema.yaml")
            schemas.append(base + "_exact")
        }
        try save("patch:\n  schema_list:\n" + schemas.map { "    - schema: \($0)\n" }.joined(), user, "default.custom.yaml")
        try Task.checkCancellation()
        guard RimeDeployer.compileVocabulary(sources: src, scratch: user, output: output) else { throw AiStoreError("librime 编译词表失败。") }
    }
}
