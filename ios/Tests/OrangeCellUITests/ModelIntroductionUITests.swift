// SPDX-License-Identifier: GPL-3.0-or-later
import XCTest

/// 自定义模型 is introduced first, and nothing is turned on or asked for before the person agrees. Each test needs an
/// app whose introduction was not answered yet; launches with an -OC argument leave it alone.
final class ModelIntroductionUITests: XCTestCase {
    private let app = XCUIApplication(bundleIdentifier: "io.github.ninmiao.orangecell")

    override func setUp() { continueAfterFailure = false }

    private var turnOn: XCUIElement { app.buttons["oc.intro.on"].firstMatch }
    private var notNow: XCUIElement { app.buttons["oc.intro.later"].firstMatch }
    private var first: XCUIElement { app.secureTextFields["oc.password.first"] }
    private var second: XCUIElement { app.secureTextFields["oc.password.second"] }
    private var modelSwitch: XCUIElement { app.switches["oc.learning.enabled"].firstMatch }
    private var backUp: XCUIElement { app.buttons["oc.learning.backup"].firstMatch }

    /// As from the home screen: no -OC argument.
    private func launch() {
        app.launchArguments = []
        app.launch()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 30), "the app did not come up")
    }

    private func gone(_ element: XCUIElement, _ timeout: TimeInterval = 10) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while element.exists, Date() < deadline { Thread.sleep(forTimeInterval: 0.3) }
        return !element.exists
    }

    private func relaunchIntroducesNothing() {
        app.terminate()
        launch()
        XCTAssertTrue(app.descendants(matching: .any)["oc.home.learning"].firstMatch.waitForExistence(timeout: 20))
        Thread.sleep(forTimeInterval: 2)
        XCTAssertFalse(notNow.exists, "introduced a second time")
        XCTAssertFalse(first.exists, "the password is asked for without a reason")
    }

    private func openPage(on: Bool) {
        app.descendants(matching: .any)["oc.home.learning"].firstMatch.tap()
        XCTAssertTrue(modelSwitch.waitForExistence(timeout: 15), "the page 自定义模型 did not open")
        expectSwitch(on)
    }

    private func flipSwitch() { modelSwitch.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap() }

    /// Backups are offered while the model is on, and only then.
    private func expectSwitch(_ on: Bool, file: StaticString = #filePath, line: UInt = #line) {
        let deadline = Date().addingTimeInterval(6)
        while (modelSwitch.value as? String) != (on ? "1" : "0") || backUp.exists != on, Date() < deadline { Thread.sleep(forTimeInterval: 0.3) }
        XCTAssertEqual(modelSwitch.value as? String, on ? "1" : "0", "the switch", file: file, line: line)
        XCTAssertEqual(backUp.exists, on, "backups offered", file: file, line: line)
    }

    private func enter(_ field: XCUIElement, _ text: String) {
        field.tap()
        Thread.sleep(forTimeInterval: 0.8)
        app.typeText(text)
    }

    func testThePasswordComesOnlyAfterAgreeing() {
        launch()
        XCTAssertTrue(turnOn.waitForExistence(timeout: 30), "自定义模型 was not introduced")
        Thread.sleep(forTimeInterval: 1)
        saveShot("model-1-introduction")
        XCTAssertFalse(first.exists, "the password is asked for before the introduction was answered")

        turnOn.tap()
        XCTAssertTrue(first.waitForExistence(timeout: 10), "打开 did not ask for a backup password")
        Thread.sleep(forTimeInterval: 0.8)
        saveShot("model-2-password")
        let back = app.buttons["BackButton"].firstMatch
        (back.exists ? back : app.navigationBars.buttons.element(boundBy: 0)).tap()
        XCTAssertTrue(gone(first), "the password step did not close")
        XCTAssertTrue(notNow.waitForExistence(timeout: 5), "cancelling does not lead back to the introduction")

        turnOn.tap()
        XCTAssertTrue(first.waitForExistence(timeout: 10))
        app.buttons["oc.password.save"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["至少 6 位"].waitForExistence(timeout: 5), "an empty password was not refused")
        enter(first, "fixture1")
        enter(second, "fixture1")
        app.buttons["oc.password.save"].firstMatch.tap()
        XCTAssertTrue(gone(first), "the password step stayed after 保存")
        XCTAssertTrue(gone(notNow), "the introduction stayed after it was answered")

        relaunchIntroducesNothing()
        openPage(on: true)
        saveShot("model-3-on")
        // Off and on again asks nothing: how backups are protected is already chosen.
        flipSwitch()
        expectSwitch(false)
        saveShot("model-4-off")
        flipSwitch()
        expectSwitch(true)
        XCTAssertFalse(first.exists)
    }

    func testNotNowIsFinalAndTheSwitchTurnsItOnLater() {
        launch()
        XCTAssertTrue(notNow.waitForExistence(timeout: 30), "自定义模型 was not introduced")
        notNow.tap()
        XCTAssertTrue(gone(notNow), "the introduction stayed after 暂不打开")
        XCTAssertFalse(first.exists, "a password is asked for although the model stays off")

        relaunchIntroducesNothing()
        openPage(on: false)
        flipSwitch()
        XCTAssertTrue(first.waitForExistence(timeout: 10), "the switch did not ask for a backup password")
        Thread.sleep(forTimeInterval: 0.8)
        saveShot("model-5-switch-asks")
        app.buttons["取消"].firstMatch.tap()
        XCTAssertTrue(gone(first))
        expectSwitch(false)

        flipSwitch()
        XCTAssertTrue(first.waitForExistence(timeout: 10))
        app.buttons["oc.password.plain"].firstMatch.tap()
        XCTAssertTrue(gone(first))
        expectSwitch(true)
        saveShot("model-6-on-without-password")
    }
}
