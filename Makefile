.PHONY: train check benchmark check-holdout verify-holdout cross-validate
.DEFAULT_GOAL := train
weights = Sources/SearchRouter/IntentWeights.swift
development = Evaluation/luna.tsv
holdout = Evaluation/helium.tsv
.build/train-search: Training/train-search.swift Sources/SearchRouter/Intent.swift
	mkdir -p .build
	swiftc -O -D TRAINING -parse-as-library $^ -o $@

.build/generated.swift: .build/train-search Training/search-intent.tsv Training/context.tsv
	.build/train-search Training/search-intent.tsv Training/context.tsv > $@.tmp && mv $@.tmp $@

cross-validate: .build/train-search
	.build/train-search Training/search-intent.tsv Training/context.tsv --cross-validate

train: .build/generated.swift
	cp $< $(weights)

check: .build/generated.swift
	cmp $< $(weights)
	swift test
	swift run -c release router-bench --check --typos $(development)

verify-holdout:
	shasum -a 256 -c Evaluation/helium.sha256

benchmark: verify-holdout
	swift run -c release router-bench --typos $(development) $(holdout)

check-holdout: verify-holdout .build/generated.swift
	cmp .build/generated.swift $(weights)
	swift run -c release router-bench --check --typos $(development) $(holdout)
