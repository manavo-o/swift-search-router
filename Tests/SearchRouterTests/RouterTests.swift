import SearchRouter
import XCTest

final class RouterTests: XCTestCase {
    func testSearches() {
        for query in ["will smith", "can opener", "vs code download", "", "   "] {
            XCTAssertFalse(SearchIntent.predict(query), query)
        }
    }

    func testRequests() {
        for query in ["explain monads", "EXPLAIN MONADS", "why is the sky blue", "rust vs swift"] {
            XCTAssertTrue(SearchIntent.predict(query), query)
        }
    }

    func testByteLimit() {
        XCTAssertFalse(SearchIntent.predict("explain " + String(repeating: "é", count: 1021)))
    }
}
