public enum SearchIntent {
    // FNV-1a over lowercase token bytes.
    private static let seed: UInt64 = 14695981039346656037
    private static let prime: UInt64 = 1099511628211

    static func wordID(_ word: Substring) -> UInt64 {
        word.utf8.reduce(seed) { ($0 ^ UInt64($1)) &* prime }
    }

    static func initialID(_ word: UInt64) -> UInt64 { word ^ 1 }

    // The trainer chooses a multiplier per bucket that gives every known
    // feature a unique slot. Unknown features still need a fingerprint check.
    static func address(_ key: UInt64) -> UInt64 {
        (key & 0xffff_ffff_ffff) &* 0x9e3779b97f4a7c15
    }

    static func bucket(_ hash: UInt64, count: Int) -> Int {
        Int(hash >> 32) & (count - 1)
    }

    static func slot(_ hash: UInt64, multiplier: UInt16, count: Int) -> Int {
        Int((hash &* UInt64(multiplier)) >> 48) & (count - 1)
    }

    // Both passes see the same word boundaries. Keep the ASCII path allocation-free.
    @inline(__always)
    private static func words(_ query: String, visit: (UInt64, Int, Bool) -> Void) {
        var input = query
        let ascii = input.withUTF8 { bytes in
            guard bytes.allSatisfy({ $0 < 128 }) else { return false }
            var hash = seed, digits = 0, letters = false
            for byte in bytes {
                let lower = byte | 32
                if (UInt8(ascii: "a")...UInt8(ascii: "z")).contains(lower) {
                    letters = true
                    hash = (hash ^ UInt64(lower)) &* prime
                } else if (UInt8(ascii: "0")...UInt8(ascii: "9")).contains(byte) {
                    digits += 1
                    hash = (hash ^ UInt64(byte)) &* prime
                } else if hash != seed {
                    visit(hash, digits, letters)
                    hash = seed
                    digits = 0
                    letters = false
                }
            }
            if hash != seed { visit(hash, digits, letters) }
            return true
        }
        if !ascii {
            for word in query.lowercased().split(whereSeparator: { !$0.isLetter && !$0.isNumber }) {
                var digits = 0, letters = false
                for ch in word {
                    if ch.isNumber { digits += 1 } else { letters = true }
                }
                visit(wordID(word), digits, letters)
            }
        }
    }

    // Return whether the query needs the numeric correction.
    static func features(_ query: String, emit: (UInt64) -> Void) -> Bool {
        var count = 0, previous: UInt64 = 0
        var number = false
        words(query) { word, digits, _ in
            if digits > 0 { number = true }
            if count == 0 { emit(initialID(word)) }
            else {
                let pair = (previous &* 0x9e3779b97f4a7c15) ^ word
                emit(pair)
                if count == 1 { emit(pair ^ 2) }
            }
            emit(word)
            previous = word
            count += 1
        }
        guard count > 0 else { return false }
        emit(previous ^ 3)
        emit(4) // intercept
        if number { emit(5) }
        if query.utf8.last == UInt8(ascii: "?") { emit(count == 1 ? 6 : 7) }
        if count >= 8 { emit(8) }
        if count >= 12 { emit(9) }
        emit(UInt64(10 + min(count, 9)))
        return number
    }

    static func numericID(_ word: UInt64) -> UInt64 { word ^ 8 }

    // Share context across values ("after 3 hours", "after 12 hours").
    // Keep four-digit values and mixed identifiers like M3 distinct.
    static func numericFeatures(_ query: String, emit: (UInt64) -> Void) {
        var count = 0, numbers = 0, mixed = 0
        var previous: UInt64 = 0, previousWasNumber = false
        words(query) { hash, digits, letters in
            let standalone = digits > 0 && !letters
            let word = standalone ? (digits == 4 ? 0x200 : 0x100) : hash
            if digits > 0 { numbers += 1 }
            if digits > 0 && letters { mixed += 1 }
            if count == 0 { emit(word ^ 4) }
            if standalone {
                emit(word)
                if count > 0 { emit(previous ^ 16) }
            } else if previousWasNumber {
                emit(word ^ 32)
            }
            emit(numericID(word))
            previous = word
            previousWasNumber = standalone
            count += 1
        }
        emit(30) // Numeric intercept
        if mixed > 0 { emit(20) }
        if mixed > 1 { emit(21) }
        if numbers > 1 { emit(22) }
        if numbers > 1 && count >= 8 { emit(23) }
        if count >= 8 { emit(24) }
        if count <= 4 { emit(25) }
    }

    #if !TRAINING
    private static func weight(_ key: UInt64) -> Int {
        let hash = address(key)
        let multiplier = multipliers[bucket(hash, count: multipliers.count)]
        let entry = weights[slot(hash, multiplier: multiplier, count: weights.count)]
        guard entry >> 16 == key & 0xffff_ffff_ffff else { return 0 }
        return Int(Int16(truncatingIfNeeded: entry))
    }

    /// Returns true for a likely AI request. Pass only searches already cleared for routing.
    public static func predict(_ query: String) -> Bool {
        guard query.utf8.count <= 2048 else { return false }
        var score = 0
        let hasNumber = features(query) { score += weight($0) }
        if hasNumber { numericFeatures(query) { score += weight($0) } }
        // Require a positive margin before sending a search to AI.
        return score >= 10
    }
    #endif
}
