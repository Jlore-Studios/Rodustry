#!/bin/sh
# Rodustry: original file (GPL-3.0).
# What the interpreter does in a server's update, instruction by instruction (instructions.luau says how to read it). On x64 Linux:
#   sh bench/instructions.sh fight [ticks]              how many of each, and which read a field the long way
#   sh bench/instructions.sh fight [ticks] time         where the time goes, by instruction
# Builds Luau the first time, as native-size.sh does, and beside it one interpreter that counts.
set -eu
cd "$(dirname "$0")/.."
DIR=build/luau
sh bench/native-size.sh bench/loader.luau > /dev/null
SOURCE=$(ls -d "$DIR"/luau0-src-*/luau)
if [ ! -x "$DIR/instructions" ] || [ bench/instructions.cpp -nt "$DIR/instructions" ] || [ bench/instructions.sh -nt "$DIR/instructions" ]; then
	FLAGS="-std=c++17 -O2 -fno-omit-frame-pointer -w"
	for part in Common Ast Bytecode Compiler CodeGen VM; do
		FLAGS="$FLAGS -I$SOURCE/$part/include"
	done
	FLAGS="$FLAGS -I$SOURCE/VM/src"
	mkdir -p "$DIR/counting"
	# Each instruction says that it begins, and one whose field isn't where it was expected says so, by the last bit of its place.
	{
		echo 'struct lua_State; struct LuaTable; struct TString; void countLong(lua_State*, const LuaTable*, const TString*, const unsigned*);'
		echo 'extern const unsigned* volatile runningPc; extern bool counting; void countOne(lua_State*, const unsigned*);'
		sed -e 's/^#define VM_NEXT() goto\*(.*$/#define VM_NEXT() do { runningPc = (const unsigned*)pc; if (counting) countOne(L, (const unsigned*)pc); goto* kDispatchTable[LUAU_INSN_OP(*pc)]; } while (0)/' \
			-e 's/VM_PROTECT(luaV_gettable(L, rb, kv, ra));/if (counting \&\& ttistable(rb)) countLong(L, hvalue(rb), tsvalue(kv), (const unsigned*)(pc - 2)); runningPc = (const unsigned*)((size_t)runningPc | 1); &/' "$SOURCE/VM/src/lvmexecute.cpp"
	} > "$DIR/counting/lvmexecute.cpp"
	grep -q 'countOne(L, (const unsigned' "$DIR/counting/lvmexecute.cpp"
	# shellcheck disable=SC2086
	g++ $FLAGS -c "$DIR/counting/lvmexecute.cpp" -o "$DIR/counting/lvmexecute.o"
	# shellcheck disable=SC2086,SC2046
	g++ $FLAGS bench/instructions.cpp "$DIR/counting/lvmexecute.o" $(ls "$DIR"/objects/*.o | grep -v lvmexecute.o) -o "$DIR/instructions" -lpthread
fi
exec "$DIR/instructions" "$@"
