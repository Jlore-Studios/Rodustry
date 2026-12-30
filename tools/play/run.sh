#!/bin/sh
# Rodustry: original file (GPL-3.0).
# Plays the demo place without Roblox: its server in one process, its client in another, each as Roblox would run it
# (tests/roblox/host.luau), and between them only what goes over the remotes. A script does what the player does.
#
#   sh tools/play/run.sh tools/play/wave.txt [picture.png]
#
# client.luau says what a script has at hand. PHONE=1 plays with fingers (small, large and tablet are other sizes),
# and MENU=1 begins in the main menu. STRAIGHT=1 goes into the world by itself, as a place with `straight`.
# WINDOW=1280x720 is the size of a computer's window. A tick takes about 15 ms, so a minute of the game a minute. The picture is of the end, about as Roblox would show it; it has Roblox's
# own buttons and a phone's notch, in gray. photo("name") in a script makes picture-name.png too, of that moment, and those
# are kept when the script fails. Several can play at once. What a run writes is gone after it, but in a folder that
# WORK names. With "-" for the script, the scripts' names come line by line, and the game goes on between them.
#
# MODE and MAPS say what the place plays, as in Studio (MODE=hexPvp), and ADMINS=Ana,Bo who may use the game's admin
# tools. MODE=campaign is a campaign whose owner OWNERS names, on PLANETS, "serpulo" without it,
# and SECTOR=serpulo-27 where it begins. More players come with friend() in a script, each a client of its own.
#
# FRAME=1 measures the client's frames as a player's computer runs them: tools/frame/client.luau says how. It takes no
# picture. COUNTS=1 counts what they do instead, for lune run tools/states. SOUNDS=1 gives the place all of the game's sounds, without which a client starts none.
#
# Needs upstream/ (sh tools/fetch-upstream.sh), its packed sprites (sh tools/sprites/run.sh) and the toolchain on PATH
# (. tools/env.sh). A picture needs Node with Playwright and its Chromium too.
set -eu
script=$1
[ "$script" = - ] || script=$(realpath "$script")
picture=${2:+$(realpath -m "$2")}
cd "$(dirname "$0")/../.."
work=${WORK:-build/play/$$}
mkdir -p "$work"
rm -f "$work"/shown* "$work"/shots.json "$work"/*/shots.json
# Below those that connections are given (32768 and on): another run may have one of them.
port=$((20000 + $$ % 12000))
: >"$work/server.txt"
lune run tools/play/server "$port" >"$work/server.txt" 2>&1 &
server=$!
trap 'kill "$server" 2>/dev/null || true; [ -n "${WORK:-}" ] || rm -rf "$work"' EXIT
until grep -qx ready "$work/server.txt"; do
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
	# What the server said, if that is why.
	[ "$failed" = 0 ] || sed 's/^/server: /' "$work/server.txt" >&2
	for shots in "$work"/shots.json "$work"/*/shots.json; do
		[ ! -f "$shots" ] || node tools/play/picture.js draw "$(dirname "$shots")"
	done
	exit "$failed"
else
	folder=play
	[ -z "${FRAME:-}" ] || folder=frame
	[ -z "${COUNTS:-}" ] || folder=states
	lune run "tools/$folder/client" "$port" "$script"
fi
