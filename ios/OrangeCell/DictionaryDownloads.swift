// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation
import OCCore
import OCRime
import SwiftUI

private final class DictionaryTransfer: NSObject, URLSessionDownloadDelegate, @unchecked Sendable {
    let size: Int64
    let report: @Sendable (Double) -> Void
    let created: @Sendable (URLSessionTask) -> Void
    private var lastPercent = -1
    init(size: Int64, report: @escaping @Sendable (Double) -> Void, created: @escaping @Sendable (URLSessionTask) -> Void) {
        self.size = size; self.report = report; self.created = created
    }
    func urlSession(_ session: URLSession, didCreateTask task: URLSessionTask) { created(task) }
    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {}
    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData bytesWritten: Int64,
                    totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
        if totalBytesWritten > size { downloadTask.cancel(); return }
        let percent = Int(100 * totalBytesWritten / size)
        guard percent != lastPercent else { return }
        lastPercent = percent
        report(Double(percent) / 100)
    }
}

@MainActor
final class DictionaryDownloads: ObservableObject {
    @Published var active: DictionaryAsset?
    @Published var message = ""
    @Published var versions: [DictionaryAsset: String] = [:]
    @Published var progress: Double?
    @Published var paused = false
    @Published private(set) var transfer: URLSessionTask?
    private var worker: Task<Void, Never>?
    private var downloadID: UUID?
    private let root = AppGroupContext.detect().sharedDirectory("dictionary-assets")
    private let bundle = RimeDataLocator.sharedDataDirectory()
    private var compiler: String { RimeEngine.version() ?? "unknown" }

    private struct BundledManifest: Decodable {
        struct Entry: Decodable {
            struct Asset: Decodable { let sha256: String }
            let version: String
            let asset: Asset
        }
        let dictionary: Entry
        let iceDictionary: Entry
    }
    private let bundled: [DictionaryAsset: BundledManifest.Entry]
    init() {
        if let url = RimeDataLocator.sharedDataDirectory()?.appendingPathComponent("templates/orangecell-dictionaries.json"),
           let data = try? Data(contentsOf: url), let list = try? JSONDecoder().decode(BundledManifest.self, from: data) {
            bundled = [.wanxiang: list.dictionary, .ice: list.iceDictionary]
        } else { bundled = [:] }
        reload()
    }

    func reload() {
        for kind in DictionaryAsset.allCases {
            if let root, let r = DictionaryReceipt.read(kind, in: root), r.installed(kind, in: root, compiler: compiler) != nil {
                versions[kind] = "\(r.version) · \(r.sha256.prefix(8))"
            } else if let info = bundled[kind] {
                versions[kind] = info.version + " · 内置"
            } else { versions[kind] = "未下载" }
        }
    }

    func pauseOrResume() {
        guard let transfer else { return }
        if paused { transfer.resume() } else { transfer.suspend() }
        paused.toggle()
    }
    func cancel() {
        transfer?.cancel()
        clearTransfer()
        worker?.cancel()
    }

    private func clearTransfer() {
        downloadID = nil
        transfer = nil
        progress = nil
        paused = false
    }

    func start(_ kind: DictionaryAsset, redeploy: Bool = false) {
        guard worker == nil else { return }
        guard let root, let bundle else { message = "无法访问共享目录或内置词库。"; return }
        let compiler = self.compiler
        active = kind; message = redeploy ? "准备重新部署…" : "正在检查 GitHub…"
        worker = Task {
            defer { clearTransfer(); active = nil; worker = nil; reload() }
            do {
                try Task.checkCancellation()
                let old = DictionaryReceipt.read(kind, in: root)
                let file: URL, receipt: DictionaryReceipt
                if redeploy {
                    guard let old else {
                        let deployment = Task.detached(priority: .utility) {
                            DeployAction.run(isCancelled: { Task.isCancelled })
                        }
                        let outcome = await withTaskCancellationHandler(
                            operation: { await deployment.value }, onCancel: { deployment.cancel() })
                        message = outcome.message
                        return
                    }
                    receipt = .init(version: old.version, sha256: old.sha256, size: old.size, compiler: compiler)
                    file = old.directory(in: root, kind: kind).appendingPathComponent(kind.filename)
                } else {
                    let download = try await DictionaryInstaller.discover(kind, compiler: compiler)
                    try Task.checkCancellation()
                    receipt = download.receipt
                    let installed = old?.installed(kind, in: root, compiler: compiler)
                    let currentDigest = installed == nil ? bundled[kind]?.asset.sha256 : old?.sha256
                    if currentDigest == receipt.sha256 {
                        message = "\(kind.title)已是最新版。"; return
                    }
                    let id = UUID()
                    downloadID = id
                    progress = 0
                    message = "正在下载 \(kind.title)（\(ByteCountFormatter.string(fromByteCount: receipt.size, countStyle: .file))）"
                    let delegate = DictionaryTransfer(size: receipt.size, report: { value in
                        Task { @MainActor [weak self] in if self?.downloadID == id { self?.progress = value } }
                    }, created: { task in
                        Task { @MainActor [weak self] in if self?.downloadID == id { self?.transfer = task } }
                    })
                    let options = URLSessionConfiguration.ephemeral
                    options.timeoutIntervalForResource = 3600
                    let session = URLSession(configuration: options, delegate: delegate, delegateQueue: nil)
                    defer { session.finishTasksAndInvalidate() }
                    let response: URLResponse
                    (file, response) = try await session.download(from: download.url, delegate: delegate)
                    clearTransfer()
                    guard (response as? HTTPURLResponse)?.statusCode == 200 else {
                        try? FileManager.default.removeItem(at: file); throw AiStoreError("GitHub 文件下载失败。")
                    }
                }
                defer { if !redeploy { try? FileManager.default.removeItem(at: file) } }
                try Task.checkCancellation()
                message = kind == .grammar ? "正在校验语法模型…" : "正在校验并编译词表，请保持应用打开…"
                let installer = Task.detached(priority: .utility) {
                    try DictionaryInstaller.install(kind, file: file, receipt: receipt, root: root, bundled: bundle)
                }
                try await withTaskCancellationHandler(operation: { try await installer.value }, onCancel: { installer.cancel() })
                message = "\(kind.title)部署完成，重新打开键盘生效。"
            } catch { message = Task.isCancelled ? "已取消。" : error.localizedDescription }
        }
    }
}
