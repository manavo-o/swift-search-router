.PHONY: train check benchmark
weights = Sources/SearchRouter/IntentWeights.swift
.build/generated.swift: Training/train-search.swift Sources/SearchRouter/Intent.swift Training/search-intent.tsv
	mkdir -p .build
	swiftc -O -D TRAINING -parse-as-library $(filter %.swift,$^) -o .build/train-search
	.build/train-search Training/search-intent.tsv > $@.tmp && mv $@.tmp $@

train: .build/generated.swift
	cp $< $(weights)

check: .build/generated.swift
	cmp $< $(weights)
	swift test
	swift run -c release router-bench

benchmark:
	swift run -c release router-bench
