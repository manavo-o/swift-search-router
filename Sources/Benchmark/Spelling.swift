// Generate one reproducible edit to an English word. Work on the query
// alone, without consulting its label, predictions or the model vocabulary.
func misspelled(_ query: String) -> String? {
    var bytes = Array(query.utf8)
    var words = [Range<Int>]()
    var start = 0
    for i in 0...bytes.count {
        if i < bytes.count, (97...122).contains(bytes[i] | 32) { continue }
        if i - start >= 4, i - start <= 18,
           start == 0 || !(48...57).contains(bytes[start - 1]),
           i == bytes.count || !(48...57).contains(bytes[i]) {
            words.append(start..<i)
        }
        start = i + 1
    }
    guard !words.isEmpty else { return nil }
    var seed = bytes.reduce(UInt64(14695981039346656037)) { ($0 ^ UInt64($1)) &* 1099511628211 }
    func pick(_ n: Int) -> Int {
        seed = seed &* 6364136223846793005 &+ 1442695040888963407
        return Int(seed >> 32) % n
    }
    let word = words[pick(words.count)]
    let index = word.lowerBound + pick(word.count)
    switch pick(4) {
    case 0:
        bytes.remove(at: index)
    case 1:
        bytes.insert(bytes[index], at: index)
    case 2:
        let swaps = word.dropLast().filter { bytes[$0] != bytes[$0 + 1] }
        if swaps.isEmpty { bytes.remove(at: index) }
        else {
            let i = swaps[pick(swaps.count)]
            bytes.swapAt(i, i + 1)
        }
    default:
        for row in ["qwertyuiop", "asdfghjkl", "zxcvbnm"] {
            let keys = Array(row.utf8)
            guard let i = keys.firstIndex(of: bytes[index] | 32) else { continue }
            let left = i > 0 && (i == keys.count - 1 || pick(2) == 0)
            bytes[index] = keys[i + (left ? -1 : 1)] - (bytes[index] < 97 ? 32 : 0)
            break
        }
    }
    return String(decoding: bytes, as: UTF8.self)
}
