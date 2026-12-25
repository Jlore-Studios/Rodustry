#!/bin/sh
# Rodustry: original file (GPL-3.0).
# How much native code each module makes, on x64, by Luau's own compiler at the level Roblox's servers use:
#   sh bench/native-size.sh                 the 40 largest with native code, by --!native or @native, and their sum
#   sh bench/native-size.sh <file ...>      these files
# Builds Luau from its source on crates.io into build/luau, once: g++, and a minute.
set -eu
cd "$(dirname "$0")/.."
VERSION="0.24.1+luau748"
SHA256="ab2f621c6f730cd6bce953ba86144e1c3acd1e7b4f0032bfac14d31ea2c9fb34"
DIR=build/luau

if [ ! -x "$DIR/native-size" ] || [ bench/native-size.cpp -nt "$DIR/native-size" ]; then
	mkdir -p "$DIR/objects"
	curl -fsSL "https://static.crates.io/crates/luau0-src/luau0-src-$VERSION.crate" -o "$DIR/luau.crate"
	echo "$SHA256  $DIR/luau.crate" | sha256sum -c - > /dev/null
	tar xzf "$DIR/luau.crate" -C "$DIR"
	SOURCE="$DIR/luau0-src-$VERSION/luau"
	# With frame pointers, for native-falls.sh, which uses these objects too.
	FLAGS="-std=c++17 -O2 -fno-omit-frame-pointer -w"
	for part in Common Ast Bytecode Compiler CodeGen VM; do
		FLAGS="$FLAGS -I$SOURCE/$part/include"
	done
	FLAGS="$FLAGS -I$SOURCE/VM/src -I$SOURCE/Compiler/src"
	for part in Common Ast Bytecode Compiler CodeGen VM; do
		ls "$SOURCE/$part/src/"*.cpp
	done | xargs -P 2 -I{} sh -c "g++ $FLAGS -c {} -o $DIR/objects/\$(basename {} .cpp).o"
	# shellcheck disable=SC2086
	g++ $FLAGS bench/native-size.cpp "$DIR"/objects/*.o -o "$DIR/native-size" -lpthread
fi

if [ $# -gt 0 ]; then
	"$DIR/native-size" "$@"
else
	grep -rlE -e '^--!native$|^\s*@native$|@native function\(' src | xargs "$DIR/native-size" | sort -k1 -nr > "$DIR/sizes.txt"
	head -40 "$DIR/sizes.txt"
	awk '{ sum += $1; functions += $2 } END { printf "%d functions in %d modules, %.2f MB\n", functions, NR, sum / 1e6 }' "$DIR/sizes.txt"
fi
