#!/bin/sh
# Rodustry: original file (GPL-3.0).
# The parity harness (docs/PLAN.md, M2; parity/README.md). Runs every scenario in parity/scenarios in real Mindustry
# (tools/parity/ParityRun.java, inside upstream's tests module through tools/upstream-test.sh) and writes the digests
# to parity/expected/, then runs them in the Luau port and compares (lune run tools/parity check).
#
# The test job runs the Luau half against the committed parity/expected/ (tests/Parity.spec.luau); CI's parity job
# runs this and fails if parity/expected/ changed, so a stale expectation can't pass.
set -eu
cd "$(dirname "$0")/../.."
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

RODUSTRY_SCENARIOS="$(pwd)/parity/scenarios" RODUSTRY_OUT="$work/java" \
	sh tools/upstream-test.sh tools/parity/ParityRun.java
rm -rf parity/expected
mv "$work/java" parity/expected
echo "parity: wrote parity/expected"
lune run tools/parity check
