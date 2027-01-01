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
        let fields = line.split(separator: "\t", omittingEmptySubsequences: false)
        precondition(fields.count == 2 && ["ai", "web"].contains(fields[0]) && !fields[1].isEmpty,
                     "Invalid row in \(path)")
        return Sample(query: String(fields[1]), ai: fields[0] == "ai")
    }
}

func key(_ sample: Sample) -> String {
    sample.query.lowercased().filter { $0.isLetter || $0.isNumber }
}

let training = try read("Training/search-intent.tsv") + read("Training/context.tsv")
var seen = Set(training.map(key))
precondition(seen.count == training.count, "Repeated training query")
let showErrors = CommandLine.arguments.contains("--errors")
let checkSpelling = CommandLine.arguments.contains("--typos")
let checkTargets = CommandLine.arguments.contains("--check")
var failures = [String]()
var total = 0, errors = 0
let regressionPanels = ["general", "numeric", "mixed", "fragments", "explicit", "long",
                        "holdout", "paired", "context", "conversational", "test", "lookups"]
let extraPaths = CommandLine.arguments.dropFirst().filter { !$0.hasPrefix("--") }
let regressionPaths = regressionPanels.map { "Evaluation/\($0).tsv" }
func benchmark(_ rows: [Sample], name: String, regression: Bool) {
    precondition(!rows.isEmpty)
    var fp = 0, fn = 0, positives = 0
    var byLength = Array(repeating: (correct: 0, total: 0), count: 4)
    for row in rows {
        let prediction = SearchIntent.predict(row.query)
        let words = row.query.split(whereSeparator: \.isWhitespace).count
        let bucket = min(words / 10, byLength.count - 1)
        byLength[bucket].total += 1
        if prediction == row.ai { byLength[bucket].correct += 1 }
        if showErrors && prediction != row.ai {
            print("\(name) expected \(row.ai ? "ai" : "web")\t\(row.query)")
        }
        if prediction { positives += 1 }
        if prediction && !row.ai { fp += 1 }
        if !prediction && row.ai { fn += 1 }
    }

    // Keep the total timing workload bounded on large panels.
    let passes = min(500, max(1, 12_000 / rows.count))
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
    // Batch averages measure throughput. Time separate individual calls to
    // expose slow outliers without adding two clock reads to the hot loop.
    var latency = [UInt64]()
    var result = 0
    for _ in 0..<10 {
        for row in rows {
            let start = DispatchTime.now().uptimeNanoseconds
            let prediction = SearchIntent.predict(row.query)
            latency.append(DispatchTime.now().uptimeNanoseconds - start)
            if prediction { result += 1 }
        }
    }
    precondition(result == 10 * positives)
    latency.sort()
    let p99 = latency[latency.count - 1 - latency.count / 100]
    if latency.last! >= 1_000_000 { failures.append("\(name) individual call at or above 1 ms") }
    let allowedErrors = rows.count / 100
    if fp + fn > allowedErrors {
        failures.append("\(name) below 99% (\(fp + fn) errors, at most \(allowedErrors) allowed)")
    }
    if regression {
        total += rows.count
        errors += fp + fn
    }
    print("\(name)  \(accuracy(rows.count, errors: fp + fn))  web→AI \(fp)  AI→web \(fn)  \(Int(ns.rounded())) ns/query" +
          "  p99 \(p99) ns  max \(latency.last!) ns")
    if !regression {
        let ranges = ["<10", "10–19", "20–29", "30+"]
        for (range, result) in zip(ranges, byLength) where result.total > 0 {
            print("  \(range) words  \(result.correct)/\(result.total) correct")
        }
    }
}

for path in regressionPaths + extraPaths.filter({ !regressionPaths.contains($0) }) {
    let name = URL(fileURLWithPath: path).deletingPathExtension().lastPathComponent
    let rows = try read(path)
    for row in rows {
        guard seen.insert(key(row)).inserted else {
            FileHandle.standardError.write(Data("Repeated query in \(name): \(row.query)\n".utf8))
            exit(1)
        }
    }
    let regression = regressionPaths.contains(path)
    benchmark(rows, name: name, regression: regression)
    if checkSpelling && (!regression || path == "Evaluation/test.tsv") {
        var flips = 0
        let variants = rows.compactMap { row -> Sample? in
            guard let query = misspelled(row.query) else { return nil }
            if SearchIntent.predict(query) != SearchIntent.predict(row.query) { flips += 1 }
            return Sample(query: query, ai: row.ai)
        }
        print("  \(flips) route changes across \(variants.count) edited queries, \(rows.count - variants.count) ineligible")
        if !variants.isEmpty { benchmark(variants, name: name + "-typos", regression: false) }
    }
}

print("regression panels  \(accuracy(total, errors: errors))")

if checkTargets && !failures.isEmpty {
    let message = failures.joined(separator: "\n") + "\nRun with --errors for details.\n"
    FileHandle.standardError.write(Data(message.utf8))
    exit(1)
}

func accuracy(_ count: Int, errors: Int) -> String {
    let correct = count - errors
    let percent = String(format: "%.2f", 100 * Double(correct) / Double(count))
    return "\(correct)/\(count) correct (\(percent)%)"
}
