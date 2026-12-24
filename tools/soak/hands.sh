#!/bin/sh
# Rodustry: original file (GPL-3.0).
# A player with the game's whole client and a server (tools/play), who does whatever there is to do at random (hands.txt).
#
#   sh tools/soak/hands.sh [seed] [minutes]
#
# The minutes are the clock's. What tools/play/run.sh takes from the environment counts here too: MODE, MAPS, MENU, PHONE.
set -eu
cd "$(dirname "$0")/../.."
script=$(mktemp)
trap 'rm -f "$script"' EXIT
{
	echo "local SEED, MINUTES = ${1:-1}, ${2:-3}"
	cat tools/soak/hands.txt
} >"$script"
sh tools/play/run.sh "$script"
