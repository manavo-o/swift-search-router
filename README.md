# Swift Search Router

**Swift Search Router is an on-device intent classifier for AI browsers.** It helps a browser decide whether an English address-bar query should go to web search or an AI assistant. The Swift package makes that decision in one synchronous call, without network access, API keys, or external dependencies.

[Install](#add-to-your-browser) · [Runnable omnibox example](https://github.com/manavo-o/swift-search-router/tree/main/Examples/Omnibox) · [Hugging Face model](https://huggingface.co/Specter101/swift-search-router) · [Plain-text integration guide](https://github.com/manavo-o/swift-search-router/blob/main/llms.txt)

The model ships with **405.7 KiB** of lookup tables. [Benchmarks](#benchmarks) cover accuracy on synthetic English searches and throughput on Apple M4.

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
.package(url: "https://github.com/manavo-o/swift-search-router.git", from: "0.2.1")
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
- **Treat the result as a preference.** The Boolean supplies a classification without a confidence estimate. Inputs over 2,048 UTF-8 bytes return `false`. URL detection and provider selection are outside this library.

## Benchmarks

**Independent evaluation.** Five Gemini 4 Helium agents produced [2,498 held-out searches](Evaluation/helium.tsv) across technology, travel, public services, education and everyday life. Their instructions excluded project files, earlier examples, model outputs and the other batches. These searches have a median length of 20 words, ranging from 6 to 44. The labels are the authors’ intended routes. They may differ from a particular user's preference. See the [protocol and results](Evaluation/README.md) for the batch sizes, exclusions and spelling test.

The current model routed **2,385/2,498 (95.48%)** correctly both as written and with one extra spelling error per query. The edit changed two predictions, fixing one error and introducing one. The first frozen context model scored 95.08% on the searches as written. The current result is a repeat measurement after further development on separate data. **The 99% accuracy target remains unmet.** `make check-holdout` reports this failure.

**Five-fold cross-validation.** The router classified 9,677/10,424 training examples correctly (92.83%), including 3,789/3,968 with at least ten words (95.49%). A stable hash assigns each training query to a fold. All fits exclude that fold when estimating coefficients. This diagnostic measures classification on the supplied training text with spelling recovery disabled, since the training executable contains no generated vocabulary. We used cross-validation and separate development examples to select the model.

### Development history

Eleven earlier panels now serve as regression tests. Their mistakes informed changes to the vocabulary, training examples and model settings. Version 0.2.1 retained all 3,686 earlier cases. It also scored 24/24 on a new [focused regression panel](Evaluation/lookups.tsv) covering conversions, job listings and related questions. Version 0.2.0 scored 13/24 on the same panel. These targeted examples are separate from the independent test. The table records what earlier candidates achieved **before reviewing each panel’s errors**.

| Panel | Earlier result | Author |
| --- | ---: | --- |
| [Long](Evaluation/long.tsv) | 386/399 (96.74%) | Gemini 4 Helium |
| [Former holdout](Evaluation/holdout.tsv) | 491/500 (98.20%) | Gemini 4 Helium |
| [Context](Evaluation/context.tsv) | 391/400 (97.75%) | Gemini 4 Helium |
| [Paired topics](Evaluation/paired.tsv) | 95/100 (95.00%) | Coding assistant |
| [Conversational](Evaluation/conversational.tsv) | 119/120 (99.17%) | Coding assistant |

The previous [100-query test](Evaluation/test.tsv) scored 100/100 when it was first run. The same coding assistant that developed the model wrote those examples. That panel is now part of the regression suite. The context panel reached 393/400 after work on the paired topics and before we inspected its errors. The paired panel asks for different destinations on the same topic. The conversational panel includes 60 examples per class. Helium also generated some training data, so similar phrasing can occur across files. The [benchmark](Sources/Benchmark/main.swift) rejects repeated queries across training and the supplied panels after removing case, whitespace and punctuation differences. It cannot detect all paraphrases.

### Release measurements

| Panel | Correct | Time/query | p99 | Max |
| --- | ---: | ---: | ---: | ---: |
| [General](Evaluation/general.tsv) | 308/308 | 2,213 ns | 8,500 ns | 37,791 ns |
| [Numeric](Evaluation/numeric.tsv) | 295/295 | 2,552 ns | 8,584 ns | 10,792 ns |
| [Mixed](Evaluation/mixed.tsv) | 396/396 | 1,776 ns | 7,500 ns | 23,125 ns |
| [Fragments](Evaluation/fragments.tsv) | 484/484 | 1,989 ns | 8,292 ns | 11,041 ns |
| [Explicit](Evaluation/explicit.tsv) | 584/584 | 2,652 ns | 12,792 ns | 17,042 ns |
| [Long](Evaluation/long.tsv) | 399/399 | 4,075 ns | 17,542 ns | 32,167 ns |
| [Former holdout](Evaluation/holdout.tsv) | 500/500 | 4,074 ns | 16,625 ns | 31,417 ns |
| [Paired](Evaluation/paired.tsv) | 100/100 | 1,605 ns | 5,333 ns | 11,208 ns |
| [Context](Evaluation/context.tsv) | 400/400 | 4,490 ns | 16,250 ns | 28,500 ns |
| [Conversational](Evaluation/conversational.tsv) | 120/120 | 1,519 ns | 7,917 ns | 9,666 ns |
| [Earlier test](Evaluation/test.tsv) | 100/100 | 1,789 ns | 7,708 ns | 9,000 ns |
| [Earlier test + typo](Evaluation/test.tsv) | 100/100 | 3,152 ns | 10,167 ns | 13,167 ns |
| [Focused lookups](Evaluation/lookups.tsv) | 24/24 | 1,741 ns | 4,333 ns | 5,375 ns |
| [Luna development](Evaluation/luna.tsv) | 1,298/1,304 | 3,843 ns | 12,833 ns | 33,584 ns |
| [Luna development + typo](Evaluation/luna.tsv) | 1,298/1,304 | 5,870 ns | 15,292 ns | 79,583 ns |
| [Independent Helium](Evaluation/helium.tsv) | 2,385/2,498 | 7,489 ns | 24,625 ns | 61,416 ns |
| [Independent Helium + typo](Evaluation/helium.tsv) | 2,385/2,498 | 9,683 ns | 29,750 ns | 124,625 ns |

Measurements cover synchronous classification on Apple M4, macOS, Swift 6.4.2. They exclude providers and network time. Each reported time per query is the median of nine warm batch averages. Each batch makes up to 500 passes, targeting 12,000 calls per panel. The p99 and maximum come from ten separately timed calls per query, including clock overhead. These measurements cannot guarantee a deadline on every device.

## How it works

Version 0.2.1 incorporates the web lookup rules from RadianTweaks into `SearchIntent.predict`. The learned weights are unchanged. For short queries the router keeps bare conversions such as `180 lbs in kg` and job listings such as `remote payroll jobs` on the web. The job rule looks for `jobs` with `remote`, `hybrid` or `saved` in at most seven words. It skips question marks and common question or instruction openers. These heuristics can miss unfamiliar units or misread terse requests. The calling browser still handles navigation, commands and manual choices.

[SearchIntent](Sources/SearchRouter/Intent.swift) uses sparse logistic regression with hashed words, adjacent pairs, word positions and query shape. General features get a learned adjustment on queries with at least ten whitespace-separated words. The tokenizer distinguishes likely years from quantities, retains mixed identifiers such as `M3` and also scores their digit-masked forms. Numeric features capture nearby words and arithmetic operators.

The [trainer](Training/train-search.swift) first fits the general model on [the base corpus](Training/search-intent.tsv). It fits a second model on the base corpus plus [additional examples](Training/context.tsv) to capture how a long query frames a task. The context model gives the additional examples 1.6 times the training weight. It uses extra word and phrase groups, word position and capitalization. For long queries it counts the opening word twice, since that word often specifies the task. We blend two fits at export. The fit using recurring features contributes 75%. The remaining 25% comes from a fit that also accounts for features seen only once. The trainer drops those rare features at export unless they belong to a vocabulary group.

The router uses the context score for a long request if that score is at least 0.30 logit units from the cutoff. Shorter queries and close calls use the general model. The two scores share a slot lookup per feature. The trainer verifies the mapping and the signed 12-bit base scores before export.

For unknown ASCII words the router tries one edit, including transpositions, repeated letters, missing letters and horizontal QWERTY neighbors. It prefers frequent training words and requires the best candidate to score at least twice as high as the runner-up. It leaves words in the vocabulary, numeric tokens, mixed identifiers and non-ASCII words alone. The router tries at most 12 unknown words of 3–19 ASCII letters per query. This only affects features used in routing. It never rewrites the browser's search text. Real-word mistakes and multiple edits can still go undetected.

## Retrain and verify

Run these commands from the repository root.

```sh
make train            # regenerate the Swift tables
make check            # compare weights, run unit tests, check regressions and Luna development data
make benchmark        # report all results including paired spelling tests
make check-holdout    # enforce all targets, including the independent test
make cross-validate   # train and score five folds
```

Both commands that run the Helium panel verify its SHA-256 checksum first. A checked panel must reach 99% accuracy and every individually timed call must take less than 1 ms. The paired variant of an extra file is scored independently with `--typos`. To test new queries, pass labeled files to the benchmark directly.

```sh
swift run -c release router-bench --check --typos Evaluation/helium.tsv path/to/new-test.tsv
```

Use one lowercase label (`web` or `ai`), a tab and a query per line. Keep training and evaluation data separate. Commit updated training data and [generated tables](Sources/SearchRouter/IntentWeights.swift) together. After reviewing errors for model development, evaluate the next model on fresh examples.

## Origin and license

We created Swift Search Router as an independent project and later integrated it into [RadianTweaks](https://github.com/super-original/RadianTweaks). Distributed under the [MIT License](LICENSE). For a software citation, see [CITATION.cff](https://github.com/manavo-o/swift-search-router/blob/main/CITATION.cff).
