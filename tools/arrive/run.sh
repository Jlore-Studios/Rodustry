#!/bin/sh
# Rodustry: original file (GPL-3.0).
# How long a player waits until they can play, step by step, on their computer (docs/lanes/arrive.md):
#
#   MODE=hexPvp sh tools/arrive/run.sh
#   MODE=campaign SECTOR=serpulo-27 sh tools/arrive/run.sh
#
# or in a place that goes straight into its world, as a Roblox place for one mode or sector does:
#
#   STRAIGHT=1 MODE=campaign SECTOR=serpulo-170 sh tools/arrive/run.sh tools/arrive/straight.txt
#
# MODE, MAPS and SECTOR are tools/play/run.sh's, client.luau says what else there is. It needs what tools/play needs.
set -eu
cd "$(dirname "$0")/../.."
work=$(mktemp -d)
port=$((20000 + $$ % 12000))
lune run tools/play/server "$port" >"$work/server.txt" 2>&1 &
server=$!
trap 'kill "$server" 2>/dev/null || true; rm -r "$work"' EXIT
until grep -qx ready "$work/server.txt"; do
	if ! kill -0 "$server" 2>/dev/null; then
		cat "$work/server.txt" >&2
		exit 1
	fi
	sleep 0.2
done
[ -n "${STRAIGHT:-}" ] || export MENU=1
[ -z "${MARKS:-}" ] || grep "^\[start\]" "$work/server.txt" || true
export WINDOW="${WINDOW:-911x416}"
lune run tools/arrive/client "$port" "${1:-tools/arrive/join.txt}"
