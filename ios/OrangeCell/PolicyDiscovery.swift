// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation
import OCCore

/// Uses the same model, reasoning and provider decoders as Android.
enum PolicyDiscovery {
    private final class NoRedirect: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
        func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                        newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) { completionHandler(nil) }
    }

    private static func fetch(_ request: URLRequest, limit: Int) async throws -> Data {
        let session = URLSession(configuration: .ephemeral, delegate: NoRedirect(), delegateQueue: nil)
        defer { session.invalidateAndCancel() }
        let (stream, response) = try await session.bytes(for: request)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
            throw AiStoreError("HTTP \((response as? HTTPURLResponse)?.statusCode ?? 0)")
        }
        guard response.expectedContentLength <= Int64(limit) else { throw AiStoreError("模型列表过大") }
        var data = Data()
        for try await byte in stream {
            guard data.count < limit else { throw AiStoreError("列表过大") }
            data.append(byte)
        }
        return data
    }

    static func models(endpoint: String, key: String?) async throws -> ([String], [ModelDefinition]) {
        let gemini = ApiRouting.isGemini(endpoint)
        guard var url = URLComponents(string: endpoint), url.scheme == "https", url.host != nil,
              url.user == nil, url.password == nil, url.query == nil, url.fragment == nil,
              let suffix = ["/chat/completions", "/responses", "/interactions"].first(where: { url.path.hasSuffix($0) })
        else { throw AiStoreError("接口地址无法用于获取模型列表") }
        url.path = String(url.path.dropLast(suffix.count)) + "/models"
        var rows: [[String: Any]] = []
        var remaining = 8 * 1024 * 1024
        var seen = Set<String>()
        repeat {
            guard let address = url.url else { throw AiStoreError("接口地址无效") }
            var request = URLRequest(url: address, timeoutInterval: 15)
            if let key, !key.isEmpty {
                request.setValue(gemini ? key : "Bearer " + key, forHTTPHeaderField: gemini ? "x-goog-api-key" : "Authorization")
            } else if address.host?.lowercased() != "openrouter.ai" {
                throw AiStoreError("请先为此 Policy 配置 Key")
            }
            let data = try await fetch(request, limit: remaining)
            remaining -= data.count
            guard let page = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let items = page[gemini ? "models" : "data"] as? [[String: Any]],
                  rows.count + items.count <= 2000 else { throw AiStoreError("模型列表格式无效") }
            rows.append(contentsOf: items)
            guard gemini, let token = page["nextPageToken"] as? String, !token.isEmpty else { break }
            guard token.count <= 4096, seen.count < 20, seen.insert(token).inserted else { throw AiStoreError("模型列表分页无效") }
            url.queryItems = [URLQueryItem(name: "pageToken", value: token)]
        } while true
        return try decode(rows: rows, endpoint: endpoint)
    }

    static func decode(rows: [[String: Any]], endpoint: String) throws -> ([String], [ModelDefinition]) {
        let gemini = ApiRouting.isGemini(endpoint)
        let field = gemini ? "models" : "data"
        let data = try JSONSerialization.data(withJSONObject: [field: rows])
        let args: [String: Any] = ["body": String(decoding: data, as: UTF8.self), "gemini": gemini]
        guard let ids = try NativeCore.call(op: "modelsDecode", args: args) as? [String], !ids.isEmpty else {
            throw AiStoreError("服务未返回可用模型")
        }
        guard gemini || ApiRouting.isOpenRouter(endpoint) else { return (ids, []) }
        let raw = try NativeCore.call(op: "modelsReasoning", args: args)
        return (ids, try JSONDecoder().decode([ModelDefinition].self, from: JSONSerialization.data(withJSONObject: raw)))
    }

    struct Provider: Decodable, Identifiable { let id: String; let name: String }

    static func providers(model: String) async throws -> [Provider] {
        let parts = model.components(separatedBy: "/")
        guard model.count <= 256, parts.count >= 2, parts.allSatisfy({ !$0.isEmpty && $0 != "." && $0 != ".." &&
            $0.rangeOfCharacter(from: .whitespacesAndNewlines) == nil }) else { throw AiStoreError("请先选择有效的 OpenRouter 模型") }
        let base = URL(string: "https://openrouter.ai/api/v1/models")!
        let url = parts.reduce(base) { $0.appendingPathComponent($1) }.appendingPathComponent("endpoints")
        let data = try await fetch(URLRequest(url: url, timeoutInterval: 15), limit: 2 * 1024 * 1024)
        let raw = try NativeCore.call(op: "providersDecode", args: ["body": String(decoding: data, as: UTF8.self)])
        return try JSONDecoder().decode([Provider].self, from: JSONSerialization.data(withJSONObject: raw))
    }
}
