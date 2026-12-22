import XCTest
@testable import FingerActionKit

final class BrowserTabTests: XCTestCase {
    private let meetURL = "https://meet.google.com/abc-defg-hij"

    func testParse() {
        let tabs = BrowserTab.parse("w1\tA-1\ttrue\t\(meetURL)\nw1\tB\tfalse\t\n")
        XCTAssertEqual(tabs, [
            BrowserTab(windowID: "w1", id: "A-1", isShown: true, url: meetURL),
            BrowserTab(windowID: "w1", id: "B", isShown: false, url: ""),
        ])
    }

    func testUnsafeIDsAndBrokenLinesAreDropped() {
        XCTAssertEqual(BrowserTab.parse("w1\ta\" & quit\ttrue\thttps://example.com\nnonsense\n\n"), [])
    }

    func testMeetIsPreferredOverTeams() {
        let tabs = BrowserTab.parse("w\t1\ttrue\thttps://teams.microsoft.com/v2/\nw\t2\tfalse\t\(meetURL)")
        XCTAssertEqual(tabs.callTab?.id, "2")
        XCTAssertNil(BrowserTab.parse("w\t1\ttrue\thttps://meet.google.com/landing").callTab)
    }

    func testRestoreInTheSameWindow() throws {
        let tabs = BrowserTab.parse("w\t1\ttrue\thttps://example.com\nw\t2\tfalse\t\(meetURL)")
        XCTAssertEqual(tabs.tabsToRestore(after: try XCTUnwrap(tabs.callTab)).map(\.id), ["1"])
    }

    func testRestoreAcrossWindowsEndsWithTheFrontOne() throws {
        let tabs = BrowserTab.parse("""
        front\t1\ttrue\thttps://example.com
        back\t2\ttrue\thttps://example.org
        back\t3\tfalse\t\(meetURL)
        """)
        XCTAssertEqual(tabs.tabsToRestore(after: try XCTUnwrap(tabs.callTab)).map(\.id), ["2", "1"])
    }

    func testNothingToRestoreWhenTheCallIsInFront() throws {
        let tabs = BrowserTab.parse("w\t1\ttrue\t\(meetURL)\nw\t2\tfalse\thttps://example.com")
        XCTAssertEqual(tabs.tabsToRestore(after: try XCTUnwrap(tabs.callTab)), [])
    }
}
