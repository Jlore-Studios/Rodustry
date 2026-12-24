#!/bin/sh
# Rodustry: original file (GPL-3.0).
# What a player waits for when they enter a place, before a change and now: sh tools/frame/enter.sh [another checkout] [times].
# `sh tools/before.sh` lays that out in build/before. Each time there is a start of both, one after the other, and who is first
# alternates. It prints the middle one of each part's times, in ms, and what the client asked the server for in it: how many ways there
# and back, bytes, and the seconds of both (enter.luau). ASKS=1 names each file. MODE, WINDOW and PHONE are tools/play/run.sh's.
#
# Needs what tools/play/run.sh needs, and build/files (tools/files), without which the client draws the maps' pictures itself.
set -eu
folder=${1:-build/before}
folder=${folder%/}
times=${2:-3}
cd "$(dirname "$0")/../.."
[ -d build/files ] || { echo "enter: no build/files: lune run tools/files" >&2; exit 1; }
work="build/play/$$"
mkdir -p "$work"
server=
trap 'kill $server 2>/dev/null || true; rm -rf "$work"' EXIT
echo 'join()' >"$work/script.txt"
port=$((20000 + $$ % 20000))

start() {
	port=$((port + 1))
	: >"$work/server.txt"
	lune run tools/play/server "$port" >"$work/server.txt" 2>&1 &
	server=$!
	until grep -q ready "$work/server.txt"; do
		if ! kill -0 "$server" 2>/dev/null; then
			cat "$work/server.txt" >&2
			exit 1
		fi
		sleep 0.2
	done
	at=
	[ "$1" = now ] || at="$folder/"
	timeout 120 lune run tools/frame/enter "$at" "$port" "$work/script.txt" >"$work/out.txt" 2>&1 || { cat "$work/out.txt" >&2; exit 1; }
	kill "$server" 2>/dev/null || true
	[ -z "${ASKS:-}" ] || { echo "$1"; grep -E '\||^  +[0-9]+ ' "$work/out.txt"; }
	grep '|' "$work/out.txt" | grep -v '\[' | sed "s/^/$1|/" >>"$work/all.txt"
}

i=0
while [ "$i" -lt "$times" ]; do
	if [ $((i % 2)) = 0 ]; then start before; start now; else start now; start before; fi
	i=$((i + 1))
done
awk -F'|' '
	{ key = $1 "|" $2; n[key]++; ms[key, n[key]] = $3; asks[key] = $4; bytes[key] = $5; waits[key] = $6
	  if (!($2 in seen)) { seen[$2] = 1; order[++count] = $2 } }
	function middle(key,   i, j, t, a) {
		for (i = 1; i <= n[key]; i++) a[i] = ms[key, i]
		for (i = 1; i <= n[key]; i++) for (j = i + 1; j <= n[key]; j++) if (a[j] < a[i]) { t = a[i]; a[i] = a[j]; a[j] = t }
		return a[int((n[key] + 1) / 2)]
	}
	END {
		printf "%-42s %28s   %28s\n", "", "before", "now"
		printf "%-42s %6s %5s %8s %6s   %6s %5s %8s %6s\n", "", "ms", "asks", "bytes", "s", "ms", "asks", "bytes", "s"
		for (i = 1; i <= count; i++) { b = "before|" order[i]; a = "now|" order[i]
			printf "%-42s %6d %5d %8d %6.1f   %6d %5d %8d %6.1f\n", order[i], middle(b), asks[b], bytes[b], waits[b], middle(a), asks[a], bytes[a], waits[a] }
	}' "$work/all.txt"
