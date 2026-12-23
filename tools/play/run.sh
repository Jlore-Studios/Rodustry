#!/bin/sh
# Rodustry: original file (GPL-3.0).
# Plays the demo place without Roblox: its server in one process, its client in another, each as Roblox would run it
# (tests/roblox/host.luau), and between them only what goes over the remotes. A script does what the player does.
#
#   sh tools/play/run.sh tools/play/wave.txt [picture.png]
#
# client.luau says what a script has at hand. PHONE=small, large or tablet plays with fingers, and MENU=1 begins in the main menu. A tick takes about 15 ms, so a minute of the
# game a minute. The picture is of the end, about as Roblox would show it, and of each moment a script asks for. On a
# phone it has Roblox's own buttons and the notch, in gray. A script that fails still leaves its pictures.
#
# Needs upstream/ (sh tools/fetch-upstream.sh), its packed sprites (sh tools/sprites/run.sh) and the toolchain on PATH
# (. tools/env.sh). A picture needs Node with Playwright and its Chromium too.
set -eu
script=$(realpath "$1")
picture=${2:+$(realpath -m "$2")}
cd "$(dirname "$0")/../.."
# Several can play at once.
work=build/play/$$
mkdir -p "$work"
port=$((20000 + $$ % 20000))
: >"$work/server.txt"
lune run tools/play/server "$port" >"$work/server.txt" 2>&1 &
server=$!
trap 'kill "$server" 2>/dev/null || true; rm -rf "$work"' EXIT
until grep -q ready "$work/server.txt"; do
	if ! kill -0 "$server" 2>/dev/null; then
		cat "$work/server.txt" >&2
		exit 1
	fi
	sleep 0.2
done
if [ -n "$picture" ]; then
	node tools/play/picture.js widths "$work"
	failed=0
	lune run tools/play/client "$port" "$script" "$work" "$picture" || failed=$?
	if [ -f "$work/shots.json" ]; then
		node tools/play/picture.js draw "$work"
	fi
	exit "$failed"
else
	lune run tools/play/client "$port" "$script"
fi
