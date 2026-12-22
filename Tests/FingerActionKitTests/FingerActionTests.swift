import XCTest
@testable import FingerActionKit

final class FingerActionTests: XCTestCase {
    func testMapSurvivesStorage() throws {
        var map = FingerActionMap()
        map[0] = .preset(.callMute)
        map[3] = .keys(try XCTUnwrap(KeyCombo(keyCode: 8, modifiers: KeyCombo.command, label: "C")))
        let restored = try JSONDecoder().decode(FingerActionMap.self, from: JSONEncoder().encode(map))
        XCTAssertEqual(restored, map)
        XCTAssertNil(restored[1])
    }

    func testRemovingAnAction() {
        var map = FingerActionMap()
        map[2] = .preset(.copy)
        map[2] = nil
        XCTAssertEqual(map, FingerActionMap())
    }

    func testPlainAndShiftedKeysAreRefused() {
        XCTAssertNil(KeyCombo(keyCode: 8, modifiers: 0, label: "C"))
        XCTAssertNil(KeyCombo(keyCode: 8, modifiers: KeyCombo.shift, label: "C"))
    }

    func testFunctionKeyNeedsNoModifier() {
        XCTAssertNotNil(KeyCombo(keyCode: 96, modifiers: 0, label: "F5"))
    }

    func testUnrelatedModifierBitsAreDropped() throws {
        let capsLock: UInt = 1 << 16
        let combo = try XCTUnwrap(KeyCombo(keyCode: 8, modifiers: KeyCombo.command | capsLock, label: "C"))
        XCTAssertEqual(combo.modifiers, KeyCombo.command)
    }
}
