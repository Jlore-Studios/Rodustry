#!/bin/sh
# Rodustry: original file (GPL-3.0).
# Runs the content extractor (tools/extract/ContentDump.java) inside upstream Mindustry's tests module and writes its
# output to data/upstream/content/ (docs/PLAN.md, M2). Needs upstream/ (sh tools/fetch-upstream.sh) and JDK 21, as CI
# uses: Java's float-to-text changed in JDK 19, so an older JDK writes different digits for the same numbers.
# Gradle downloads Mindustry's dependencies on first run; a refused download (Maven Central answers 429 to bursts) is
# retried. The dump runs twice and must come out byte for byte the same both times, so nothing in it depends on hash
# order, memory addresses or the clock.
set -eu
cd "$(dirname "$0")/../.."
. tools/upstream.env
jdk="$(java -XshowSettings:properties -version 2>&1 | sed -n 's/^ *java.specification.version = //p')"
if [ "$jdk" != "21" ]; then
	echo "extract: needs JDK 21 (found ${jdk:-none})" >&2
	exit 1
fi
out="$(pwd)/data/upstream/content"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
mkdir -p upstream/mindustry/tests/src/test/java/rodustry
cp tools/extract/ContentDump.java upstream/mindustry/tests/src/test/java/rodustry/ContentDump.java

dump() {
	tries=0
	until (
		cd upstream/mindustry
		RODUSTRY_OUT="$1" ./gradlew --no-daemon -q -PnoLocalArc --configure-on-demand \
			:tests:test --rerun --tests rodustry.ContentDump
	) >"$work/log" 2>&1; do
		tries=$((tries + 1))
		if [ "$tries" -ge 5 ] || ! grep -q -E '429|Could not (GET|HEAD|resolve)|Connection (reset|refused)' "$work/log"; then
			cat "$work/log" >&2
			echo "extract: the dump failed" >&2
			exit 1
		fi
		echo "extract: a download was refused; retrying" >&2
		sleep $((tries * 20))
	done
}

dump "$work/a"
dump "$work/b"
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
