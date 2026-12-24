.PHONY: help build-frontend run-backend check test test-native test-fast coverage complexity mutation gate quality fmt verify e2e clean dev coverage-gate diff-coverage

help:
	@echo "Targets:"
	@echo "  build-frontend  Build frontend JS bundle"
	@echo "  run-backend     Run backend on 127.0.0.1:8080 (override with OPFORGE_ADDR)"
	@echo "  dev             Build frontend then run backend"
	@echo "  check           moon check --deny-warn --target all"
	@echo "  test            moon test --deny-warn --target all (JS tests need Node)"
	@echo "  test-native     moon test --deny-warn --target native"
	@echo "  test-fast       check + native tests (inner loop)"
	@echo "  coverage        moon coverage analyze (coverage observation)"
	@echo "  coverage-gate   business line-coverage floor (tools/* excluded)"
	@echo "  diff-coverage   changed-line coverage gate cDelta (default base origin/main, floor 80%)"
	@echo "  complexity      cyclomatic complexity gate via tools/quality"
	@echo "  mutation        mutation testing via tools/quality"
	@echo "  gate            verify + coverage + complexity"
	@echo "  quality         coverage + complexity"
	@echo "  fmt             moon fmt"
	@echo "  verify          check + test"
	@echo "  e2e             Build frontend, run verify/complexity and scripts/e2e.sh"
	@echo "  clean           Remove build artifacts"

build-frontend:
	moon build frontend --target js

run-backend:
	moon run backend --target native

dev: build-frontend run-backend

check:
	moon check --deny-warn --target all

test:
	moon test --deny-warn --target all

test-native:
	moon test --deny-warn --target native

test-fast: check test-native

coverage:
	moon coverage analyze

complexity:
	moon run tools/quality --target native -- complexity --max 15

mutation:
	moon run tools/quality --target native -- mutation --max-mutants 20 --min-score 80

quality: coverage complexity

gate: verify coverage complexity diff-coverage

fmt:
	moon fmt

verify: check test

e2e: build-frontend verify complexity
	sh scripts/e2e.sh

clean:
	rm -rf _build

coverage-gate:
	sh scripts/coverage-gate.sh

diff-coverage:
	sh scripts/diff-coverage-gate.sh
