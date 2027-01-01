# Independent Helium evaluation

The frozen [test file](helium.tsv) contains 2,498 English omnibox searches from five separate Gemini 4 Helium agents. Each agent received a topic, intent definitions and generation instructions. The agents were instructed to author their own rows without reading project files, training examples, predictions or one another’s work. These are synthetic queries. They do not come from browser histories.

Each batch requested equal class counts, a variety of writing styles and similar query lengths across labels. Agents were asked to use implicit intent, overlapping vocabulary, technical identifiers, fragments and misleading context where a single destination was still clear. Some agents were also asked to include natural spelling mistakes. They labeled lookups requiring sources, current facts, products or locations as `web`, and requests requiring synthesis, reasoning, drafting, planning or troubleshooting as `ai`.

| Source batch | Inclusive rows | Web | AI |
| --- | ---: | ---: | ---: |
| Public services, business and finance | 1–500 | 250 | 250 |
| Home, shopping, food and pets | 501–999 | 249 | 250 |
| Learning, science, work and relationships | 1000–1499 | 250 | 250 |
| Technology and software | 1500–1999 | 250 | 250 |
| Travel and local services | 2000–2498 | 249 | 250 |

The provider quota interrupted several agent runs. Five complete 500-row files were available. A sixth planned batch on media and culture was unavailable. Before inference we validated the two fields and labels, then kept the first occurrence of each normalized search in the table order above, excluding queries repeated in training or earlier evaluations. This removed two web queries. All remaining rows count toward accuracy. The queries have 6–44 words, with a median of 19 for web and 21 for AI. Near-duplicates, synthetic style effects and ambiguous labels remain possible.

SHA-256 of the test file before scoring is `c1dda2c635435b6e32c311ac70e8f57575e8b4bae6f0fa9577b674f85cd7d995`.

## Protocol

The primary score is the fraction correctly routed as written, including any original typos. With 2,498 queries, the 99% gate permits at most 24 mistakes. A separate paired run introduces one deterministic spelling error into each eligible query. It selects a word of 4–18 ASCII letters outside numeric identifiers and drops a character, repeats one, swaps adjacent letters or substitutes a horizontal QWERTY neighbor. Some edits can produce real words. The paired run retains the original labels and reports how many predictions changed. Variants never increase the primary sample count.

Two other Helium agents generated 1,000 development rows. Additional training requests came from Luna and the coding assistant. None of the five evaluation batches was used for fitting, vocabulary building, model selection or correction thresholds. Both benchmark targets check the frozen file against [its original checksum](helium.sha256) before scoring.

Run `make benchmark` for all measurements. Use `make check-holdout` to enforce the target independently on the authored queries and typo variants. The release benchmark also checks the earlier panels, rejects normalized overlaps, and flags individually timed calls at or above 1 ms.

## Results

| Model | As written | With one extra typo | Changed routes |
| --- | ---: | ---: | ---: |
| Original repository (`c5e3caa`) | 2,087/2,498 (83.55%) | 2,052/2,498 (82.15%) | 61 |
| Previous 117.2 KiB model | 2,354/2,498 (94.24%) | 2,339/2,498 (93.63%) | 41 |
| First frozen context model | 2,375/2,498 (95.08%) | 2,376/2,498 (95.12%) | 3 |
| Blended context model | 2,379/2,498 (95.24%) | 2,379/2,498 (95.24%) | 2 |
| Current model with opening word emphasis | 2,385/2,498 (95.48%) | 2,385/2,498 (95.48%) | 2 |

The first frozen context model scored 95.08% before we saw any results on this set. We then evaluated further training changes using development examples and cross-validation. We knew the aggregate result when making those changes. The current score is a repeat evaluation on the same queries. We did not inspect the individual mistakes to tune the model. We need a new independent sample to confirm future gains.

The current model sent 54 web lookups to AI and 59 assistant requests to web search. Each run has 113 errors. Reaching 99% requires 89 more correct decisions in each run. The [release measurements](../README.md#release-measurements) include latency for each condition.

### Query length

The table counts whitespace-separated words in the original queries. All lengths contribute to the primary score.

| Words | As written | With one extra typo |
| --- | ---: | ---: |
| 6–9 | 125/138 | 126/138 |
| 10–19 | 972/1,019 | 972/1,019 |
| 20–29 | 897/926 | 896/926 |
| 30–44 | 391/415 | 391/415 |

### Additional development data

[Luna development queries](luna.tsv) include 710 everyday requests and 594 questions about topics such as public services, science and writing. We evaluated whether adding them to training improved cross-validation on the original corpus. The final model excludes them. The router classified 1,298/1,304 (99.54%) correctly. The extra spelling error changed no routes. These results are separate from the Helium accuracy target. Run the following command to check them alongside the main panels and detect any repeated searches across files.

```sh
swift run -c release router-bench --typos Evaluation/helium.tsv Evaluation/luna.tsv
```
