#!/usr/bin/env bash
# One-command project validation; see TESTING.md or run `make test`.
set -euo pipefail

cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.."
if [[ "${1:-}" == "--self-test" ]]; then
    exec python3 tests/self_test.py
fi
exec python3 tests/run_checks.py "$@"
