// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation
@testable import OCCore
import XCTest

final class KeyboardHealthTests: XCTestCase {
    private let t0 = Date(timeIntervalSince1970: 1_800_000_000)

    func testANormalHideIsNotAnExit() {
        var health = KeyboardHealth()
        health.processStarted(now: t0, processID: 10)
        health.appeared(now: t0, processID: 10, appVersion: "0.3.51", grammar: true, memoryMB: 20)
        health.record(stage: "engine", memoryMB: 31.24, now: t0)
        health.disappeared()
        health.processStarted(now: t0.addingTimeInterval(60), processID: 11)
        XCTAssertTrue(health.abnormalExits.isEmpty)
        XCTAssertEqual(health.cleanSessions, 1)
        XCTAssertEqual(health.peakMB, 31.2)
        XCTAssertFalse(health.grammarPaused(now: t0.addingTimeInterval(60)))
    }

    func testDyingOnScreenIsRecordedAndPausesTheGrammarModel() {
        var health = KeyboardHealth()
        health.processStarted(now: t0, processID: 10)
        health.appeared(now: t0, processID: 10, appVersion: "0.3.51", grammar: true, memoryMB: 22)
        health.record(stage: "engine", memoryMB: 48, now: t0)
        health.record(stage: nil, memoryMB: 71.5, now: t0)
        // The process is killed: no disappeared(). The next process finds the session still open.
        let later = t0.addingTimeInterval(30)
        health.processStarted(now: later, processID: 12)
        XCTAssertEqual(health.abnormalExits.count, 1)
        XCTAssertEqual(health.abnormalExits[0].session.stage, "engine")
        XCTAssertEqual(health.abnormalExits[0].session.peakMB, 71.5)
        XCTAssertEqual(health.abnormalExits[0].session.stageMB["engine"], 48)
        XCTAssertNil(health.visible)
        XCTAssertTrue(health.grammarPaused(now: later.addingTimeInterval(3600)))
        XCTAssertFalse(health.grammarPaused(now: later.addingTimeInterval(KeyboardHealth.grammarPause + 1)))
        XCTAssertEqual(health.exitSummaries.count, 1)
        XCTAssertTrue(health.exitSummaries[0].contains("语法模型开"))
    }

    func testAnExitWithoutGrammarDoesNotPauseIt() {
        var health = KeyboardHealth()
        health.appeared(now: t0, processID: 10, appVersion: "0.3.51", grammar: false, memoryMB: 20)
        health.processStarted(now: t0.addingTimeInterval(5), processID: 11)
        XCTAssertEqual(health.abnormalExits.count, 1)
        XCTAssertFalse(health.grammarPaused(now: t0.addingTimeInterval(10)))
    }

    func testTheSameProcessAppearingAgainIsNotAnExitAndOldExitsRollOff() {
        var health = KeyboardHealth()
        health.appeared(now: t0, processID: 10, appVersion: "x", grammar: false, memoryMB: nil)
        health.processStarted(now: t0, processID: 10)
        XCTAssertTrue(health.abnormalExits.isEmpty)
        for pid in Int32(20)..<Int32(32) {
            health.appeared(now: t0, processID: pid, appVersion: "x", grammar: false, memoryMB: nil)
            health.processStarted(now: t0, processID: pid + 100)
        }
        XCTAssertEqual(health.abnormalExits.count, KeyboardHealth.maxExits)
    }

    func testASessionHiddenBeforeItWasShownIsRecorded() {
        var health = KeyboardHealth()
        health.appeared(now: t0, processID: 10, appVersion: "x", grammar: false, memoryMB: 10)
        health.visible?.launchMs = 2400
        health.disappeared()   // the system gave up and switched keyboards; this process lived on
        XCTAssertTrue(health.abnormalExits.isEmpty)
        XCTAssertEqual(health.incompleteAppears?.count, 1)
        XCTAssertTrue(health.incompleteSummaries[0].contains("2400 ms"))
        XCTAssertEqual(health.slowestLaunchMs, 2400)
        health.appeared(now: t0, processID: 10, appVersion: "x", grammar: false, memoryMB: 10)
        health.record(stage: "appeared", memoryMB: 12, now: t0)
        health.disappeared()
        XCTAssertEqual(health.incompleteAppears?.count, 1, "a shown session is not incomplete")
    }

    func testAnOlderRecordWithoutTheNewFieldsStillLoads() throws {
        let old = #"{"abnormalExits":[],"cleanSessions":2,"peakMB":13.8}"#
        let health = try DiagnosticsFiles.decoder().decode(KeyboardHealth.self, from: Data(old.utf8))
        XCTAssertEqual(health.cleanSessions, 2)
        XCTAssertNil(health.incompleteAppears)
    }

    func testRoundTripsThroughJSON() throws {
        var health = KeyboardHealth()
        health.appeared(now: t0, processID: 10, appVersion: "x", grammar: true, memoryMB: 12.3)
        let data = try DiagnosticsFiles.encoder().encode(health)
        XCTAssertEqual(try DiagnosticsFiles.decoder().decode(KeyboardHealth.self, from: data), health)
    }
}
