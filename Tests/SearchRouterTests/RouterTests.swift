@testable import SearchRouter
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

    func testWebLookups() {
        for query in ["180 lbs in kg", "  14 UTC to CST  ", "8:15 pm PST to EST",
                      "500 mb to gib", "1200 square feet to square meters", "45 mpg to l/100km",
                      "linkedin saved jobs", "senior backend engineer jobs remote rust", "hybrid jobs boston"] {
            XCTAssertTrue(SearchIntent.prefersWeb(query), query)
            XCTAssertFalse(SearchIntent.predict(query), query)
        }
        for query in ["how to code", "how do remote jobs work", "compare hybrid jobs",
                      "remote jobs?", "explain saved jobs", "convert kg to lbs and show the math",
                      "why is 1 mb smaller than 1 mib", "12 kg in total",
                      "ideas for a presentation on finding remote jobs"] {
            XCTAssertFalse(SearchIntent.prefersWeb(query), query)
        }
    }

    func testNumericIntent() {
        for query in ["39 divided by 1.5", "640 + 19", "780 * 15", "23% of 580"] {
            XCTAssertTrue(SearchIntent.predict(query), query)
        }
        for query in ["usb c hub 7 in 1", "sony a6400 body only", "python 3.11.9 release notes"] {
            XCTAssertFalse(SearchIntent.predict(query), query)
        }
    }

    func testImplicitRequestsAndSearches() {
        XCTAssertTrue(SearchIntent.predict("dryer rattling loudly after moving"))
        XCTAssertTrue(SearchIntent.predict("organizing a surprise anniversary dinner"))
        XCTAssertFalse(SearchIntent.predict("trail running shoes womens size 9"))
        XCTAssertFalse(SearchIntent.predict("typing speed test spanish"))
    }

    func testLongSearchesAndRequests() {
        XCTAssertTrue(SearchIntent.predict(
            "my queue keeps dropping jobs after we moved to a newer version of redis how can i narrow down the cause"
        ))
        XCTAssertTrue(SearchIntent.predict(
            "we have an 8 hour train ride with a toddler how can we keep her entertained without using a phone"
        ))
        XCTAssertFalse(SearchIntent.predict(
            "where can i get the official installation manual for my mitsubishi wall mounted heater model msz gl12na"
        ))
        XCTAssertFalse(SearchIntent.predict(
            "does the public library in Portland have any branches open after 8 pm on Wednesdays"
        ))
    }

    private func features(_ query: String) -> [UInt64] {
        var keys = [UInt64]()
        SearchIntent.features(query) { keys.append($0) }
        return keys
    }

    func testSpellingRecovery() {
        for typo in ["exlpain", "expain", "explainn", "exolain", "xplain"] {
            XCTAssertEqual(features(typo + " gravity"), features("explain gravity"), typo)
            XCTAssertTrue(SearchIntent.predict(typo + " gravity"), typo)
        }
        XCTAssertEqual(features("WEAHTER today"), features("weather today"))
        XCTAssertEqual(features("café opennig hours"), features("café opening hours"))
        XCTAssertEqual(features("caluclate 20% of 180"), features("calculate 20% of 180"))
        XCTAssertFalse(SearchIntent.predict("downlaod python"))
        XCTAssertNotEqual(features("mdoel123 model"), features("model123 model"))
        XCTAssertNotEqual(features("ebook"), features("book"))
    }

    func testContextDecision() {
        XCTAssertTrue(SearchIntent.classify(base: 50, context: 0, long: true))
        XCTAssertFalse(SearchIntent.classify(base: 0, context: 20, long: true))
        XCTAssertFalse(SearchIntent.classify(base: 0, context: 39, long: true))
        XCTAssertTrue(SearchIntent.classify(base: 0, context: 40, long: true))
        XCTAssertTrue(SearchIntent.classify(base: 50, context: -19, long: true))
        XCTAssertFalse(SearchIntent.classify(base: 50, context: -20, long: true))
        XCTAssertTrue(SearchIntent.classify(base: 50, context: -300, long: false))
        XCTAssertFalse(SearchIntent.classify(base: 50, context: -300, long: true))
        XCTAssertTrue(SearchIntent.classify(base: 0, context: 300, long: true))
    }

    func testOpeningWordWeight() {
        let query = "explain the difference between a ferry and a water taxi"
        let word = SearchIntent.wordID("explain") & SearchIntent.featureMask
        let later = SearchIntent.wordID("ferry") & SearchIntent.featureMask
        var context = [UInt64]()
        SearchIntent.features(query, context: true) { context.append($0) }
        XCTAssertEqual(context.filter { $0 == word }.count, 2)
        XCTAssertEqual(context.filter { $0 == SearchIntent.longID(word) }.count, 2)
        XCTAssertEqual(context.filter { $0 == later }.count, 1)
        XCTAssertEqual(features(query).filter { $0 == word }.count, 1)
    }

    func testFeatureNormalization() {
        XCTAssertEqual(features("price €25"), features("price 25"))
        XCTAssertEqual(features("x😇y"), features("x-y"))
        XCTAssertEqual(features("a÷b"), features("a/b"))
        XCTAssertEqual(features("RUNNING slowly 27"), features("running—slowly 8"))
        XCTAssertEqual(features("it’s 20–30 minutes"), features("it's 20-30 minutes"))
        XCTAssertEqual(features("one two three four five six seven eight nine ten"),
                       features("  one two three four five   six seven eight nine\tten "))
        XCTAssertTrue(features("one two three four five six seven eight nine ten")
            .contains(SearchIntent.longID(SearchIntent.intercept)))
        XCTAssertFalse(features("one two three four five six seven eight nine")
            .contains(SearchIntent.longID(SearchIntent.intercept)))
        XCTAssertEqual(features("S01E06 - 1984"), features("s01e06 — 2025"))
        XCTAssertEqual(features("1600 + 2400"), features("3500 + 4700"))
        XCTAssertNotEqual(features("summer 2030"), features("summer 3000"))
        XCTAssertNotEqual(features("iphone 14"), features("iphone 2024"))
        XCTAssertNotEqual(features("mac m3"), features("mac m4"))
        XCTAssertNotEqual(features("café"), features("caf"))
        XCTAssertEqual(features("Café 22"), features("café 75"))
        XCTAssertNotEqual(features("12 + 5"), features("12 5"))
    }

    func testPackedScores() {
        // The high 40 bits hold the fingerprint, independent of the two scores.
        let entry: UInt64 = 0xffff_ffff_ff80_07ff
        XCTAssertEqual(SearchIntent.unpack(entry, long: false), 2047)
        XCTAssertEqual(SearchIntent.unpack(entry, long: true), -2048)
        XCTAssertEqual(SearchIntent.unpack(0x7f_ffff, long: false), -1)
        XCTAssertEqual(SearchIntent.unpack(0x7f_ffff, long: true), 2047)
    }

    func testByteLimit() {
        let boundary = "explain monads" + String(repeating: " ", count: 2034)
        XCTAssertEqual(boundary.utf8.count, 2048)
        XCTAssertTrue(SearchIntent.predict(boundary))
        XCTAssertFalse(SearchIntent.predict(boundary + " "))
        XCTAssertFalse(SearchIntent.predict("explain " + String(repeating: "é", count: 1021)))
        XCTAssertFalse(SearchIntent.predict(String(repeating: "😇", count: 512)))
    }
}
