#!/bin/sh
# Rodustry: original file (GPL-3.0).
# Runs the content extractor (tools/extract/ContentDump.java, docs/PLAN.md M2) and the test vectors
# (tools/extract/Vectors.java, M3, and each lane's Vectors<Lane>.java) inside upstream Mindustry's tests module
# (tools/upstream-test.sh), and writes their output to data/upstream/content/ and data/upstream/vectors/. They run twice
# and must come out byte for byte the same both times, so nothing in them depends on hash order, memory addresses or
# the clock. With RODUSTRY_ONCE set they run once: for CI, where two machines each compare what they wrote with what is
# committed.
set -eu
cd "$(dirname "$0")/../.."
. tools/upstream.env
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

again="$work/b"
[ -z "${RODUSTRY_ONCE:-}" ] || again=""
RODUSTRY_OUT="$work/a" RODUSTRY_OUT_AGAIN="$again" \
	sh tools/upstream-test.sh tools/extract/ContentDump.java tools/extract/Vectors*.java
if [ -n "$again" ] && ! diff -r "$work/a" "$work/b" >/dev/null; then
	echo "extract: two runs wrote different dumps; something in it is not deterministic:" >&2
	diff -r "$work/a" "$work/b" | head -20 >&2
	exit 1
fi
# only what it writes: data/upstream holds other tools' files too, and VectorsProduction.java reads sprites.json
rm -rf data/upstream/content data/upstream/vectors
mkdir -p data/upstream
mv "$work/a/content" "$work/a/vectors" data/upstream/
printf '%s\n' "Mindustry $MINDUSTRY_TAG $MINDUSTRY_COMMIT" "Arc $ARC_COMMIT" >data/upstream/UPSTREAM
echo "extract: wrote data/upstream"
