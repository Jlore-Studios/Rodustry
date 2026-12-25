#!/bin/sh
# Rodustry: original file (GPL-3.0).
# The parity harness (docs/PLAN.md, M2; parity/README.md). Runs every scenario in parity/scenarios in real Mindustry
# (tools/parity/ParityRun.java, inside upstream's tests module through tools/upstream-test.sh) and writes the digests
# to parity/expected/, then runs them in the Luau port and compares (lune run tools/parity check).
#
# The test job runs the Luau half against the committed parity/expected/ (tests/Parity.spec.luau); CI's parity job
# runs this and fails if parity/expected/ changed, so a stale expectation can't pass.
#
# sh tools/parity/run.sh <name ...> runs only those scenarios and leaves the other digests as they are. With
# RODUSTRY_TRACE=1 it also writes build/parity/<name>.rand.txt, where Java drew each random number: read it when "rand"
# is the first metric to differ. With RODUSTRY_SAVES=1 it also writes the save of each "reload", for "check saves".
# With RODUSTRY_PARITY=build/fuzz it runs that folder's scenarios, not parity's.
set -eu
cd "$(dirname "$0")/../.."
parity="${RODUSTRY_PARITY:-parity}"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

# Arc's Time with a clock ParityRun holds still, made from upstream's own source each run (never committed).
mkdir -p "$work/overlay/arc/util"
sed -e 's/return System.nanoTime();/return nanoClock.getAsLong();/' \
	-e 's/return System.currentTimeMillis();/return nanoClock.getAsLong() \/ nanosPerMilli;/' \
	-e 's/public static final long nanosPerMilli = 1000000;/&\n    public static java.util.function.LongSupplier nanoClock = System::nanoTime;/' \
	upstream/arc/arc-core/src/arc/util/Time.java >"$work/overlay/arc/util/Time.java"
if [ "$(grep -c 'nanoClock' "$work/overlay/arc/util/Time.java")" != 3 ]; then
	echo "parity: upstream's Time.java isn't the one this script patches" >&2
	exit 1
fi

mkdir -p "$work/scenarios"
if [ $# -eq 0 ]; then
	cp "$parity"/scenarios/*.json "$work/scenarios"
else
	for name in "$@"; do
		cp "$parity/scenarios/$name.json" "$work/scenarios"
	done
fi

RODUSTRY_OVERLAY="$work/overlay" RODUSTRY_SCENARIOS="$work/scenarios" RODUSTRY_OUT="$work/java" \
	sh tools/upstream-test.sh tools/parity/ParityRun.java || {
	if [ -f "$work/java/failures.txt" ]; then
		cat "$work/java/failures.txt" >&2
	fi
	exit 1
}
if [ $# -eq 0 ]; then
	rm -rf "$parity/expected"
fi
if [ -n "${RODUSTRY_TRACE:-}" ]; then
	mkdir -p build/parity
	mv "$work"/java/*.rand.txt build/parity
fi
if [ -n "${RODUSTRY_SAVES:-}" ]; then
	saves="$parity/saves"
	if [ "$parity" = parity ]; then
		saves=build/parity/saves
	fi
	mkdir -p "$saves"
	mv "$work"/java/*.msav "$saves"
fi
mkdir -p "$parity/expected"
mv "$work"/java/*.json "$parity/expected"
echo "parity: wrote $parity/expected"
lune run tools/parity check "$@"
