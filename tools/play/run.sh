#!/bin/sh
# Rodustry: original file (GPL-3.0).
# Plays the demo place without Roblox: its server in one process, its client in another, each as Roblox would run it
# (tests/roblox/host.luau), and between them only what goes over the remotes. A script does what the player does.
#
#   sh tools/play/run.sh tools/play/wave.txt [picture.png]
#
# client.luau says what a script has at hand. PHONE=1 plays with fingers, and MENU=1 begins in the main menu. A tick takes
# about 15 ms, so a minute of the game a minute. The picture is of the end, about as Roblox would show it: without the
# interface's shapes and the minimap, which Lune can't make. What a script took with shot is beside it. With "-" for the
# script, the scripts' names come line by line, and the game goes on between them.
#
# Needs upstream/ (sh tools/fetch-upstream.sh), its packed sprites (sh tools/sprites/run.sh) and the toolchain on PATH
# (. tools/env.sh). A picture needs Node with Playwright and its Chromium too.
set -eu
script=$1
[ "$script" = - ] || script=$(realpath "$script")
picture=${2:+$(realpath -m "$2")}
cd "$(dirname "$0")/../.."
work=build/play
mkdir -p "$work"
port=$((20000 + $$ % 20000))
lune run tools/play/server "$port" >"$work/server.txt" 2>&1 &
server=$!
trap 'kill "$server" 2>/dev/null || true' EXIT
until grep -q ready "$work/server.txt"; do
	if ! kill -0 "$server" 2>/dev/null; then
		cat "$work/server.txt" >&2
		exit 1
	fi
	sleep 0.2
done
if [ -n "$picture" ]; then
	rm -f "$work"/shown*.json "$work"/*.rgba
	node tools/play/picture.js widths "$work"
	# A script that fails still has its pictures, up to where it did.
	failed=0
	lune run tools/play/client "$port" "$script" "$work" || failed=1
	node tools/play/picture.js draw "$work" "$picture"
	exit "$failed"
else
	lune run tools/play/client "$port" "$script"
fi
