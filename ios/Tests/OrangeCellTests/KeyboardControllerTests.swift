// SPDX-License-Identifier: GPL-3.0-or-later
import OCCore
import OCRime
import UIKit
import XCTest
@testable import OCKeyboardUI

/// The keyboard logic against the real engine and the data CI compiles.
final class KeyboardControllerTests: XCTestCase {
    @MainActor
    private final class ChatEditor: AiEditor {
        var isChinese = true
        var hasFullAccess = true
        var composition: AiComposition?
        var contextBefore = "明天看第42场演出"
        var contextAfter = ""
        var selectedText: String?
        var onInsert: (String) -> Void = { _ in XCTFail("Unexpected insertion") }
        func clearComposition() { composition = nil }
        func insert(_ text: String) { onInsert(text) }
        func deleteBackward(_ count: Int) { XCTFail("Unexpected deletion") }
    }

    @MainActor
    func testUIKitChatComposerDoesNotInheritPrivateTraits() throws {
        let codeField = UITextField()
        codeField.textContentType = .oneTimeCode
        XCTAssertTrue(TextTraits(codeField, hasText: false).isPrivate)

        let composer = UITextView()
        composer.keyboardType = .default
        composer.autocorrectionType = .no
        let initial = TextTraits(composer, hasText: false)
        XCTAssertFalse(initial.isPrivate)
        XCTAssertFalse(initial.showsPrivacyKeyboard(forceDisabled: false))

        composer.textContentType = UITextContentType(rawValue: "synthetic.unrecognized.content")
        XCTAssertFalse(TextTraits(composer, hasText: false).isPrivate)

        codeField.isSecureTextEntry = true
        codeField.textContentType = nil
        let secure = TextTraits(codeField, hasText: false)
        XCTAssertTrue(secure.isPrivate)
        XCTAssertTrue(secure.showsPrivacyKeyboard(forceDisabled: true))

        let document = UUID()
        func binding(_ traits: TextTraits, force: Bool = false) throws -> AiFieldBinding {
            try XCTUnwrap(AiFieldBinding(document: document, traits: traits, forceDisablePrivacyDetection: force))
        }
        let chat = try binding(initial)
        XCTAssertEqual(chat.access, .normal)
        XCTAssertNil(AiFieldBinding(document: nil, traits: initial, forceDisablePrivacyDetection: true))
        XCTAssertFalse(chat.permitsAi(in: nil))
        XCTAssertFalse(chat.permitsAi(in: AiFieldBinding(document: UUID(), traits: initial, forceDisablePrivacyDetection: true)))
        XCTAssertFalse(chat.permitsAi(in: try binding(secure, force: true)))
        composer.text = "请把第42章发给我"
        composer.returnKeyType = .send
        composer.keyboardType = .namePhonePad
        composer.textContentType = nil
        let mixed = TextTraits(composer)
        XCTAssertEqual(mixed.layout, .text)
        XCTAssertEqual(try binding(mixed).access, .manualOnly)
        XCTAssertTrue(chat.permitsAi(in: try binding(mixed, force: true)))
        composer.textContentType = .telephoneNumber
        XCTAssertEqual(try binding(TextTraits(composer)).access, .blocked)
        composer.textContentType = nil
        composer.returnKeyType = .default
        XCTAssertEqual(try binding(TextTraits(composer)).access, .blocked)
        composer.returnKeyType = .send
        for secret in [UITextContentType.password, .newPassword, .oneTimeCode, .creditCardNumber, .creditCardSecurityCode] {
            composer.textContentType = secret
            let protected = try binding(TextTraits(composer), force: true)
            XCTAssertEqual(protected.access, .blocked)
            XCTAssertEqual(protected.blockedFieldReason, .protectedInput)
            XCTAssertFalse(protected.showPrivacyHint)
            XCTAssertFalse(chat.permitsAi(in: protected))
        }
        composer.textContentType = nil
        composer.keyboardType = .default
        XCTAssertTrue(chat.permitsAi(in: try binding(TextTraits(composer))))
        for kind in [UIKeyboardType.numberPad, .phonePad, .decimalPad, .asciiCapableNumberPad] {
            composer.keyboardType = kind
            let traits = TextTraits(composer)
            XCTAssertEqual(try binding(traits).access, .blocked)
            XCTAssertEqual(try binding(traits).blockedFieldReason, .numericInput)
            XCTAssertEqual(try binding(traits, force: true).access, .manualOnly)
            XCTAssertNil(try binding(traits, force: true).blockedFieldReason)
            XCTAssertFalse(chat.permitsAi(in: try binding(traits, force: true)))
            XCTAssertTrue(traits.isPrivate)
        }
        let group = AppGroupContext(profile: nil, resolution: .init(identifier: nil, source: .missing),
                                    containerURL: temporaryUserDirectory())
        var settings = try JSONDecoder().decode(KeyboardSettings.self, from: Data(#"{"forceDisablePrivacyKeyboard":true}"#.utf8))
        XCTAssertTrue(settings.save(in: group))
        let legacy = KeyboardSettings.load(in: group)
        XCTAssertTrue(legacy.forceDisablePrivacyKeyboard)
        XCTAssertFalse(legacy.forceDisablePrivacyDetection)
        XCTAssertEqual(try binding(mixed, force: legacy.forceDisablePrivacyDetection).access, .manualOnly)
        settings.forceDisablePrivacyDetection = true
        XCTAssertTrue(settings.save(in: group))
        let updated = KeyboardSettings.load(in: group)
        XCTAssertEqual(updated, settings)
        XCTAssertEqual(try binding(mixed, force: updated.forceDisablePrivacyDetection).access, .normal)
        XCTAssertEqual(try binding(secure, force: updated.forceDisablePrivacyDetection).access, .blocked)
        XCTAssertFalse(try binding(mixed).permitsAi(in: try binding(mixed, force: updated.forceDisablePrivacyDetection)))
        XCTAssertTrue(try binding(initial, force: updated.forceDisablePrivacyDetection).permitsAi(in: chat))
        try checkChineseDecimalPoint()
    }

    @MainActor
    private func checkChineseDecimalPoint() throws {
        // A nil service forces English mode. Literal digits and the point need no running Rime session.
        let directory = temporaryUserDirectory().path
        let service = RimeService(configuration: RimeServiceConfiguration(sharedDataDirectory: directory, userDataDirectory: directory))
        for numberRow in [true, false] {
            for panel in [Panel.numbers, .symbols, .asciiSymbols] {
                let layout = KeyboardLayout(panel: panel, mode: .chinese, shift: .off, returnKind: .standard,
                                            showGlobe: true, numberRow: numberRow)
                let keys = layout.rows.joined().compactMap { item -> KeySpec? in
                    guard case .key(let spec) = item else { return nil }
                    return spec
                }
                let dot = try XCTUnwrap(keys.first { $0.title == "." })
                XCTAssertEqual(dot.action, .literal("."))
                if panel != .asciiSymbols {
                    XCTAssertEqual(keys.first { $0.title == "。" }?.action, .character("."))
                }
                let output = ProxyFake()
                let controller = KeyboardController(service: service, output: output)
                controller.handle(.panel(panel))
                XCTAssertEqual(controller.state.mode, .chinese)
                controller.handle(.character("3"))
                controller.handle(dot.action)
                controller.handle(.character("1"))
                controller.handle(.character("4"))
                XCTAssertEqual(output.before, "3.14")
                XCTAssertEqual(controller.state.panel, panel)
            }
        }
    }

    @MainActor
    func testRejectedEditorRequestReturnsToIdle() async throws {
        let idle = expectation(description: "A rejected editor request clears loading")
        var wasLoading = false
        let coordinator = AiRequestCoordinator(transport: { _, _ in throw CancellationError() }) { state in
            if state == .loading { wasLoading = true }
            if state == .idle && wasLoading { idle.fulfill() }
        }
        let stamp = RequestStamp(editorSession: 1, inputRevision: 1, promptGeneration: 1,
                                 keyboardGeneration: 1, apiGeneration: 1)
        coordinator.submit(AiRequest(stamp: stamp, input: AiInput(input: "nihao"), systemPrompt: "p"),
                           enabled: true, sensitive: false, debounceMs: 0)
        await fulfillment(of: [idle], timeout: 2)
        XCTAssertFalse(coordinator.isBusy)

        var config = AiConfig()
        config.enabled = true
        config.consent = true
        config.debounceMs = 50
        let editor = ChatEditor()
        var bar = AiBarState.disabled
        let automatic = expectation(description: "Chat accepts an automatic request after reactivation")
        let manual = expectation(description: "Explicit manual request allowed in inferred fields")
        var captures = 0
        let ai = AiController(editor: editor, config: { config }, credential: { _ in
            captures += 1
            return "offline-test"
        }, parameters: { _ in [:] }, send: { call, _ in
            if call.request.assistantEnabled { manual.fulfill() } else { automatic.fulfill() }
            throw CancellationError()
        }, notice: { _ in }, render: { bar = $0 })
        ai.start(access: .blocked)
        ai.requestAssistant()
        XCTAssertFalse(bar.enabled)
        ai.finish()
        XCTAssertEqual(bar, .disabled)

        // The real keyboard action must re-read a just-revoked consent even inside the reload throttle.
        let group = AppGroupContext(profile: nil, resolution: .init(identifier: nil, source: .missing),
                                    containerURL: temporaryUserDirectory())
        let store = try XCTUnwrap(AiStore(context: group))
        try store.update { $0.consent = true }
        let keyboard = KeyboardController(service: nil, output: nil)
        let adapter = AiKeyboardController(keyboard: keyboard, output: { nil }, hasFullAccess: { true },
                                           groupContext: { group })
        keyboard.aiHandler = adapter.handler
        let field = try XCTUnwrap(AiFieldBinding(document: UUID(), traits: TextTraits(),
                                                 forceDisablePrivacyDetection: false))
        adapter.start(field: nil)
        keyboard.aiAssistantTapped()
        XCTAssertEqual(keyboard.state.ai.indicator, "输入框未就绪")
        XCTAssertTrue(keyboard.state.ai.hasTransientNotice)
        let protected = try XCTUnwrap(AiFieldBinding(document: UUID(), traits: TextTraits(isSecure: true),
                                                     forceDisablePrivacyDetection: true))
        adapter.start(field: protected)
        keyboard.aiAssistantTapped()
        XCTAssertEqual(keyboard.state.ai.hint, "系统标记为敏感字段，AI 已停用")
        let numeric = try XCTUnwrap(AiFieldBinding(document: UUID(), traits: TextTraits(layout: .numberPad),
                                                   forceDisablePrivacyDetection: false))
        adapter.start(field: numeric)
        keyboard.aiEmojiTapped()
        XCTAssertEqual(keyboard.state.ai.hint, "数字或电话字段，AI 已停用")
        adapter.start(field: field)
        // The adapter's nil output models a proxy that no longer matches the previously bound field.
        XCTAssertFalse(keyboard.state.ai.enabled)
        XCTAssertEqual(keyboard.state.ai.indicator, "输入框未就绪")
        XCTAssertFalse(keyboard.state.ai.hasTransientNotice)
        try store.update { $0.consent = false }
        keyboard.aiAssistantTapped()
        XCTAssertFalse(keyboard.state.ai.enabled)
        XCTAssertEqual(keyboard.state.ai.hint, "请先在橘脑一颗里允许使用云端 AI")
        adapter.finish()
        keyboard.aiAssistantTapped()
        XCTAssertEqual(keyboard.state.ai, .disabled)
        ai.start(access: .normal)
        XCTAssertTrue(bar.enabled)
        XCTAssertNil(bar.hint)
        ai.textCommitted("演出")
        await fulfillment(of: [automatic], timeout: 2)
        ai.start(access: .blocked, showPrivacyHint: false)
        XCTAssertNil(bar.hint)
        XCTAssertFalse(bar.enabled)
        ai.requestAssistant()
        ai.start(access: .manualOnly)
        XCTAssertTrue(bar.enabled)
        XCTAssertNil(bar.hint)
        ai.textCommitted("演出")
        try? await Task.sleep(nanoseconds: 100_000_000)
        XCTAssertEqual(captures, 1)
        ai.requestAssistant()
        await fulfillment(of: [manual], timeout: 2)
        XCTAssertEqual(captures, 2)
        // Same synthetic composer, with permission switched off while the keyboard stays open.
        config.consent = false
        ai.start(access: .normal)
        ai.requestAssistant()
        ai.textCommitted("演出")
        XCTAssertFalse(bar.enabled)
        XCTAssertEqual(bar.hint, "请先在橘脑一颗里允许使用云端 AI")
        config.consent = true
        editor.hasFullAccess = false
        ai.start(access: .normal)
        ai.requestAssistant()
        ai.textCommitted("演出")
        XCTAssertFalse(bar.enabled)
        XCTAssertEqual(bar.hint, "AI 需要在系统设置里开启「允许完全访问」")
        try? await Task.sleep(nanoseconds: 100_000_000)
        XCTAssertEqual(captures, 2)
        ai.finish()
        XCTAssertEqual(bar, .disabled)
    }

    @MainActor
    func testForcedModesRespectAiAccess() async throws {
        let legacy = Data(#"{"enabled":true,"assistantEnabled":true,"forceAi":true,"candidateCount":1,"consent":true}"#.utf8)
        var config = try JSONDecoder().decode(AiConfig.self, from: legacy)
        XCTAssertEqual(AiMode.of(config), .assistant)
        XCTAssertEqual(config.candidateCount, 3)
        XCTAssertEqual(AiMode.allCases, [.none, .correction, .assistant])
        for mode in AiMode.allCases {
            let data = try JSONEncoder().encode(mode.applying(to: config))
            let decoded = try JSONDecoder().decode(AiConfig.self, from: data)
            XCTAssertEqual(AiMode.of(decoded), mode)
            XCTAssertFalse(String(decoding: data, as: UTF8.self).contains("\"forceAi\""))
        }
        config = AiMode.correction.applying(to: config)
        config.debounceMs = 50
        let editor = ChatEditor()
        editor.contextBefore = ""
        editor.composition = AiComposition(raw: "xiangyu", preedit: "xiang yu")
        let correction = expectation(description: "Automatic corrections for ambiguous pinyin")
        let assistant = expectation(description: "Automatic corrections and one assistant reply")
        var bar = AiBarState.disabled
        var captures = 0
        let ai = AiController(editor: editor, config: { config }, credential: { _ in
            captures += 1
            return "offline-test"
        }, parameters: { _ in [:] }, send: { call, _ in
            XCTAssertEqual(call.request.input, AiInput(input: "xiangyu"))
            let withReply = call.request.assistantEnabled
            XCTAssertEqual(call.request.candidateCount, 3)
            XCTAssertEqual(call.request.maxCandidates, withReply ? 4 : 3)
            XCTAssertTrue(call.request.systemPrompt.contains(withReply ? "up to two" : "1至3"))
            // Run an oversized, synthetic Gemini response through the same stream parser as the keyboard.
            let text = withReply ? #"["相遇","也可能是项羽","项羽","镶玉","香芋"]"# : #"["相遇","项羽","镶玉","香芋"]"#
            let step: [String: Any] = ["type": "model_output", "content": [["type": "text", "text": text]]]
            let data = try JSONSerialization.data(withJSONObject: ["steps": [step]])
            let reply = try NativeCore.call(op: "stream", args: [
                "endpoint": ApiRouting.gemini, "assistantEnabled": withReply, "slots": call.request.maxCandidates,
                "state": [String: Any](), "chunkHex": data.map { String(format: "%02x", $0) }.joined(), "finish": true,
            ]) as? [String: Any]
            let result = try XCTUnwrap(reply?["result"])
            return try JSONDecoder().decode(AiResult.self, from: JSONSerialization.data(withJSONObject: result))
        }, notice: { _ in }, render: { state in
            bar = state
            if state.phase == .done {
                if state.assistantIndex != nil { assistant.fulfill() } else { correction.fulfill() }
            }
        })
        defer { ai.finish() }

        ai.start(access: .normal)
        ai.compositionChanged()
        await fulfillment(of: [correction], timeout: 2)
        XCTAssertEqual(bar.items.map(\.text), ["相遇", "项羽", "镶玉"])
        config = AiMode.assistant.applying(to: config)
        ai.configChanged()
        await fulfillment(of: [assistant], timeout: 2)
        XCTAssertEqual(captures, 2)
        XCTAssertEqual(bar.items.map(\.role), ["纠错", "助手", "纠错", "纠错"])
        XCTAssertEqual(bar.items.map(\.text), ["相遇", "也可能是项羽", "项羽", "镶玉"])
        try checkCandidateButtons(bar, ai: ai, editor: editor)
        editor.composition = AiComposition(raw: "xiangyu", preedit: "xiang yu")

        for access in [TextTraits.AiAccess.blocked, .manualOnly] {
            ai.start(access: access)
            ai.compositionChanged()
            try await Task.sleep(nanoseconds: 80_000_000)
        }
        ai.start(access: .normal)
        config.consent = false
        ai.configChanged()
        try await Task.sleep(nanoseconds: 80_000_000)
        config.consent = true
        editor.hasFullAccess = false
        ai.compositionChanged()
        try await Task.sleep(nanoseconds: 80_000_000)
        editor.hasFullAccess = true
        config = AiMode.none.applying(to: config)
        ai.configChanged()
        try await Task.sleep(nanoseconds: 80_000_000)
        XCTAssertEqual(captures, 2, "Field restrictions, consent, Full Access and automatic AI off still apply")
    }

    @MainActor
    private func checkCandidateButtons(_ bar: AiBarState, ai: AiController, editor: ChatEditor) throws {
        let view = AiBarView(frame: CGRect(x: 0, y: 0, width: 375, height: 30))
        var tapped: [Int] = []
        view.onItem = { index in
            tapped.append(index)
            ai.itemTapped(index)
        }
        // OrangeCellTests has no app host to dispatch UIControl events. Exercise the
        // actual selector registered for the button and keep its weak target alive.
        func tap(_ button: UIButton) throws {
            let actions = try XCTUnwrap(button.actions(forTarget: view, forControlEvent: .touchUpInside))
            XCTAssertEqual(actions.count, 1)
            let selector = NSSelectorFromString(try XCTUnwrap(actions.first))
            guard view.responds(to: selector) else { return XCTFail("Missing AI button target") }
            _ = view.perform(selector, with: button)
        }
        var inserted: [String] = []
        editor.onInsert = { inserted.append($0) }
        let scroll = try XCTUnwrap(view.subviews.compactMap { $0 as? UIScrollView }.first)
        func buttons() -> [UIButton] {
            view.layoutIfNeeded()
            return scroll.subviews.flatMap { $0.subviews }.compactMap { $0 as? UIButton }.sorted { $0.frame.minX < $1.frame.minX }
        }
        var partial = bar
        partial.items = Array(bar.items.prefix(2))
        partial.phase = .streaming
        view.apply(partial)
        let initial = buttons()
        XCTAssertEqual(initial.map(\.tag), [0, 1])
        view.apply(bar)
        let complete = buttons()
        XCTAssertEqual(complete.map(\.tag), [0, 2, 3, 1])
        XCTAssertTrue(initial.first === complete.first)
        try tap(XCTUnwrap(initial.last))
        XCTAssertTrue(tapped.isEmpty, "A detached reply must not handle a late release")
        XCTAssertTrue(inserted.isEmpty)
        let third = try XCTUnwrap(complete.first { $0.tag == 3 })
        try tap(third)
        XCTAssertEqual(tapped, [3])
        XCTAssertEqual(inserted, ["镶玉"])
        XCTAssertNil(editor.composition)
    }

    private func sharedDirectory() throws -> String {
        guard let path = ProcessInfo.processInfo.environment["OC_RIME_SHARED"], !path.isEmpty else {
            throw XCTSkip("OC_RIME_SHARED is not set")
        }
        return path
    }

    private func temporaryUserDirectory() -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("oc-kb-user-\(UUID().uuidString)", isDirectory: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: url) }
        return url
    }

    /// Runs the main run loop until the condition holds (engine start and replay complete on main).
    private func spin(timeout: TimeInterval = 30, until condition: () -> Bool) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if condition() { return true }
            RunLoop.main.run(until: Date().addingTimeInterval(0.05))
        }
        return condition()
    }

    private struct Outcome {
        var inserted: [String]
        var unhandled: Int
        var compositionWhileWaiting: String
        var candidatesAfter: [String]
    }

    /// Types nihao right after the keyboard asked for its engine, then accepts the first candidate.
    private func typeNihao(startDelay: TimeInterval, waitForEngineFirst: Bool) throws -> Outcome {
        let output = ProxyFake()
        let service = RimeService(configuration: RimeServiceConfiguration(
            sharedDataDirectory: try sharedDirectory(), userDataDirectory: temporaryUserDirectory().path, startDelay: startDelay))
        let controller = KeyboardController(service: service, output: output)
        controller.prepare()
        if waitForEngineFirst { XCTAssertTrue(spin { controller.engineReady }, "the engine never became ready") }
        for letter in "nihao" { controller.handle(.character(String(letter))) }
        let waiting = controller.state.composition
        XCTAssertTrue(spin { controller.state.candidates.first?.text == "你好" }, "candidates never arrived: \(controller.state)")
        let candidates = controller.state.candidates.prefix(3).map(\.text)
        controller.wordSegmentation = false
        controller.handle(.space)
        XCTAssertTrue(spin { !output.inserted.isEmpty }, "space committed nothing")
        return Outcome(inserted: output.inserted, unhandled: controller.unhandledLetters,
                       compositionWhileWaiting: waiting, candidatesAfter: Array(candidates))
    }

    /// Seams, four-key corners and row indents all resolve to the nearest key; wide keys are measured by edge.
    func testGapTouchesGoToNearestKeyByEdge() {
        let q = UIView(frame: CGRect(x: 3, y: 0, width: 30, height: 40))
        let w = UIView(frame: CGRect(x: 39, y: 0, width: 30, height: 40))
        let a = UIView(frame: CGRect(x: 21, y: 48, width: 30, height: 40))
        let space = UIView(frame: CGRect(x: 60, y: 96, width: 200, height: 40))
        let keys = [q, w, a, space]
        XCTAssertTrue(KeyboardView.nearestKey(to: CGPoint(x: 35, y: 20), in: keys) === q)  // horizontal seam, nearer Q
        XCTAssertTrue(KeyboardView.nearestKey(to: CGPoint(x: 37, y: 20), in: keys) === w)  // horizontal seam, nearer W
        XCTAssertTrue(KeyboardView.nearestKey(to: CGPoint(x: 36, y: 46), in: keys) === a)  // corner between Q, W and A
        XCTAssertTrue(KeyboardView.nearestKey(to: CGPoint(x: 5, y: 60), in: keys) === a)   // row indent left of A
        XCTAssertTrue(KeyboardView.nearestKey(to: CGPoint(x: 200, y: 92), in: keys) === space) // above the far end of space
    }

    /// With AI correction and the assistant both off the AI row is gone and the keyboard is shorter by its height.
    func testAiRowDisappearsWhenAiIsOff() {
        let full = KeyboardView.preferredHeight(landscape: false)
        XCTAssertEqual(full - KeyboardView.preferredHeight(landscape: false, aiBar: false), 30)
        let view = KeyboardView(controller: KeyboardController(service: nil, output: nil))
        view.showsAiBar = false
        XCTAssertTrue(view.aiBar.isHidden)
        XCTAssertEqual(view.intrinsicContentSize.height,
                       KeyboardView.preferredHeight(landscape: false, numberRow: view.numberRowEnabled, aiBar: false) + view.heightOffset)
    }

    /// Like WeChat's keyboard: capital letters on the keys in Chinese mode, lowercase pinyin typed.
    func testChineseModeShowsCapitalLettersButTypesLowercase() {
        func letterQ(_ mode: InputMode, _ shift: ShiftState) -> KeySpec? {
            KeyboardLayout(panel: .letters, mode: mode, shift: shift, returnKind: .standard,
                           showGlobe: false, numberRow: false, traits: .init()).rows.joined().compactMap { item -> KeySpec? in
                guard case .key(let spec) = item, spec.id == "q" else { return nil }
                return spec
            }.first
        }
        XCTAssertEqual(letterQ(.chinese, .off)?.title, "Q")
        XCTAssertEqual(letterQ(.chinese, .off)?.action, .character("q"))
        XCTAssertEqual(letterQ(.english, .off)?.title, "q")
        XCTAssertEqual(letterQ(.english, .once)?.title, "Q")
        XCTAssertEqual(letterQ(.english, .once)?.action, .character("Q"))
    }

    func testChineseSymbolPagesKeepGeometryAndEnglishSymbolsLiteral() {
        for numberRow in [false, true] {
            func layout(_ panel: Panel) -> KeyboardLayout {
                KeyboardLayout(panel: panel, mode: .chinese, shift: .off, returnKind: .standard,
                               showGlobe: true, numberRow: numberRow, traits: .init(layout: .url))
            }
            func keys(in layout: KeyboardLayout) -> [String: KeySpec] {
                Dictionary(uniqueKeysWithValues: layout.rows.flatMap { row in
                    row.compactMap { item -> (String, KeySpec)? in
                        guard case .key(let spec) = item else { return nil }
                        return (spec.id, spec)
                    }
                })
            }
            let numbers = layout(.numbers)
            let symbols = layout(.symbols)
            let ascii = layout(.asciiSymbols)
            let weights = numbers.rows.map { $0.map(\.weight) }
            XCTAssertEqual(symbols.rows.map { $0.map(\.weight) }, weights)
            XCTAssertEqual(ascii.rows.map { $0.map(\.weight) }, weights)

            let numberKeys = keys(in: numbers)
            let symbolKeys = keys(in: symbols)
            let asciiKeys = keys(in: ascii)
            XCTAssertEqual(numberKeys["symbols"]?.action, .panel(.symbols))
            XCTAssertEqual(symbolKeys["ascii-symbols"]?.action, .panel(.asciiSymbols))
            XCTAssertEqual(asciiKeys["numbers"]?.action, .panel(.numbers))
            XCTAssertEqual(asciiKeys["language"]?.title, "中")
            XCTAssertEqual(numberKeys["sym.。"]?.action, .character("."))
            XCTAssertEqual(numberKeys["url.."]?.action, .urlShortcut("."))
            XCTAssertEqual(numberKeys["url./"]?.action, .urlShortcut("/"))
            XCTAssertEqual(numberKeys["sym.:"]?.title, "：")
            XCTAssertEqual(numberKeys["sym.\""]?.title, "“”")
            XCTAssertEqual(symbolKeys["sym.{"]?.action, .character("{"))
            for mark in [".", ",", "?", "!", "'", ":", ";", "(", ")", "\"", "/"] {
                XCTAssertEqual(asciiKeys["sym.\(mark)"]?.title, mark)
                XCTAssertEqual(asciiKeys["sym.\(mark)"]?.action, .literal(mark))
            }
        }
    }

    /// WeChat and browser address bars never report the keyboard's own inserts: the automatic return key
    /// ("发送", "前往") must light up after typing and must reach the host even while drawn disabled.
    func testAutomaticReturnKeyFollowsOwnInsertsInSilentHosts() {
        let output = ProxyFake()   // lags: no textDidChange ever arrives
        let controller = KeyboardController(service: nil, output: output)
        controller.setTraits(.init(layout: .url, enablesReturnKeyAutomatically: true, hasText: false),
                             contextBefore: nil, contextAfter: nil)
        XCTAssertFalse(controller.state.traits.returnEnabled)
        controller.handle(.enter)
        XCTAssertEqual(output.inserted, ["\n"], "a dimmed return key still goes to the host")
        for letter in "gta" { controller.handle(.character(String(letter))) }
        XCTAssertTrue(controller.state.traits.returnEnabled, "typing must enable the return key")
        controller.handle(.enter)
        XCTAssertEqual(output.inserted.last, "\n")
    }

    func testNearKeyCorrectionIsOnByDefaultAndSurvivesDecoding() throws {
        XCTAssertTrue(KeyboardSettings().nearKeyCorrection)
        // Older settings (with the removed function-key protection) decode with correction on.
        let old = try JSONDecoder().decode(KeyboardSettings.self, from: Data("{\"popup\":true,\"protectFunctionKeys\":true}".utf8))
        XCTAssertTrue(old.nearKeyCorrection)
        var off = KeyboardSettings()
        off.nearKeyCorrection = false
        let copy = try JSONDecoder().decode(KeyboardSettings.self, from: JSONEncoder().encode(off))
        XCTAssertFalse(copy.nearKeyCorrection)
    }

    func testAddressBarRetainsLanguageAndComposesPinyin() throws {
        let output = ProxyFake()
        let service = RimeService(configuration: RimeServiceConfiguration(
            sharedDataDirectory: try sharedDirectory(), userDataDirectory: temporaryUserDirectory().path))
        let controller = KeyboardController(service: service, output: output)
        controller.prepare()
        controller.setTraits(.init(layout: .url), contextBefore: "", contextAfter: "")
        XCTAssertEqual(controller.state.mode, .chinese)
        for letter in "nihao" { controller.handle(.character(String(letter))) }
        XCTAssertTrue(spin { controller.state.candidates.first?.text == "你好" })
        controller.selectCandidate(at: 0)
        XCTAssertTrue(spin { output.inserted.contains("你好") })
        for letter in "www" { controller.handle(.character(String(letter))) }
        controller.handle(.urlShortcut("."))
        XCTAssertTrue(spin { output.inserted.joined().hasSuffix("www.") })
        controller.handle(.urlShortcut("/"))
        XCTAssertTrue(spin { output.inserted.joined().hasSuffix("www./") })
        controller.handle(.language)
        controller.setTraits(.init(), contextBefore: "", contextAfter: "")
        controller.setTraits(.init(layout: .url), contextBefore: "", contextAfter: "")
        XCTAssertEqual(controller.state.mode, .english)
        controller.handle(.language)
        XCTAssertEqual(controller.state.mode, .chinese)
    }

    /// A slow device: the engine needs a second after the keyboard appeared. Typing immediately must give the
    /// same result as the normal path, and no letter may land in the document as plain text.
    func testKeysTypedBeforeTheEngineIsReadyGiveTheNormalResult() throws {
        let normal = try typeNihao(startDelay: 0, waitForEngineFirst: true)
        let slow = try typeNihao(startDelay: 1.0, waitForEngineFirst: false)
        XCTAssertEqual(normal.inserted, ["你好"])
        XCTAssertEqual(slow.inserted, normal.inserted, "typing before the engine was ready changed the result")
        XCTAssertEqual(slow.candidatesAfter, normal.candidatesAfter)
        XCTAssertEqual(slow.unhandled, 0, "a letter fell through to plain text")
        XCTAssertEqual(slow.compositionWhileWaiting, "nihao", "the typed letters show in the composition row while the engine starts")
        ocInfo("f1.slowStart.inserted=\(slow.inserted.joined()) unhandled=\(slow.unhandled)")
    }

    /// Backspace and clear edit the buffered letters, they do not reach the document.
    func testBackspaceEditsTheBufferedLettersWhileTheEngineStarts() throws {
        let output = ProxyFake()
        let service = RimeService(configuration: RimeServiceConfiguration(
            sharedDataDirectory: try sharedDirectory(), userDataDirectory: temporaryUserDirectory().path, startDelay: 1.0))
        let controller = KeyboardController(service: service, output: output)
        controller.prepare()
        for letter in "nix" { controller.handle(.character(String(letter))) }
        controller.handle(.delete)
        XCTAssertEqual(controller.state.composition, "ni")
        XCTAssertTrue(output.inserted.isEmpty)
        XCTAssertEqual(output.deletions, 0, "the document must not change while the engine starts")
        for letter in "hao" { controller.handle(.character(String(letter))) }
        XCTAssertTrue(spin { controller.state.candidates.first?.text == "你好" })
        XCTAssertEqual(controller.unhandledLetters, 0)
    }

    func testPendingURLCommitDoesNotEnterAnotherDocument() throws {
        let output = ProxyFake()
        let service = RimeService(configuration: RimeServiceConfiguration(
            sharedDataDirectory: try sharedDirectory(), userDataDirectory: temporaryUserDirectory().path))
        let controller = KeyboardController(service: service, output: output)
        controller.setTraits(.init(layout: .url), contextBefore: nil, contextAfter: nil)
        for letter in "www" { controller.handle(.character(String(letter))) }
        controller.handle(.urlShortcut("/"))
        output.identifier = UUID()

        // The proxy can already refer to the next field before UIKit reports the focus change.
        var drained = false
        service.refresh { _ in drained = true }
        XCTAssertTrue(spin { drained })
        XCTAssertTrue(output.inserted.isEmpty)
    }

    func testLanguageChangeKeepsPendingReturnAheadOfNewEnglishText() throws {
        let output = ProxyFake()
        let service = RimeService(configuration: RimeServiceConfiguration(
            sharedDataDirectory: try sharedDirectory(), userDataDirectory: temporaryUserDirectory().path))
        let controller = KeyboardController(service: service, output: output)
        for letter in "ni" { controller.handle(.character(String(letter))) }
        controller.handle(.enter)
        controller.handle(.language)
        controller.handle(.character("X"))

        XCTAssertTrue(spin { output.inserted.count == 2 })
        XCTAssertEqual(output.inserted, ["ni", "X"])
    }

    func testPasteConfirmsTheNewestCompositionBeforeInserting() throws {
        let output = ProxyFake()
        let service = RimeService(configuration: RimeServiceConfiguration(
            sharedDataDirectory: try sharedDirectory(), userDataDirectory: temporaryUserDirectory().path))
        let controller = KeyboardController(service: service, output: output)
        for letter in "ni" { controller.handle(.character(String(letter))) }
        XCTAssertTrue(spin { controller.state.candidates.first?.text == "你" })
        for letter in "hao" { controller.handle(.character(String(letter))) }
        controller.paste(" €")

        XCTAssertTrue(spin { output.inserted.count == 2 })
        XCTAssertEqual(output.inserted, ["你好", " €"])
        XCTAssertFalse(controller.state.isComposing)
    }

    func testCollapsedCandidateGridDiscardsItsPendingRefresh() throws {
        let service = RimeService(configuration: RimeServiceConfiguration(
            sharedDataDirectory: try sharedDirectory(), userDataDirectory: temporaryUserDirectory().path))
        let controller = KeyboardController(service: service, output: nil)
        for letter in "ni" { controller.handle(.character(String(letter))) }
        XCTAssertTrue(spin { !controller.state.candidates.isEmpty })
        controller.expandCandidates()
        controller.collapseCandidates()

        var drained = false
        service.refresh { _ in drained = true }
        XCTAssertTrue(spin { drained })
        XCTAssertNil(controller.state.moreCandidates)
    }
}


final class LetterTapOrderTests: XCTestCase {
    func testReverseReleaseKeepsContactOrder() {
        var taps = LetterTapOrder<String>(maximumWait: 0.045)
        taps.begin("n")
        taps.begin("i")
        XCTAssertEqual(taps.finish("i", at: 1), [])
        XCTAssertEqual(taps.finish("n", at: 1.02), ["n", "i"])
        XCTAssertNil(taps.deadline)
    }

    func testCancelAndTimeoutDoNotInventOrDuplicateTaps() {
        var taps = LetterTapOrder<Int>(maximumWait: 0.045)
        taps.begin(1)
        taps.begin(2)
        XCTAssertEqual(taps.finish(2, at: 1), [])
        XCTAssertEqual(taps.cancel(1), [2])
        taps.begin(3)
        taps.begin(4)
        XCTAssertEqual(taps.finish(4, at: 2), [])
        XCTAssertEqual(taps.expire(at: 2.04), [])
        XCTAssertEqual(taps.expire(at: 2.05), [4])
        taps.begin(5)
        XCTAssertEqual(taps.finish(5, at: 2.06), [5])
        XCTAssertEqual(taps.finish(3, at: 2.07), [3])
        XCTAssertEqual(taps.finish(3, at: 2.08), [])
    }

    func testTextControlDrainsCompletedLettersAndCancelsUnfinishedOnes() {
        var taps = LetterTapOrder<String>(maximumWait: 0.045)
        taps.begin("a")
        taps.begin("b")
        XCTAssertEqual(taps.finish("b", at: 1), [])
        XCTAssertEqual(taps.settle(), ["b"])
        XCTAssertEqual(taps.finish("a", at: 1.01), [])
        XCTAssertNil(taps.deadline)
    }
}
