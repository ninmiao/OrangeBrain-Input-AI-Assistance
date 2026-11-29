// SPDX-License-Identifier: GPL-3.0-or-later
import OCCore
import XCTest

final class PolicyDiscoveryTests: XCTestCase {
    func testRouterRefreshRespectsMandatoryAndPerModelEfforts() throws {
        let rows: [[String: Any]] = [
            ["id": "test/thinking", "reasoning": ["supported_efforts": ["none", "low", "high"], "mandatory": true]],
            ["id": "test/plain"]
        ]
        let (ids, definitions) = try PolicyDiscovery.decode(rows: rows, endpoint: "https://openrouter.ai/api/v1/chat/completions")
        XCTAssertEqual(Set(ids), ["test/thinking", "test/plain"])
        let model = try XCTUnwrap(definitions.first { $0.id == "test/thinking" })
        XCTAssertEqual(model.parameters.first { $0.key == "reasoning_effort" }?.choices.map(\.value), ["low", "high"])
        XCTAssertEqual(definitions.first { $0.id == "test/plain" }?.parameters.count, 0)
    }

    func testGeminiDropsEmbeddingModelsAndOpenAIUsesLocalCapabilities() throws {
        let (ids, _) = try PolicyDiscovery.decode(rows: [
            ["name": "models/example", "supportedGenerationMethods": ["generateContent"], "thinking": false],
            ["name": "models/embed", "supportedGenerationMethods": ["embedContent"]]
        ], endpoint: "https://generativelanguage.googleapis.com/v1beta/interactions")
        XCTAssertEqual(ids, ["example"])
        let (openAI, definitions) = try PolicyDiscovery.decode(rows: [["id": "gpt-example"]], endpoint: "https://api.openai.com/v1/responses")
        XCTAssertEqual(openAI, ["gpt-example"])
        XCTAssertTrue(definitions.isEmpty)
    }
}
