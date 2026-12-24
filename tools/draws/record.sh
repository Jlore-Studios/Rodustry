#!/bin/sh
# Rodustry: original file (GPL-3.0).
# Records the scenes that tools/draws counts, some 2 minutes for all: sh tools/draws/record.sh [folder]. They are the Tower Defense fight, the most
# crowded place of a sector with a large base, and a fight there, in build/draws/fight, crowded and crowdedfight. Then, for all of them:
#   lune run tools/draws build/draws/fight build/draws/crowded build/draws/crowdedfight
# It needs what tools/play needs. Two run at once.
set -eu
cd "$(dirname "$0")/../.."
to="${1:-build/draws}"
mkdir -p "$to"
export FPS=30 FRAME=1 WINDOW="${WINDOW:-911x416}"

# FRAMES is how many of the client's frames are written down, and a script must measure at least as many.
sector() {
	RECORD="$to/$1" FRAMES=16 MENU=1 MODE=campaign SECTOR=serpulo-27 sh tools/play/run.sh "$2" >"$to/$1.txt" 2>&1
}

RECORD="$to/fight" FRAMES=40 MODE=towerDefense sh tools/play/run.sh tools/play/fight.txt >"$to/fight.txt" 2>&1 &
fight=$!
sector crowded tools/draws/crowded.txt
sector crowdedfight tools/bases/fight.txt
wait "$fight"
