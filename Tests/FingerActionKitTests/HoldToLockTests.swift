import XCTest
@testable import FingerActionKit

final class HoldToLockTests: XCTestCase {
    func testActionRunsAtOnceWhenHoldingDoesNotLock() {
        XCTAssertNil(HoldToLock.wait(for: .preset(.callMute), sinceMatch: 0, isEnabled: false))
    }

    func testActionWaitsForTheRestOfTheWindow() throws {
        let wait = try XCTUnwrap(HoldToLock.wait(for: .preset(.callMute), sinceMatch: 0.3, isEnabled: true))
        XCTAssertEqual(wait, HoldToLock.window - 0.3, accuracy: 0.001)
    }

    func testRecordedKeysWaitToo() throws {
        let copy = try XCTUnwrap(KeyCombo(keyCode: 8, modifiers: KeyCombo.command, label: "C"))
        XCTAssertEqual(HoldToLock.wait(for: .keys(copy), sinceMatch: 0, isEnabled: true), HoldToLock.window)
    }

    func testSlowMatchStillGivesWayToAQueuedHold() {
        XCTAssertEqual(HoldToLock.wait(for: .preset(.paste), sinceMatch: 5, isEnabled: true), HoldToLock.minimumWait)
    }

    func testClockMovingBackDoesNotStretchTheWait() {
        XCTAssertEqual(HoldToLock.wait(for: .preset(.paste), sinceMatch: -60, isEnabled: true), HoldToLock.window)
    }

    func testLockingNeverWaits() {
        XCTAssertNil(HoldToLock.wait(for: .preset(.lockMac), sinceMatch: 0, isEnabled: true))
    }
}
