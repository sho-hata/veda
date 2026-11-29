SWIFT_PATHS := Package.swift Sources Tests scripts

.PHONY: setup format lint test check

setup:
	./scripts/install-swiftlint.sh

format:
	swift format --in-place --recursive --parallel $(SWIFT_PATHS)
	./scripts/swiftlint.sh lint --fix --quiet

lint:
	swift format lint --strict --recursive --parallel $(SWIFT_PATHS)
	./scripts/swiftlint.sh lint --strict --quiet

test:
	./scripts/test.sh

check: lint test
