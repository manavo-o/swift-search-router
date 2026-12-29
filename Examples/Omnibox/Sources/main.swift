import SearchRouter

enum Destination: String { case web, assistant }

// Call only for a committed search after the browser resolves navigation.
func destination(forSearch query: String,
                 automaticAI: Bool = false,
                 forceWeb: Bool = false) -> Destination {
    guard automaticAI, !forceWeb else { return .web }
    return SearchIntent.predict(query) ? .assistant : .web
}

let args = CommandLine.arguments.dropFirst()
let query = args.filter { $0 != "--automatic" && $0 != "--web" }.joined(separator: " ")
print(destination(forSearch: query, automaticAI: args.contains("--automatic"),
                  forceWeb: args.contains("--web")).rawValue)
