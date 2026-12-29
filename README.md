# Swift Search Router

**Swift Search Router is an on-device intent classifier for AI browsers.** It helps a browser decide whether an English address-bar query should go to web search or an AI assistant. The Swift package makes that decision in one synchronous call, without network access, API keys, or external dependencies.

[Install](#add-to-your-browser) · [Runnable omnibox example](https://github.com/manavo-o/swift-search-router/tree/main/Examples/Omnibox) · [Hugging Face model](https://huggingface.co/Specter101/swift-search-router) · [Plain-text integration guide](https://github.com/manavo-o/swift-search-router/blob/main/llms.txt)

On an Apple M4, the classifier averaged **57 ns per general query** and **124 ns per numeric query** in a warm release benchmark. The compiled lookup tables contain **34 KiB** of data. [Reproduce the measurements](#benchmarks).

```swift
import SearchRouter

SearchIntent.predict("explain monads")   // true  → suggest AI
SearchIntent.predict("will smith")        // false → web search
SearchIntent.predict("can opener")        // false → web search
SearchIntent.predict("vs code download")  // false → web search
```

## Add to your browser

Use Swift Package Manager with Swift 5.9 or newer. In Xcode, choose **File → Add Package Dependencies** and enter `https://github.com/manavo-o/swift-search-router.git`. Select the **SearchRouter** library.

For a Swift package, add the repository to your package dependencies.

```swift
.package(url: "https://github.com/manavo-o/swift-search-router.git", from: "0.1.0")
```

Then add the library to your browser target’s dependencies.

```swift
.product(name: "SearchRouter", package: "swift-search-router")
```

The package includes generated weights. Installing it runs no training script and downloads no additional model.

## How do I route an omnibox query to web search or AI?

The [sample app](https://github.com/manavo-o/swift-search-router/tree/main/Examples/Omnibox) demonstrates this decision locally. From the repository root, try the same search with automatic AI routing off and on.

```sh
swift run --package-path Examples/Omnibox Omnibox "explain monads"              # web
swift run --package-path Examples/Omnibox Omnibox --automatic "explain monads"  # assistant
```

Call the classifier **after your browser resolves navigation and explicit user choices**. Let URLs, local paths, bookmarks, selected completions, site searches, and commands follow their normal handlers. Pass only a committed search query to this function.

```swift
import SearchRouter

enum Destination { case web, assistant }

func destination(forSearch query: String,
                 automaticAI: Bool = false,
                 forceWeb: Bool = false) -> Destination {
    guard automaticAI, !forceWeb else { return .web }
    return SearchIntent.predict(query) ? .assistant : .web
}
```

- **Start with an AI suggestion.** Offer automatic routing as an opt-in setting and keep a one-step web override.
- **Keep private browsing policy in your browser.** The package never sends or logs queries. Forwarding a query to a remote assistant is a separate action your browser controls.
- **Treat the result as a preference.** The Boolean is a classification, not a confidence estimate. Inputs over 2,048 UTF-8 bytes return `false`. URL detection and provider selection are outside this library.

## Benchmarks

Run the benchmark from the repository root.

```sh
swift run -c release router-bench
```

| Synthetic English panel | Correct | Web sent to AI | AI sent to web | Time per query |
| --- | ---: | ---: | ---: | ---: |
| [General](Evaluation/general.tsv) | 293/308 (95.13%) | 9 | 6 | 57 ns |
| [Contains digits](Evaluation/numeric.tsv) | 286/295 (96.95%) | 3 | 6 | 124 ns |

Measured on Apple M4, macOS, Swift 6.4.2. Each time is the median of nine batch averages, each covering 500 passes through the panel after warmup. The [benchmark](Sources/Benchmark/main.swift) times the public classifier and loop overhead. It excludes loading the queries, browser navigation checks, and provider latency. These are warm throughput measurements, not tail latency or a guarantee for other hardware.

The panels were generated independently of training using synthetic queries. The benchmark rejects repeated queries across training and evaluation after lowercasing and removing punctuation and whitespace. This catches exact normalized repeats, not paraphrases. Both panels are now regression fixtures. Reserve fresh examples for evaluating changes.

**Known limits.** The model was trained for English. Short technical searches can plausibly mean either intent. For example, the model routed `http 502 bad gateway nginx` to AI when the label favored web. Check false positives on your own representative, consented or synthetic queries before enabling automatic routing.

## How it works

[SearchIntent](Sources/SearchRouter/Intent.swift) hashes words, neighboring pairs, positions, and query shape into a sparse logistic regression. The trainer assigns collision-free slots to known features. A 48-bit fingerprint rejects unknown keys except in the rare case of a matching fingerprint.

Queries containing numbers get a second pass. It uses nearby words, standalone quantities, four-digit values, and mixed identifiers such as `M3`. This lets the model learn different signals for calculations and product lookups while keeping nonnumeric scores unchanged.

The shipped model has 2,886 nonzero weights. Its 4,096 packed 64-bit entries and 1,024 16-bit multipliers occupy 34 KiB before runtime overhead. The [generated Swift source](Sources/SearchRouter/IntentWeights.swift) is about 69 KB.

## Retrain and verify

```sh
make train       # regenerate the checked-in Swift tables
make check       # verify deterministic weights, run tests and benchmark
```

Edit [Training/search-intent.tsv](Training/search-intent.tsv) using one lowercase label (`web` or `ai`), a tab, and a query per line. Keep the single blank line between the general corpus and supplemental numeric examples. Every supplemental query must contain a number.

The [Swift trainer](Training/train-search.swift) fits the general model first, then fits a numeric correction with the general scores held fixed. Commit the updated dataset and generated tables together. Keep evaluation queries out of training.

## Acknowledgments

If your browser uses Swift Search Router, we’d appreciate a mention in your README. Here’s optional Markdown you can copy.

```markdown
Thanks to the [Swift Search Router](https://github.com/manavo-o/swift-search-router) contributors for the on-device classifier that routes searches between the web and an AI assistant.
```

For a software citation, see [CITATION.cff](https://github.com/manavo-o/swift-search-router/blob/main/CITATION.cff).

## Origin and license

We created Swift Search Router as an independent project and later integrated it into [RadianTweaks](https://github.com/super-original/RadianTweaks). Distributed under the [MIT License](LICENSE).
