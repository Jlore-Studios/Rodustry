#!/bin/sh
# Rodustry: original file (GPL-3.0).
# What a client's longest frames did (tools/frame/spikes.luau), in the scenes of tools/frame/spikes/:
#
#   sh tools/frame/spikes.sh fight|night|flight|lap|jump|grow|wave|build|screens|states|sector|planets [1|function]
#
# With "function" it says which functions took the time, and takes longer. The rest of the environment is that of tools/play/run.sh with
# FRAME=1: FOLDER=build/before/ plays another checkout's client, ROWS=20 prints more of them.
set -eu
cd "$(dirname "$0")/../.."
scene=$1
export SPIKES="${2:-1}" FRAME=1 WINDOW="${WINDOW:-911x416}" DATE="${DATE:-1766448000}"
script="tools/frame/spikes/$scene.txt"
case "$scene" in
flight | lap) export MENU=1 MODE=campaign SECTOR="${SECTOR:-serpulo-27}" ;;
planets) export MENU=1 OWNERS=Ana MODE=campaign SECTOR="${SECTOR:-serpulo-27}" ;;
jump) export JUMP=1 MENU=1 MODE=campaign SECTOR="${SECTOR:-serpulo-27}" ;;
grow | sector) export MENU=1 MODE=campaign SECTOR="${SECTOR:-groundZero}" ;;
fight) export MODE=towerDefense && script=tools/play/fight.txt ;;
night) export MODE=towerDefense && script=tools/play/lit.txt ;;
*) export MODE=towerDefense ;;
esac
exec sh tools/play/run.sh "$script"
