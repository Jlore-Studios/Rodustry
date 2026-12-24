#!/bin/sh
# Rodustry: original file (GPL-3.0).
# What a base with thousands of full conveyors costs a client (docs/lanes/factories.md): sh tools/factories/client.sh. The whole client of
# the demo place, interpreted, in the world of bench/scenarios/factory.luau, with halls on the whole of its screen. BY=kind, stage (without
# it) or function, and FPS=15 for as many frames a second, 60 without it, as tools/frame/client.luau says. It needs what tools/play needs.
set -eu
cd "$(dirname "$0")/../.."
FRAME=1 MODE=factory WINDOW="${WINDOW:-911x416}" exec sh tools/play/run.sh tools/factories/client.txt
