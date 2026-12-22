// SPDX-License-Identifier: GPL-3.0-or-later
import XCTest

/// The keyboard view runs inside OCTestHost as the input view of a text view
/// (`-OCEmbeddedKeyboard`), so these tests tap the real keys by accessibility
/// identifier: no coordinates, no system keyboard, no extension process. The
/// extension itself is covered by KeyboardUITests (system-level).
final class EmbeddedKeyboardUITests: XCTestCase {
    private let app = XCUIApplication(bundleIdentifier: hostBundleID)

    override func setUp() {
        continueAfterFailure = false
    }

    private func launch(dark: Bool = false) {
        app.launchArguments = ["-OCEmbeddedKeyboard", "-OCNoAutoFocus", "-OCAppearance", dark ? "dark" : "light"]
        if let shared = ProcessInfo.processInfo.environment["OC_RIME_SHARED"] {
            app.launchEnvironment["OC_RIME_SHARED"] = shared
        }
        app.launch()
        let field = app.textViews["oc.testhost.field"]
        XCTAssertTrue(field.waitForExistence(timeout: 30), "host text view missing")
        field.tap()
        XCTAssertTrue(key("space").waitForExistence(timeout: 20), "the keyboard did not appear")
    }

    private func element(_ identifier: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    private func key(_ id: String) -> XCUIElement { element("oc.key." + id) }

    private func type(_ letters: String) {
        for letter in letters { key(String(letter)).tap() }
    }

    private var fieldText: String {
        let value = (app.textViews["oc.testhost.field"].value as? String) ?? ""
        return value
    }

    private var composition: String { element("oc.composition").label.replacingOccurrences(of: " ", with: "") }

    /// Waits until `condition` holds (the first candidates arrive asynchronously after the engine starts).
    private func wait(_ message: String, timeout: TimeInterval = 20, _ condition: () -> Bool) {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if condition() { return }
            Thread.sleep(forTimeInterval: 0.3)
        }
        XCTFail("\(message) (text: \(fieldText), composition: \(composition))")
    }

    // MARK: typing

    func testLetterGapRoutesToTheNearestKey() {
        launch()
        let first = key("n").frame
        let second = key("m").frame
        XCTAssertGreaterThan(second.minX, first.maxX)
        let point = CGPoint(x: first.maxX + (second.minX - first.maxX) * 0.25, y: first.midY)
        let origin = app.coordinate(withNormalizedOffset: .zero)
        origin.withOffset(CGVector(dx: point.x - app.frame.minX, dy: point.y - app.frame.minY)).tap()
        wait("a tap between n and m should choose the nearer n") { self.composition == "n" }
    }

    func testNihaoThenChooseTheFirstCandidate() {
        launch()
        type("nihao")
        wait("candidate 0 never showed") { self.element("oc.candidate.0").exists }
        wait("the composition should show nihao") { self.composition == "nihao" }
        XCTAssertEqual(element("oc.candidate.0").label, "你好")
        saveShot("embedded-nihao-light")
        element("oc.candidate.0").tap()
        wait("你好 was not inserted") { self.fieldText == "你好" }
        XCTAssertEqual(composition, "")
        XCTAssertFalse(element("oc.candidate.0").exists, "candidates must disappear after committing")
    }

    func testSpaceMarksBoundaryUntilCandidateSelected() {
        launch()
        type("woyaochihuoguo")
        wait("candidates never showed") { self.element("oc.candidate.0").exists }
        saveShot("embedded-sentence-light")
        key("space").tap()
        XCTAssertEqual(fieldText, "")
        element("oc.candidate.0").tap()
        wait("the selected sentence was not committed") { self.fieldText == "我要吃火锅" }
    }

    private func dragSpace(from x: CGFloat, by distance: CGFloat) {
        let start = key("space").coordinate(withNormalizedOffset: CGVector(dx: x, dy: 0.5))
        let end = start.withOffset(CGVector(dx: distance, dy: 0))
        start.press(forDuration: 0.65, thenDragTo: end, withVelocity: .fast, thenHoldForDuration: 0)
    }

    func testHoldingSpaceMovesTheDocumentCaretWithoutTypingSpace() {
        launch()
        key("language").tap()
        type("abcdef")
        key("space").tap()
        XCTAssertEqual(fieldText, "abcdef ")
        key("space").press(forDuration: 0.6)
        XCTAssertEqual(fieldText, "abcdef ")

        dragSpace(from: 0.08, by: -30) // across the left edge of the key, two characters left
        key("x").tap()
        XCTAssertEqual(fieldText, "abcdexf ")
        dragSpace(from: 0.92, by: 18) // across the right edge of the key, one character right
        key("y").tap()
        XCTAssertEqual(fieldText, "abcdexfy ")

        dragSpace(from: 0.5, by: -120)
        key("z").tap()
        XCTAssertEqual(fieldText, "zabcdexfy ")
    }

    func testHoldingSpaceEditsTheRimeCaretWithoutCommitting() {
        launch()
        key("language").tap(); type("ab")
        key("language").tap(); type("nihao")
        wait("composition missing") { self.composition == "nihao" }
        dragSpace(from: 0.5, by: -30)
        XCTAssertEqual(fieldText, "ab")

        key("d7").tap()
        key("return").tap()
        wait("the digit did not insert at the Rime caret") { self.fieldText == "abnih7ao" }
    }

    func testDeleteEditsCompositionThenDocument() {
        launch()
        key("language").tap()                     // EN
        type("ab")
        XCTAssertEqual(fieldText, "ab")
        key("language").tap()                     // 中
        type("niha")
        wait("composition missing") { self.composition == "niha" }
        key("delete").tap()
        wait("backspace did not shorten the composition") { self.composition == "nih" }
        XCTAssertEqual(fieldText, "ab", "the document must not change while composing")
        key("delete").tap(); key("delete").tap(); key("delete").tap()
        wait("composition should be empty") { self.composition == "" }
        key("delete").tap()
        wait("delete should now remove from the document") { self.fieldText == "a" }
    }

    func testReturnCommitsTheRawInputWhileComposing() {
        launch()
        type("niha")
        wait("composition missing") { self.composition == "niha" }
        key("return").tap()
        wait("return did not commit") { self.fieldText.replacingOccurrences(of: " ", with: "") == "niha" }
        XCTAssertEqual(composition, "")
        key("return").tap()
        wait("return should insert a newline") { self.fieldText.hasSuffix("\n") }
    }

    func testChineseEnglishToggleAndShift() {
        launch()
        XCTAssertEqual(key("language").label, "中")
        key("language").tap()
        XCTAssertEqual(key("language").label, "EN")
        type("hello")
        XCTAssertEqual(fieldText, "hello")
        XCTAssertEqual(composition, "hello", "the English word is shown above the keys while it is typed")
        key("shift").tap()
        key("w").tap()
        XCTAssertEqual(fieldText, "helloW")
        key("o").tap()
        XCTAssertEqual(fieldText, "helloWo", "shift applies to one letter only")
        key("shift").doubleTap()    // double tap: caps lock
        type("ab")
        XCTAssertEqual(fieldText, "helloWoAB")
        saveShot("embedded-english-light")
        key("language").tap()
        XCTAssertEqual(key("language").label, "中")
        type("ni")
        wait("candidates should be back in 中 mode") { self.element("oc.candidate.0").exists }
    }

    func testDigitsInsidePinyinDoNotSelectOrCommit() {
        launch()
        type("pingguo"); key("d1").tap(); key("d7").tap(); type("pro")
        XCTAssertEqual(fieldText, "")
        key("return").tap()
        wait("mixed pinyin was lost or committed too early") { self.fieldText == "pingguo17pro" }
        key("language").tap(); type("test")
        wait("English input preview missing") { self.composition == "test" }
    }

    func testKeyboardCanBeDismissedFromEitherEdge() {
        launch()
        let field = app.textViews["oc.testhost.field"]
        for left in [true, false] {
            let source = key(left ? "q" : "p").coordinate(withNormalizedOffset: CGVector(dx: left ? 0.25 : 0.75, dy: 0.5))
            let end = source.withOffset(CGVector(dx: left ? 125 : -125, dy: 0))
            source.press(forDuration: 0.02, thenDragTo: end, withVelocity: .fast, thenHoldForDuration: 0)
            wait("keyboard stayed on screen after an edge swipe") { !self.key("space").isHittable }
            XCTAssertEqual(fieldText, "")
            field.tap()
            XCTAssertTrue(key("space").waitForExistence(timeout: 5))
        }
        element("oc.hide").tap()
        wait("hide button did not dismiss") { !self.key("space").isHittable }
    }

    func testNumbersAndSymbolsPanels() {
        launch()
        let bottom = key("space").frame
        let delete = key("delete").frame
        let letters = key("q").frame
        key("numbers").tap()
        XCTAssertEqual(key("space").frame, bottom)
        XCTAssertEqual(key("delete").frame.minY, delete.minY, accuracy: 1)
        XCTAssertEqual(key("sym.1").frame.height, letters.height, accuracy: 1)
        XCTAssertTrue(key("sym.1").waitForExistence(timeout: 5))
        key("sym.1").tap(); key("sym.2").tap()
        wait("digits were not inserted") { self.fieldText == "12" }
        // 中 mode: the key goes through Rime's punctuator, which makes the full-width mark.
        key("sym.，").tap()
        wait("the Chinese comma was not inserted") { self.fieldText == "12，" }
        // ... but a hyphen stays a hyphen, so dates and URLs are not broken.
        key("sym.-").tap()
        key("sym.3").tap()
        wait("the hyphen was changed or lost") { self.fieldText == "12，-3" }
        // Quotes pair up.
        key("sym.\"").tap()
        key("sym.\"").tap()
        wait("the quotes did not pair") { self.fieldText == "12，-3“”" }
        saveShot("embedded-numbers-light")
        key("symbols").tap()
        XCTAssertEqual(key("space").frame, bottom)
        XCTAssertEqual(key("delete").frame.minY, delete.minY, accuracy: 1)
        XCTAssertTrue(key("sym.#").waitForExistence(timeout: 5))
        key("sym.#").tap()
        wait("# was not inserted") { self.fieldText == "12，-3“”#" }
        key("ascii-symbols").tap()
        XCTAssertEqual(key("space").frame, bottom)
        XCTAssertEqual(key("delete").frame.minY, delete.minY, accuracy: 1)
        XCTAssertEqual(key("language").label, "中")
        let ascii = ".,?!':;()\"/"
        for mark in ascii { key("sym.\(mark)").tap() }
        wait("ASCII punctuation was changed in 中 mode") { self.fieldText == "12，-3“”#" + ascii }
        key("numbers").tap()
        XCTAssertTrue(key("sym.，").exists)
        key("letters").tap()
        XCTAssertTrue(key("q").waitForExistence(timeout: 5))
        // English mode: ASCII punctuation as it is.
        key("language").tap()
        key("numbers").tap()
        key("sym.,").tap()
        wait("the ASCII comma was not inserted") { self.fieldText == "12，-3“”#" + ascii + "," }
    }

    func testNumberRowTypesDigitsInBothModes() {
        launch()
        key("d1").tap(); key("d2").tap()
        XCTAssertEqual(fieldText, "12")
        key("language").tap()                     // EN
        key("d3").tap()
        XCTAssertEqual(fieldText, "123")
        saveShot("embedded-number-row-light")
    }

    /// ⌄ opens the candidate grid, a tap selects, ⌃ closes it.
    func testExpandedCandidateGrid() {
        launch()
        type("ni")
        wait("candidates never showed") { self.element("oc.candidate.1").exists }
        element("oc.expand").tap()
        wait("the grid did not open") { self.element("oc.grid.item.1").exists }
        saveShot("embedded-grid-light")
        let second = element("oc.grid.item.1").label
        element("oc.grid.item.1").tap()
        wait("the second candidate was not inserted") { self.fieldText == second }
        XCTAssertFalse(element("oc.grid").exists && element("oc.grid").isHittable, "the grid must close after a selection")
        // ⌃ closes the grid without selecting.
        type("ni")
        wait("candidates never showed again") { self.element("oc.candidate.1").exists }
        element("oc.expand").tap()
        wait("the grid did not open again") { self.element("oc.grid.item.0").exists }
        element("oc.expand").tap()
        wait("the grid did not close") { !self.element("oc.grid.item.0").exists || !self.element("oc.grid.item.0").isHittable }
    }

    func testReturnHoldDeletesAndReleaseDoesNotInsertNewline() {
        launch()
        key("language").tap(); type("abcdefgh")
        XCTAssertEqual(fieldText.count, 8)
        var before = 8
        key("return").press(forDuration: 1.6)
        if fieldText.count >= before - 1 {
            // A loaded runner can stall after the first character, as in testDeleteRepeatsWhenHeld; hold once more.
            before = fieldText.count
            note("return.afterHold remaining=\(before) of 8")
            key("return").press(forDuration: 1.6)
        }
        let remaining = fieldText
        XCTAssertLessThan(remaining.count, before - 1, "one hold removes several characters")
        XCTAssertFalse(remaining.contains("\n"))
        Thread.sleep(forTimeInterval: 0.2)
        XCTAssertEqual(fieldText, remaining)
        key("return").tap()
        XCTAssertEqual(fieldText, remaining + "\n")
    }

    func testDeleteRepeatsWhenHeld() {
        launch()
        key("language").tap()
        type("abcdefghij")
        XCTAssertEqual(fieldText.count, 10)
        key("delete").press(forDuration: 2.0)
        note("delete.afterHold remaining=\(fieldText.count) of 10")
        if fieldText.count >= 5 {
            // A loaded runner can swallow the press (seen once: one character gone); hold once more.
            key("delete").press(forDuration: 2.0)
            note("delete.afterSecondHold remaining=\(fieldText.count)")
        }
        saveShot("embedded-delete-hold")
        wait("holding delete should remove several characters") { self.fieldText.count < 5 }
    }

    // MARK: screenshots (light and dark)

    /// The landscape layout (shorter keys, smaller candidate bar) in the same host.
    func testScreenshotLandscape() {
        launch()
        XCUIDevice.shared.orientation = .landscapeLeft
        Thread.sleep(forTimeInterval: 2)
        XCTAssertTrue(key("space").waitForExistence(timeout: 10))
        type("ni")
        wait("candidate bar never filled in landscape") { self.element("oc.candidate.0").exists }
        saveShot("embedded-landscape-1-zh-candidates")
        key("delete").tap(); key("delete").tap()
        key("language").tap()
        type("hello")
        saveShot("embedded-landscape-2-en")
        XCUIDevice.shared.orientation = .portrait
    }

    /// The ⋯ function page (tiles with icons, as on Android) opens, toggles 简繁, and goes back to the keys.
    /// Leaves the README screenshots (typing with the AI row, and the function page) in light and dark.
    func testFunctionPageAndReadmeShots() {
        for dark in [false, true] {
            let name = dark ? "dark" : "light"
            launch(dark: dark)
            type("woyaochihuogu")
            wait("candidates never showed") { self.element("oc.candidate.1").exists }
            XCTAssertTrue(element("oc.ai.script").exists, "the 简繁 key is on the AI row")
            saveShot("readme-\(name)-typing")
            element("oc.tools").tap()
            let script = element("oc.tools.script")
            XCTAssertTrue(script.waitForExistence(timeout: 5), "the function page did not open")
            for tool in ["clipboard", "emoji", "assistant", "settings", "hide"] {
                XCTAssertTrue(element("oc.tools." + tool).exists, "tile \(tool) missing")
            }
            saveShot("readme-\(name)-tools")
            script.tap()
            wait("the page did not close after a tool") { !self.element("oc.tools.script").exists || !self.element("oc.tools.script").isHittable }
            element("oc.tools").tap()
            XCTAssertTrue(element("oc.tools.back").waitForExistence(timeout: 5))
            XCTAssertEqual(element("oc.tools.script").value as? String, "繁体", "简繁 did not toggle")
            element("oc.tools.back").tap()
            wait("back did not return to the keys") { self.key("space").isHittable }
            app.terminate()
        }
    }

    func testScreenshotsLight() { screenshots(dark: false) }
    func testScreenshotsDark() { screenshots(dark: true) }

    private func screenshots(dark: Bool) {
        let name = dark ? "dark" : "light"
        launch(dark: dark)
        saveShot("embedded-\(name)-1-zh-idle")
        type("ni")
        wait("candidate bar never filled") { self.element("oc.candidate.5").exists }
        saveShot("embedded-\(name)-2-zh-candidates")
        key("delete").tap(); key("delete").tap()
        key("language").tap()
        type("hello")
        saveShot("embedded-\(name)-3-en")
        key("numbers").tap()
        saveShot("embedded-\(name)-4-123")
        key("symbols").tap()
        saveShot("embedded-\(name)-5-symbols")
    }
}
