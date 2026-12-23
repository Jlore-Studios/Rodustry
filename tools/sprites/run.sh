#!/bin/sh
# Rodustry: original file (GPL-3.0).
# Makes the sprite manifest (docs/PLAN.md, M14): runs upstream's own sprite generator and packer, which leave the images
# in upstream/mindustry/core/assets-raw/sprites_out and the atlas in core/assets/sprites, both ignored by git, then
# writes what they hold as data/upstream/sprites.json and src/view/SpriteData.luau. No image is committed.
#
# Needs upstream/ (sh tools/fetch-upstream.sh), JDK 21 and the toolchain on PATH (. tools/env.sh). About 20 seconds, once
# Gradle has upstream's dependencies.
set -eu
cd "$(dirname "$0")/../.."
if [ ! -x upstream/mindustry/gradlew ]; then
	echo "sprites: no upstream/mindustry: run sh tools/fetch-upstream.sh" >&2
	exit 1
fi
log="$(mktemp)"
trap 'rm -f "$log"' EXIT
# args leaves out the packer's second, smaller atlas.
if ! (cd upstream/mindustry && ./gradlew --no-daemon -q -PnoLocalArc --configure-on-demand :tools:pack -Pargs=x) >"$log" 2>&1; then
	cat "$log" >&2
	echo "sprites: upstream's pack task failed" >&2
	exit 1
fi
lune run tools/sprites generate
