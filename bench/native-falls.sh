#!/bin/sh
# Rodustry: original file (GPL-3.0).
# What the native code of a server's tick does, by Luau's own counters (native-falls.luau says how to read it). On x64 Linux:
#   sh bench/native-falls.sh hex [ticks]              where it leaves for the interpreter
#   sh bench/native-falls.sh hex [ticks] time         where the time goes
# native-choose.luau uses it too: what each function gains and costs.
# Builds Luau the first time, as native-size.sh does.
set -eu
cd "$(dirname "$0")/.."
DIR=build/luau
sh bench/native-size.sh bench/loader.luau > /dev/null
if [ ! -x "$DIR/native-falls" ] || [ bench/native-falls.cpp -nt "$DIR/native-falls" ]; then
	FLAGS="-std=c++17 -O2 -fno-omit-frame-pointer -w -rdynamic"
	for part in Common Ast Bytecode Compiler CodeGen VM; do
		FLAGS="$FLAGS -I$(ls -d "$DIR"/luau0-src-*/luau)/$part/include"
	done
	# shellcheck disable=SC2086
	g++ $FLAGS -I"$(ls -d "$DIR"/luau0-src-*/luau)/VM/src" bench/native-falls.cpp "$DIR"/objects/*.o -o "$DIR/native-falls" -lpthread -ldl
fi
if [ "$*" = build ]; then
	exit
fi
exec "$DIR/native-falls" "$@"
