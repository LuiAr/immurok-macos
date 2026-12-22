import XCTest
@testable import immurokApp

final class PamKeyIdCacheTests: XCTestCase {
    private var reads = 0

    private func check(_ cache: PamKeyIdCache, answer: String?) -> String? {
        cache.id {
            reads += 1
            return answer
        }
    }

    func testRepeatedChecksReadOnce() {
        let cache = PamKeyIdCache()
        for _ in 0..<5 { XCTAssertEqual(check(cache, answer: "a1"), "a1") }
        XCTAssertEqual(reads, 1)
    }

    func testRefusalIsNotAskedAgain() {
        let cache = PamKeyIdCache()
        for _ in 0..<5 { XCTAssertNil(check(cache, answer: nil)) }
        XCTAssertEqual(reads, 1)
    }

    func testKeyReadElsewhereReplacesARefusal() {
        let cache = PamKeyIdCache()
        XCTAssertNil(check(cache, answer: nil))
        cache.remember("b2")
        XCTAssertEqual(check(cache, answer: nil), "b2")
        XCTAssertEqual(reads, 1)
    }

    func testForgettingReadsAgain() {
        let cache = PamKeyIdCache()
        XCTAssertEqual(check(cache, answer: "a1"), "a1")
        cache.forget()
        XCTAssertEqual(check(cache, answer: "c3"), "c3")
        XCTAssertEqual(reads, 2)
    }
}
