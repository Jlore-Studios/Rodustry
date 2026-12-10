#!/bin/sh
# Rodustry: original file (GPL-3.0).
# Runs one of Rodustry's Java test classes inside upstream Mindustry's own tests module, so it starts Mindustry
# headless the way Mindustry's tests do: sh tools/upstream-test.sh <path to Class.java>. The class is in package
# rodustry; environment variables pass through to it. tools/extract and tools/parity use this.
#
# Needs upstream/ (sh tools/fetch-upstream.sh) and JDK 21, as CI uses: Java's float-to-text changed in JDK 19, so an
# older JDK writes different digits for the same numbers. Gradle downloads Mindustry's dependencies on first run; a
# refused download (Maven Central answers 429 to bursts) is retried.
set -eu
cd "$(dirname "$0")/.."
class_file="$1"
class="$(basename "$class_file" .java)"
jdk="$(java -XshowSettings:properties -version 2>&1 | sed -n 's/^ *java.specification.version = //p')"
if [ "$jdk" != "21" ]; then
	echo "upstream-test: needs JDK 21 (found ${jdk:-none})" >&2
	exit 1
fi
if [ ! -x upstream/mindustry/gradlew ]; then
	echo "upstream-test: no upstream/mindustry: run sh tools/fetch-upstream.sh" >&2
	exit 1
fi
copy="upstream/mindustry/tests/src/test/java/rodustry/$class.java"
mkdir -p "$(dirname "$copy")"
cp "$class_file" "$copy"
log="$(mktemp)"
trap 'rm -f "$log" "$copy"; rmdir "$(dirname "$copy")" 2>/dev/null || true' EXIT
tries=0
until (
	cd upstream/mindustry
	./gradlew --no-daemon -q -PnoLocalArc --configure-on-demand :tests:test --rerun --tests "rodustry.$class"
) >"$log" 2>&1; do
	tries=$((tries + 1))
	if [ "$tries" -ge 5 ] || ! grep -q -E '429|Could not (GET|HEAD|resolve)|Connection (reset|refused)' "$log"; then
		cat "$log" >&2
		echo "upstream-test: rodustry.$class failed" >&2
		exit 1
	fi
	echo "upstream-test: a download was refused; retrying" >&2
	sleep $((tries * 20))
done
