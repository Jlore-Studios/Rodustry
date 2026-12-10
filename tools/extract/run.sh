#!/bin/sh
# Rodustry: original file (GPL-3.0).
# Runs the content extractor (tools/extract/ContentDump.java) inside upstream Mindustry's tests module
# (tools/upstream-test.sh) and writes its output to data/upstream/content/ (docs/PLAN.md, M2). The dump runs twice and
# must come out byte for byte the same both times, so nothing in it depends on hash order, memory addresses or the
# clock.
set -eu
cd "$(dirname "$0")/../.."
. tools/upstream.env
out="$(pwd)/data/upstream/content"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

RODUSTRY_OUT="$work/a" sh tools/upstream-test.sh tools/extract/ContentDump.java
RODUSTRY_OUT="$work/b" sh tools/upstream-test.sh tools/extract/ContentDump.java
if ! diff -r "$work/a" "$work/b" >/dev/null; then
	echo "extract: two runs wrote different dumps; something in it is not deterministic:" >&2
	diff -r "$work/a" "$work/b" | head -20 >&2
	exit 1
fi
rm -rf "$out"
mkdir -p "$(dirname "$out")"
mv "$work/a" "$out"
printf '%s\n' "$MINDUSTRY_TAG $MINDUSTRY_COMMIT" >"$out/UPSTREAM"
echo "extract: wrote $out"
