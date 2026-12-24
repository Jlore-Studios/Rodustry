#!/bin/sh
# Rodustry: original file (GPL-3.0).
# How much memory a client needs in a sector (docs/lanes/memory.md): sh tools/memory/client.sh [serpulo-27]. The whole client of
# the demo place lands there on a server of its own. It prints what Luau has in use, where all of it is, and how many of Roblox's
# Instances there are, at the core and zoomed out. It needs what tools/play needs.
#
# What stands in for Roblox's objects (tools/frame/standins.luau) is in that too, some 1 KB for each Instance.
set -eu
cd "$(dirname "$0")/../.."
CENSUS=1 FRAME=1 MENU=1 FPS=15 MODE=campaign SECTOR="${1:-serpulo-27}" WINDOW="${WINDOW:-911x416}" exec sh tools/play/run.sh tools/memory/client.txt
