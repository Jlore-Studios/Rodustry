--!strict
-- Rodustry: original file (GPL-3.0).
-- How much native code the port asks a Roblox server for, and how much it may (tests/NativeSize.spec.luau).
--
-- Lune can't tell what native code takes, so this counts the instructions of bytecode in each function that asks for it, with --!native
-- before a module or @native before a function. On x64 an instruction makes some 60 bytes in those that were chosen (80 in all of src):
-- `lune run bench/native-choose` has the real ones, by Luau's own compiler.
local luau = require("@lune/luau")

local nativesize = {}

-- **The most that the port's native code may take, in MB.** Roblox stops at a limit that it doesn't publish and interprets the rest without
-- a word. To lower it: change it here, then `lune run bench/native-choose measure` and `mark --mb` with somewhat less than it.
nativesize.LIMIT = 2.4

nativesize.PER_INSTRUCTION = 61
-- The helpers that Luau puts in each module's native code, and what is left of its last page on average.
nativesize.PER_MODULE = 256 + 2048

-- Luau's LuauProtoFlag
local NATIVE_MODULE, NATIVE_COLD, NATIVE_FUNCTION = 1, 2, 4

-- The instructions of a module's functions that a server compiles to native code, and how many functions those are.
function nativesize.count(source: string): (number, number)
	local data = buffer.fromstring(luau.compile(source, { optimizationLevel = 2, debugLevel = 1 }))
	local at = 0
	local function byte(): number
		at += 1
		return buffer.readu8(data, at - 1)
	end
	local function int(): number
		local value, shift = 0, 0
		while true do
			local b = byte()
			value += bit32.lshift(bit32.band(b, 127), shift)
			shift += 7
			if b < 128 then
				return value
			end
		end
	end

	-- lvmload.cpp's loadsafe and loadProto, passing over what isn't asked for
	local version, types = byte(), byte()
	assert(
		version >= 4 and version <= 6 and types == 3,
		`Luau's bytecode is of a version that this doesn't know: {version}, {types}`
	)
	for _ = 1, int() do
		local length = int()
		at += length
	end
	while byte() ~= 0 do
		int()
	end
	local flags: { number }, sizes: { number } = {}, {}
	for i = 1, int() do
		at += 4
		flags[i] = byte()
		local typeInfo = int()
		at += typeInfo
		sizes[i] = int()
		at += sizes[i] * 4
		for _ = 1, int() do
			local kind = byte()
			if kind == 1 then
				at += 1
			elseif kind == 2 then
				at += 8
			elseif kind == 3 or kind == 6 then
				int()
			elseif kind == 4 then
				at += 4
			elseif kind == 5 then
				for _ = 1, int() do
					int()
				end
			elseif kind == 7 then
				at += 16
			else
				assert(kind == 0, "a constant of a kind that this doesn't know")
			end
		end
		for _ = 1, int() do
			int()
		end
		-- its line and its name
		int()
		int()
		if byte() ~= 0 then
			local gap = byte()
			at += sizes[i] + (bit32.rshift(sizes[i] - 1, gap) + 1) * 4
		end
		assert(byte() == 0, "it was compiled without names of locals")
	end
	local main = int() + 1
	assert(at == buffer.len(data), "Luau's bytecode has more in it than this knows")

	-- CodeGenLower.h's gatherFunctions: all but what runs once, or else those that are marked, of which the module itself is told to have some.
	local whole = bit32.btest(flags[main], NATIVE_MODULE)
	local instructions, functions = 0, 0
	for i, own in flags do
		if if whole then not bit32.btest(own, NATIVE_COLD) else i ~= main and bit32.btest(own, NATIVE_FUNCTION) then
			instructions += sizes[i]
			functions += 1
		end
	end
	return instructions, functions
end

-- What these modules' native code takes, in MB, and how many functions have it.
function nativesize.megabytes(sources: { [string]: string }): (number, number)
	local bytes, functions = 0, 0
	for _, source in sources do
		-- To compile a module takes a while, and most ask for none.
		if string.find(source, "@native", 1, true) == nil and string.find(source, "--!native", 1, true) == nil then
			continue
		end
		local instructions, count = nativesize.count(source)
		if count > 0 then
			bytes += instructions * nativesize.PER_INSTRUCTION + nativesize.PER_MODULE
			functions += count
		end
	end
	return bytes / 1e6, functions
end

return nativesize
