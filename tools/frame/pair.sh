#!/bin/sh
# Rodustry: original file (GPL-3.0).
# What a change saves a client's frame: sh tools/frame/pair.sh <another checkout> <script>, as pair.luau says. The environment is that of
# tools/play/run.sh with FRAME=1 (FPS, MODE, WINDOW, MENU), and SWAP=1 has this checkout begin. A script plays alone: no friends.
# STOPPED=before or =now has that one's collector stand as it is measured (tools/garbage/still.luau): with the same code in both, what
# is between them is the collector's.
set -eu
folder=${1%/}
script=$2
cd "$(dirname "$0")/../.."
work="build/play/$$"
export DATE="${DATE:-1766448000}"
mkdir -p "$work"
servers=
trap 'kill $servers 2>/dev/null || true; rm -rf "$work"' EXIT
# Below those that connections are given, as in tools/play/run.sh. Two for each, so that pairs begun together have their own.
port=$((20000 + $$ * 2 % 12000))
for i in 0 1; do
	: >"$work/$i.txt"
	lune run tools/play/server $((port + i)) >"$work/$i.txt" 2>&1 &
	servers="$servers $!"
done
for i in 0 1; do
	until grep -q ready "$work/$i.txt"; do
		if ! grep -qi error "$work/$i.txt"; then
			sleep 0.2
		else
			cat "$work/$i.txt" >&2
			exit 1
		fi
	done
done
lune run tools/frame/pair "$folder" "$script" "$port" $((port + 1))
