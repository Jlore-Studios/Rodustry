--!strict
-- Rodustry: original file (GPL-3.0).
-- The way that src/ rounds a double to Java's 32-bit float, `vector.create(x, 0).x`, against a buffer's 32-bit float: the same bits for
-- millions of values, as Num.f32 and as the function that a module has of its own for the compiler to put in place.

local fs = require("@lune/fs")
local assert = require("../../assert")
local Num = require("../../../src/core/java/Num")

local function f32(x: number): number
	return vector.create(x, 0).x
end

local float, a, b, c = buffer.create(4), buffer.create(8), buffer.create(8), buffer.create(8)

-- Whether all three have the same bits. A NaN's too: what is NaN stays the NaN it was.
local function same(x: number): boolean
	buffer.writef32(float, 0, x)
	buffer.writef64(a, 0, buffer.readf32(float, 0))
	buffer.writef64(b, 0, f32(x))
	buffer.writef64(c, 0, Num.f32(x))
	local low, high = buffer.readu32(a, 0), buffer.readu32(a, 4)
	return buffer.readu32(b, 0) == low
		and buffer.readu32(b, 4) == high
		and buffer.readu32(c, 0) == low
		and buffer.readu32(c, 4) == high
end

-- 32 bits at a time, the same in every run (Marsaglia's xorshift).
local state = 2463534242
local function bits(): number
	state = bit32.bxor(state, bit32.lshift(state, 13))
	state = bit32.bxor(state, bit32.rshift(state, 17))
	state = bit32.bxor(state, bit32.lshift(state, 5))
	return state
end

local made = buffer.create(8)
local function wrong(count: number, make: () -> number): number
	local found = 0
	for _ = 1, count do
		if not same(make()) then
			found += 1
		end
	end
	return found
end

return {
	["any double"] = function()
		assert.equal(
			wrong(1000000, function(): number
				buffer.writeu32(made, 0, bits())
				buffer.writeu32(made, 4, bits())
				return buffer.readf64(made, 0)
			end),
			0
		)
	end,

	["sums and products of two floats, of the sizes that a game has"] = function()
		local function game(): number
			return Num.f32((bits() / 4294967296 - 0.5) * 2 ^ (bits() % 24 - 10))
		end
		assert.equal(
			wrong(1000000, function(): number
				return game() + game()
			end),
			0
		)
		assert.equal(
			wrong(1000000, function(): number
				return game() * game()
			end),
			0
		)
	end,

	["halfway between two floats, and the doubles beside it, subnormal floats too"] = function()
		local step = 0
		assert.equal(
			wrong(1000000, function(): number
				-- a float's bits, of either sign, then half a step more, and one double's step up or down from there
				local at = bits() % 0x7f800000
				if step % 5 == 0 then
					at %= 0x00800000
				end
				step += 1
				buffer.writeu32(float, 0, at)
				local low = buffer.readf32(float, 0)
				buffer.writeu32(float, 0, at + 1)
				local high = buffer.readf32(float, 0)
				-- past the largest float is what would be 2 ^ 128
				local half = if high == math.huge then low + 2 ^ 103 else low + (high - low) / 2
				local moved = half * (1 + (step % 3 - 1) * 2 ^ -52)
				return if step % 2 == 0 then moved else -moved
			end),
			0
		)
	end,

	["the zeros, the infinities, NaNs and the ends of floats and doubles"] = function()
		local ends = {
			0,
			math.huge,
			0 / 0,
			2 ^ -1074,
			2 ^ -150,
			2 ^ -149,
			2 ^ -126,
			2 ^ -126 - 2 ^ -149,
			2 ^ 128,
			2 ^ 128 - 2 ^ 103,
			2 ^ 128 - 2 ^ 104,
			2 ^ 1023,
			16777217,
			16777219,
		}
		for _, x in ends do
			assert.equal(same(x), true, tostring(x))
			assert.equal(same(-x), true, tostring(-x))
		end
		assert.equal(1 / f32(-0), -math.huge, "-0 stays -0")
	end,

	-- With a third number it takes twice as long, interpreted (tools/rounding/ways.luau).
	["every module of src/ rounds in this way"] = function()
		local slow, own = {}, 0
		local function look(folder: string)
			for _, name in fs.readDir(folder) do
				local path = `{folder}/{name}`
				if fs.isDir(path) then
					look(path)
				elseif string.sub(name, -5) == ".luau" then
					local text = fs.readFile(path)
					if string.find(text, "return vector.create(x, 0).x", 1, true) then
						own += 1
					end
					if string.find(text, "vector%.create%([^\n]*, 0, 0%)%.x") then
						table.insert(slow, path)
					end
				end
			end
		end
		look("src")
		assert.equal(table.concat(slow, ", "), "")
		assert.equal(own > 50, true, `{own} modules`)
	end,
}
