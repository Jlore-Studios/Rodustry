#!/bin/sh
# Rodustry: original file (GPL-3.0).
# Runs Rodustry's Java test classes inside upstream Mindustry's own tests module, so they start Mindustry headless the
# way Mindustry's tests do: sh tools/upstream-test.sh <path to Class.java> [...]. The classes are in package rodustry;
# environment variables pass through to them. tools/extract and tools/parity use this.
#
# RODUSTRY_OVERLAY names a folder of more Java sources, laid out by package, compiled into the tests module too. A class
# there comes before the one of the same name in upstream or Arc: tools/parity replaces Arc's Time that way, to hold the
# clock still.
#
# RODUSTRY_OUT_AGAIN runs the classes a second time, in JVMs of their own, with that as their RODUSTRY_OUT: for a caller
# that compares two runs. The build then happens once. tools/upstream-test.gradle does this, and runs the classes in as
# many JVMs at once as the machine has cores.
#
# Needs upstream/ (sh tools/fetch-upstream.sh) and JDK 21, as CI uses: Java's float-to-text changed in JDK 19, so an
# older JDK writes different digits for the same numbers. Gradle downloads Mindustry's dependencies on first run; a
# refused download (Maven Central answers 429 to bursts) is retried.
set -eu
cd "$(dirname "$0")/.."
jdk="$(java -XshowSettings:properties -version 2>&1 | sed -n 's/^ *java.specification.version = //p')"
if [ "$jdk" != "21" ]; then
	echo "upstream-test: needs JDK 21 (found ${jdk:-none})" >&2
	exit 1
fi
if [ ! -x upstream/mindustry/gradlew ]; then
	echo "upstream-test: no upstream/mindustry: run sh tools/fetch-upstream.sh" >&2
	exit 1
fi
tests=upstream/mindustry/tests/src/test/java
copies="$tests/rodustry"
overlay="$tests/rodustry-overlay"
log="$(mktemp)"
trap 'rm -rf "$log" "$copies" "$overlay"' EXIT
mkdir -p "$copies"
rm -rf "$overlay"
if [ -n "${RODUSTRY_OVERLAY:-}" ]; then
	cp -R "$RODUSTRY_OVERLAY" "$overlay"
fi
filters=""
for class_file in "$@"; do
	class="$(basename "$class_file" .java)"
	cp "$class_file" "$copies/$class.java"
	filters="$filters --tests rodustry.$class"
done
tasks=":tests:test --rerun $filters"
if [ -n "${RODUSTRY_OUT_AGAIN:-}" ]; then
	tasks="$tasks :tests:testAgain --rerun $filters"
fi
init="$PWD/tools/upstream-test.gradle"
tries=0
until (
	cd upstream/mindustry
	# shellcheck disable=SC2086 # each task and filter is its own argument
	./gradlew --no-daemon --console=plain -PnoLocalArc --configure-on-demand --init-script "$init" $tasks
) >"$log" 2>&1; do
	tries=$((tries + 1))
	# A class that failed is not a refused download, whatever numbers and words it printed.
	if [ "$tries" -ge 5 ] || grep -q 'There were failing tests' "$log" ||
		! grep -q -E 'status code 429|Too Many Requests|Could not (GET|HEAD|resolve)|Connection (reset|refused)' "$log"; then
		cat "$log" >&2
		# Gradle names no test here, so say which failed and why.
		grep -h -A 12 "<failure" upstream/mindustry/tests/build/test-results/test/*.xml 2>/dev/null | cut -c 1-300 >&2 || true
		grep -l "<failure" upstream/mindustry/tests/build/test-results/test/*.xml >&2 2>/dev/null || true
		echo "upstream-test:$filters failed" >&2
		exit 1
	fi
	echo "upstream-test: a download was refused; retrying" >&2
	sleep $((tries * 20))
done
# What it cost: whether upstream was compiled or came from Gradle's build cache, and the time.
grep -E '^(> Task :core:compileJava|BUILD SUCCESSFUL)' "$log" | sed 's/^/upstream-test: /'
