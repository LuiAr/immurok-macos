import XCTest
@testable import FingerActionKit

final class CallMatcherTests: XCTestCase {
    func testCallURLs() {
        XCTAssertEqual(CallMatcher.service(url: "https://meet.google.com/abc-defg-hij?authuser=0"), .meet)
        XCTAssertEqual(CallMatcher.service(url: "https://teams.microsoft.com/v2/"), .teams)
        XCTAssertEqual(CallMatcher.service(url: "https://teams.cloud.microsoft/"), .teams)
    }

    func testOtherURLsAreRefused() {
        XCTAssertNil(CallMatcher.service(url: "https://meet.google.com/landing"))
        XCTAssertNil(CallMatcher.service(url: "https://meet.google.com.example.com/abc-defg-hij"))
        XCTAssertNil(CallMatcher.service(url: "https://example.com/?u=https://meet.google.com/abc-defg-hij"))
        XCTAssertNil(CallMatcher.service(url: "http://teams.microsoft.com/"))
        XCTAssertNil(CallMatcher.service(url: ""))
    }

    func testTitles() {
        XCTAssertEqual(CallMatcher.service(title: "Meet - abc-defg-hij"), .meet)
        XCTAssertEqual(CallMatcher.service(title: "Meet – Weekly planning"), .meet)
        XCTAssertEqual(CallMatcher.service(title: "Weekly planning | Microsoft Teams"), .teams)
        XCTAssertNil(CallMatcher.service(title: "Google Meet"))
        XCTAssertNil(CallMatcher.service(title: "Meeting notes"))
    }

    func testMicState() {
        XCTAssertEqual(CallMatcher.micState(label: "Turn off microphone (⌘ + d)"), .live)
        XCTAssertEqual(CallMatcher.micState(label: "Turn on microphone (⌘ + d)"), .muted)
        XCTAssertEqual(CallMatcher.micState(label: "Mute mic"), .live)
        XCTAssertEqual(CallMatcher.micState(label: "Unmute mic"), .muted)
        XCTAssertEqual(CallMatcher.micState(label: "Désactiver le micro"), .live)
        XCTAssertEqual(CallMatcher.micState(label: "Activer le micro"), .muted)
    }

    func testOtherButtonsAreNotTheMic() {
        XCTAssertFalse(CallMatcher.isMicButton(domID: nil, label: "Mute Alice's microphone"))
        XCTAssertFalse(CallMatcher.isMicButton(domID: nil, label: "Turn off camera"))
        XCTAssertFalse(CallMatcher.isMicButton(domID: "video-button", label: ""))
    }

    func testTeamsButtonInUnknownLanguageHasNoState() {
        XCTAssertTrue(CallMatcher.isMicButton(domID: "microphone-button", label: "Mikrofon"))
        XCTAssertNil(CallMatcher.micState(label: "Mikrofon"))
    }
}
