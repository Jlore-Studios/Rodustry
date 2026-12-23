#!/bin/sh
# Rodustry: original file (GPL-3.0).
# What a sector with a large base costs a client (docs/lanes/bases.md): sh tools/bases/client.sh [serpulo-27]. The whole client
# of the demo place, interpreted, that lands there on a server of its own and stands at its core. BY=kind, stage (without
# it) or function, and FPS=60 for as many frames a second, 15 without it, as tools/frame/client.luau says. It needs what tools/play needs.
set -eu
cd "$(dirname "$0")/../.."
FRAME=1 MENU=1 FPS="${FPS:-15}" MODE=campaign SECTOR="${1:-serpulo-27}" WINDOW="${WINDOW:-911x416}" exec sh tools/play/run.sh tools/bases/client.txt
