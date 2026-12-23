#!/bin/sh
# Rodustry: original file (GPL-3.0).
# Checks that Java's digests depend on nothing but the scenario: runs every one again in reverse order and with other
# identity hashes, which a set of buildings iterates by, and compares with parity/expected/. Run it after adding
# scenarios. A scenario that differs here can't be held to Java until ParityRun holds still what it depends on.
#   sh tools/parity/steady.sh
set -eu
cd "$(dirname "$0")/../.."
kept="$(mktemp -d)"
trap 'rm -rf parity/expected; cp -R "$kept/expected" parity/expected; rm -rf "$kept"' EXIT
cp -R parity/expected "$kept/expected"
options="${JAVA_TOOL_OPTIONS:-}"
status=0
# The JVM's own identity hash is 5; 0 is random numbers, and 3 counts up.
for run in "1 5" "0 0" "1 3"; do
	reverse="${run% *}" hash="${run#* }"
	RODUSTRY_REVERSE="$reverse" JAVA_TOOL_OPTIONS="$options -XX:+UnlockExperimentalVMOptions -XX:hashCode=$hash" \
		sh tools/parity/run.sh >"$kept/log" 2>&1 || true
	if ! grep -q "parity: wrote" "$kept/log"; then
		cat "$kept/log" >&2
		exit 1
	fi
	if diff -rq "$kept/expected" parity/expected; then
		echo "steady: the same with reverse=$reverse, identity hash $hash"
	else
		status=1
	fi
done
exit $status
