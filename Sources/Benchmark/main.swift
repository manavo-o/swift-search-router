import Dispatch
import Foundation
import SearchRouter

struct Sample {
    let query: String
    let ai: Bool
}

func read(_ path: String) throws -> [Sample] {
    let file = try String(contentsOfFile: path, encoding: .utf8)
    return file.split(separator: "\n").map { line in
        let fields = line.split(separator: "\t")
        precondition(fields.count == 2 && ["ai", "web"].contains(fields[0]), "Invalid row in \(path)")
        return Sample(query: String(fields[1]), ai: fields[0] == "ai")
    }
}

func key(_ sample: Sample) -> String {
    sample.query.lowercased().filter { $0.isLetter || $0.isNumber }
}

var seen = Set(try read("Training/search-intent.tsv").map(key))
for name in ["general", "numeric"] {
    let rows = try read("Evaluation/\(name).tsv")
    precondition(!rows.isEmpty)
    var fp = 0, fn = 0, positives = 0
    for row in rows {
        precondition(seen.insert(key(row)).inserted, "Repeated query in \(name)")
        let prediction = SearchIntent.predict(row.query)
        if prediction { positives += 1 }
        if prediction && !row.ai { fp += 1 }
        if !prediction && row.ai { fn += 1 }
    }

    let passes = 500
    var times: [Double] = []
    for _ in 0..<9 {
        var result = 0
        let start = DispatchTime.now().uptimeNanoseconds
        for _ in 0..<passes {
            for row in rows where SearchIntent.predict(row.query) { result += 1 }
        }
        let elapsed = DispatchTime.now().uptimeNanoseconds - start
        precondition(result == passes * positives)
        times.append(Double(elapsed) / Double(rows.count * passes))
    }
    let ns = times.sorted()[4]
    print("\(name)  \(rows.count - fp - fn)/\(rows.count) correct  web→AI \(fp)  AI→web \(fn)  \(Int(ns.rounded())) ns/query")
}
