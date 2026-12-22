// SPDX-License-Identifier: GPL-3.0-or-later
#if canImport(CryptoKit) && canImport(CommonCrypto)
import CommonCrypto
import CryptoKit
import Foundation

/// The `.ocbackup` file, the same on Android, Windows and iOS (docs/ai/personal-model-design.md, section 4):
/// "OCBK1\n", mode (0 plain, 1 password), PBKDF2 rounds (4 bytes, big-endian), salt (16), nonce (12), then the
/// JSON payload, encrypted with AES-256-GCM when there is a password. The header is authenticated too.
public struct BackupFile: Equatable, Sendable {
    public struct Unreadable: LocalizedError, Equatable {
        public let message: String
        public var errorDescription: String? { message }
        static let damaged = Unreadable(message: "备份文件已损坏")
        static let newer = Unreadable(message: "这份备份来自更新的版本，请先更新应用")
    }

    public static let fileExtension = "ocbackup"
    public static let personal = "personal.tsv"
    public static let sizeLimit = 64 * 1024 * 1024
    private static let magic = Array("OCBK1\n".utf8)
    private static let headerSize = 39
    private static let tagSize = 16

    public var platform: String
    public var version: String
    /// Seconds since 1970.
    public var created: Int64
    public var files: [String: String]

    public init(platform: String, version: String, created: Int64, files: [String: String]) {
        self.platform = platform
        self.version = version
        self.created = created
        self.files = files
    }

    private struct Payload: Codable {
        var format: Int?
        var app: String?
        var platform: String?
        var version: String?
        var created: Int64?
        var files: [String: String]?
    }

    /// The personal file and Rime's snapshots; nothing else is ever written to disk from a backup.
    public static func allowed(_ name: String) -> Bool {
        let suffix = ".userdb.txt"
        if name == personal { return true }
        guard name.hasSuffix(suffix) else { return false }
        let stem = name.utf8.dropLast(suffix.utf8.count)
        guard let first = stem.first, first != UInt8(ascii: "."), stem.count <= 81 else { return false }
        return stem.allSatisfy { byte in
            switch byte {
            case UInt8(ascii: "a")...UInt8(ascii: "z"), UInt8(ascii: "A")...UInt8(ascii: "Z"), UInt8(ascii: "0")...UInt8(ascii: "9"),
                 UInt8(ascii: "_"), UInt8(ascii: "-"), UInt8(ascii: "."): return true
            default: return false
            }
        }
    }

    public static func isEncrypted(_ data: Data) throws -> Bool {
        let header = [UInt8](data.prefix(headerSize))
        guard data.count > headerSize, data.count <= sizeLimit, header.starts(with: magic) else {
            throw Unreadable(message: "这不是橘脑一颗的备份文件")
        }
        switch header[magic.count] {
        case 0: return false
        case 1: return true
        default: throw Unreadable.newer
        }
    }

    public func write(password: String?, rounds: UInt32 = 600_000) throws -> Data {
        let payload = try JSONEncoder().encode(Payload(format: 1, app: "OrangeCell", platform: platform, version: version,
                                                       created: created, files: files))
        var header = Data(Self.magic)
        guard let password, !password.isEmpty else {
            header.append(Data(count: Self.headerSize - header.count))
            return header + payload
        }
        var generator = SystemRandomNumberGenerator()
        let salt = Data((0..<16).map { _ in UInt8.random(in: .min ... .max, using: &generator) })
        let nonce = Data((0..<12).map { _ in UInt8.random(in: .min ... .max, using: &generator) })
        header.append(1)
        withUnsafeBytes(of: rounds.bigEndian) { header.append(contentsOf: $0) }
        header.append(salt)
        header.append(nonce)
        let box = try AES.GCM.seal(payload, using: Self.key(password, salt: salt, rounds: rounds),
                                   nonce: AES.GCM.Nonce(data: nonce), authenticating: header)
        return header + box.ciphertext + box.tag
    }

    public static func read(_ data: Data, password: String?) throws -> BackupFile {
        let encrypted = try isEncrypted(data)
        let header = Data(data.prefix(headerSize))
        var body = Data(data.dropFirst(headerSize))
        if encrypted {
            guard let password, !password.isEmpty else { throw Unreadable(message: "这份备份有密码") }
            let fields = [UInt8](header.dropFirst(magic.count + 1))
            let rounds = fields[0..<4].reduce(UInt32(0)) { $0 << 8 | UInt32($1) }
            guard (1_000...10_000_000).contains(rounds), body.count >= tagSize else { throw Unreadable.damaged }
            let key = try Self.key(password, salt: Data(fields[4..<20]), rounds: rounds)
            do {
                let box = try AES.GCM.SealedBox(nonce: AES.GCM.Nonce(data: Data(fields[20..<32])),
                                                ciphertext: Data(body.dropLast(tagSize)), tag: Data(body.suffix(tagSize)))
                body = try AES.GCM.open(box, using: key, authenticating: header)
            } catch {
                throw Unreadable(message: "密码不对，或者文件已损坏")
            }
        }
        guard let payload = try? JSONDecoder().decode(Payload.self, from: body), payload.app == "OrangeCell",
              let files = payload.files else { throw Unreadable.damaged }
        guard payload.format == 1 else { throw Unreadable.newer }
        return BackupFile(platform: payload.platform ?? "", version: payload.version ?? "", created: payload.created ?? 0,
                          files: files.filter { allowed($0.key) })
    }

    /// PBKDF2-HMAC-SHA256 over the password's NFC form in UTF-8: the same accents and characters on every system.
    static func key(_ password: String, salt: Data, rounds: UInt32) throws -> SymmetricKey {
        let secret = Array(password.precomposedStringWithCanonicalMapping.utf8).map { CChar(bitPattern: $0) }
        var result = [UInt8](repeating: 0, count: 32)
        let status = CCKeyDerivationPBKDF(CCPBKDFAlgorithm(kCCPBKDF2), secret, secret.count, [UInt8](salt), salt.count,
                                          CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256), rounds, &result, result.count)
        guard status == kCCSuccess else { throw Unreadable.damaged }
        return SymmetricKey(data: result)
    }

    /// How many words and remembered inputs are in it (for a sentence on screen).
    public var counts: (words: Int, memories: Int) {
        var words = 0, memories = 0
        for (name, text) in files {
            for line in text.split(separator: "\n") {
                if name == Self.personal { memories += line.hasPrefix("text\t") ? 1 : 0 } else if !line.hasPrefix("#") { words += 1 }
            }
        }
        return (words, memories)
    }
}

/// The backups in the person's own folder (the app's documents, which the Files app shows).
public struct BackupLibrary: Sendable {
    static let kept = 5
    private static let prefix = "OrangeCell-ios-"
    private let folder: URL

    public init(folder: URL) { self.folder = folder }

    /// Newest first.
    public func list() -> [URL] {
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
        func date(_ url: URL) -> Date { (try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast }
        return files.filter { $0.pathExtension == BackupFile.fileExtension }.sorted { date($0) > date($1) }
    }

    @discardableResult
    public func save(_ data: Data, now: Date = Date()) throws -> URL {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let format = DateFormatter()
        format.locale = Locale(identifier: "en_US_POSIX")
        format.dateFormat = "yyyyMMdd-HHmmss"
        let file = folder.appendingPathComponent(Self.prefix + format.string(from: now) + "." + BackupFile.fileExtension)
        try data.write(to: file, options: [.atomic])
        // Only the files made here are thinned out; a backup copied here from elsewhere stays.
        for old in list().filter({ $0.lastPathComponent.hasPrefix(Self.prefix) }).dropFirst(Self.kept) {
            try? FileManager.default.removeItem(at: old)
        }
        return file
    }
}
#endif
