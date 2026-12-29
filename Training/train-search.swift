import Foundation

// Build a sparse logistic regression model from synthetic examples. Never read browser data.
@main struct TrainSearch {
    static func main() throws {
        let lines = try String(contentsOfFile: CommandLine.arguments[1], encoding: .utf8)

        // Pool evidence for sparse vocabulary. Expand the shared weights back
        // into the table at export so inference needs no vocabulary lookup.
        var groups = [UInt64: UInt64]()
        func pool(_ words: String, initial: Bool = false, numeric: Bool = false) {
            func feature(_ word: Substring) -> UInt64 {
                let token = SearchIntent.wordID(word)
                if numeric { return SearchIntent.numericID(token) }
                return initial ? SearchIntent.initialID(token) : token
            }
            let tokens = words.split(whereSeparator: \.isWhitespace)
            // A separate training-only feature lets each token learn a
            // correction to its group weight. Only their sum is exported.
            let group = feature(tokens[0]) ^ (1 << 63)
            for word in tokens {
                precondition(groups.updateValue(group, forKey: feature(word)) == nil)
            }
        }
        pool("""
            write draft compose eli5 tldr explainlikeimfive rewrite rephrase paraphrase proofread
            shorten summarize summarise simplify translate generate brainstorm outline suggest
            recommend craft design create invent describe teach explain elaborate illustrate clarify
            debug troubleshoot diagnose solve derive calculate analyze analyse evaluate critique
            review optimize refactor implement simulate
            """, initial: true)
        pool("could would should", initial: true)
        pool("vs versus")
        pool("""
            tradeoffs tradeoff advantages disadvantages benefits drawbacks implications consequences
            causes alternatives
            """)
        pool("explained explanation intuition reasoning")
        pool("""
            download downloads login signin signup homepage website docs documentation manual
            manuals pdf wiki wikipedia reddit youtube github stackoverflow imdb tickets coupon
            coupons promo discount ebay amazon walmart
            """)
        pool("""
            lyrics chords ukulele tab tabs trailer netflix streaming movie film cast episode
            soundtrack song album vinyl mp3 karaoke remix
            """)
        pool("nearby nearest closest hours directions address zipcode")
        pool("""
            weather forecast temperature scores standings schedule stock price prices rates news
            headlines today tonight tomorrow current latest live
            """)
        pool("crashing freezes hangs stuck randomly fails failing broken stopped keeps unable")
        pool("i im ive my me mine we our us")
        pool("you your yours")
        pool("would could should might")
        pool("always sometimes often usually really actually suddenly")
        pool("""
            itinerary routine roadmap checklist ideas suggestions prompts tips strategies advice
            recommendations
            """)
        pool("poem haiku sonnet limerick joke story essay paragraph speech toast slogan tagline caption")
        pool("rewrite paraphrase summarize summarise reword rephrase shorten simplify proofread")
        pool("""
            won isn aren shouldn wouldn couldn didn don doesn wont isnt arent wouldnt shouldnt
            couldnt didnt dont doesnt
            """)
        pool("not never without instead")
        pool("buy sale purchase rental rentals shipping refurbished deals cheap cheapest outlet store shop")
        pool("official support contact helpdesk customer phone hotline number tracking tracker")
        pool("""
            release date dates calendar deadline holidays results rankings population age height net
            worth capital
            """)
        pool("map maps location locations downtown airport parking menu reservation reservations delivery")
        pool("meaning definition synonym synonyms pronunciation spelling dictionary etymology origin")
        pool("""
            tutorial cheatsheet reference guide instructions specification specifications specs
            requirements compatibility
            """)
        pool("video videos podcast episodes playlist songs stream concerts concert channel season")
        pool("reviews ratings rating forum forums discussion threads")
        pool("difference differences comparison compare contrast")
        pool("page link portal directory lookup site archive database locator catalog listings find search")
        pool("where when who whose", initial: true)
        pool("monday tuesday wednesday thursday friday saturday sunday weekend morning evening afternoon")
        pool("january february march april may june july august september october november december")
        pool("""
            shops stores hotels hotel apartments flights restaurants restaurant cafe cafes clinic
            pharmacy dentist grocery groceries bakery gym library
            """)
        pool("open closed closes opens opening closing availability available")
        pool("debug troubleshoot diagnose optimize refactor fix repair resolve prevent avoid handle")
        pool("""
            email message reply apology invite invitation letter bio resume cover note thank
            congratulations birthday wedding farewell
            """)
        pool("better best worse worst pros cons between")
        pool("explain describe teach illustrate clarify demystify explainlikeimfive eli5 tldr")
        pool("""
            design create build invent craft generate suggest brainstorm recommend propose plan
            draft compose write
            """)
        pool("""
            convince persuade respond negotiate politely gently friendly professional funny creative
            catchy concise shorter formal casual tone
            """)
        pool("failure issue error problem bug crash errors slow leaking flickering overheating disconnecting")
        pool("from by at in on near around")
        pool("how why what whats", initial: true)
        pool("i im ive my we our", initial: true)

        // In a numeric query, pool reasoning and lookup signals separately.
        pool("if assuming given suppose when whether enough worth should would could", numeric: true)
        pool("per each every total remaining left average rate percent interest split ratio times", numeric: true)
        pool("calculate compute estimate solve evaluate compare convert explain plan write generate", numeric: true)
        pool("hours hour minutes minute seconds days weeks months years miles meters grams watts", numeric: true)
        pool("price prices under cost buy sale deals reviews specs discount coupon near nearby", numeric: true)
        pool("model series version generation edition season episode release update download manual", numeric: true)
        pool("error fails crashes failing stuck exits broken after keeps stopped", numeric: true)

        // A blank line separates general training from numeric calibration.
        // Keep the base weights fixed so extra number-heavy examples cannot
        // change decisions on queries without numbers.
        let sections = lines.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n\n")
        precondition(sections.count <= 2, "Use one blank line before numeric calibration rows")
        var samples = [Sample]()
        var numeric = [(String, Double, [UInt64])]()
        for (part, section) in sections.enumerated() {
            for line in section.split(separator: "\n") {
                let fields = line.split(separator: "\t")
                precondition(fields.count == 2 && ["ai", "web"].contains(fields[0]))
                let q = String(fields[1])
                let label = fields[0] == "ai" ? 1.0 : 0.0
                var keys = [UInt64]()
                let hasNumber = SearchIntent.features(q) { keys.append($0) }
                if part == 0 { samples.append((keys, label, 0)) }
                else { precondition(hasNumber, "Numeric calibration requires a number in \(q)") }
                if hasNumber { numeric.append((q, label, keys)) }
            }
        }
        var model = fit(samples, groups: groups)
        let calibration = numeric.map { q, label, base -> Sample in
            var keys = [UInt64]()
            SearchIntent.numericFeatures(q) { keys.append($0) }
            let score = base.reduce(0) { $0 + Int(model[$1, default: 0]) }
            return (keys, label, Double(score) / 100)
        }
        model.merge(fit(calibration, groups: groups)) { _, _ in fatalError("Feature collision") }
        // Pack a 48-bit feature fingerprint and a signed weight in hundredths of a logit.
        let entries = model.keys.sorted().map { $0 << 16 | UInt64(UInt16(bitPattern: model[$0]!)) }
        precondition(Set(entries.map { $0 >> 16 }).count == entries.count)
        var capacity = 4
        while capacity * 4 < entries.count * 5 { capacity *= 2 }
        while capacity <= 65536 {
            if let (multipliers, table) = place(entries, capacity: capacity) {
                for entry in entries {
                    let hash = SearchIntent.address(entry >> 16)
                    let m = multipliers[SearchIntent.bucket(hash, count: multipliers.count)]
                    precondition(table[SearchIntent.slot(hash, multiplier: m, count: capacity)] == entry)
                }
                print("extension SearchIntent {")
                print("static let multipliers: [UInt16] = \(multipliers)")
                print("static let weights: [UInt64] = [")
                for entry in table { print("\(entry),") }
                print("] }")
                return
            }
            capacity *= 2
        }
        fatalError("Search model exceeds the 16-bit slot index")
    }

    typealias Sample = (keys: [UInt64], label: Double, offset: Double)

    static func fit(_ data: [Sample], groups: [UInt64: UInt64]) -> [UInt64: Int16] {
        var counts = [UInt64: Int]()
        let samples = data.map { keys, label, offset -> Sample in
            let features = keys + keys.compactMap { groups[$0] }
            for key in features { counts[key, default: 0] += 1 }
            return (features, label, offset)
        }
        // Index recurring features once. Scale each update by feature frequency so
        // common terms and the intercept stay stable as the corpus grows.
        let keys = counts.keys.filter { counts[$0]! >= 2 }.sorted()
        let index = Dictionary(uniqueKeysWithValues: keys.enumerated().map { ($1, $0) })
        let rows = samples.map { (features, label, offset) in (features.compactMap { index[$0] }, label, offset) }
        let steps = keys.map { 0.5 / (Double(counts[$0]!) + 1) }
        var weights = [Double](repeating: 0, count: keys.count)
        for _ in 0..<160 {
            var gradient = weights.map { -0.4 * $0 }
            for (indices, label, offset) in rows {
                let score = indices.reduce(offset) { $0 + weights[$1] }
                let error = label - 1 / (1 + exp(-score))
                for i in indices { gradient[i] += error }
            }
            for i in keys.indices { weights[i] += steps[i] * gradient[i] }
        }
        // Drop weak coefficients before sizing the table.
        let vocabulary = Set(keys).subtracting(groups.values).union(groups.keys).sorted()
        return Dictionary(uniqueKeysWithValues: vocabulary.compactMap { key -> (UInt64, Int16)? in
            let shared = groups[key].flatMap { index[$0] }.map { weights[$0] } ?? 0
            let weight = shared + (index[key].map { weights[$0] } ?? 0)
            let quantized = Int16((weight * 100).rounded())
            guard abs(quantized) >= 28 else { return nil }
            return (key, quantized)
        })
    }

    // Place larger buckets first while most slots are still free. If a
    // bucket cannot be placed, retry the whole table at the next size.
    static func place(_ entries: [UInt64], capacity: Int) -> ([UInt16], [UInt64])? {
        var table = [UInt64](repeating: 0, count: capacity)
        var multipliers = [UInt16](repeating: 0, count: capacity / 4)
        let buckets = Dictionary(grouping: entries) {
            SearchIntent.bucket(SearchIntent.address($0 >> 16), count: multipliers.count)
        }
        let ordered = buckets.sorted {
            if $0.value.count == $1.value.count { return $0.key < $1.key }
            return $0.value.count > $1.value.count
        }
        for (bucket, values) in ordered {
            let hashes = values.map { SearchIntent.address($0 >> 16) }
            for m in stride(from: UInt16(1), through: UInt16.max, by: 2) {
                let slots = hashes.map { SearchIntent.slot($0, multiplier: m, count: capacity) }
                guard slots.allSatisfy({ table[$0] == 0 }), Set(slots).count == slots.count else { continue }
                multipliers[bucket] = m
                for (slot, value) in zip(slots, values) { table[slot] = value }
                break
            }
            guard multipliers[bucket] != 0 else { return nil }
        }
        return (multipliers, table)
    }
}
