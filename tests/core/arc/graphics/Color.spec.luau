--!strict
-- Rodustry: original file (GPL-3.0).
-- Color (src/core/arc/graphics/Color.luau) against the calls Arc's Color answered (data/upstream/vectors/color.json,
-- from tools/extract/Vectors.java): its statics, every method on the named colors, on random ones and on ones only
-- Java's fields can hold (out of range, -0, NaN, the infinities, each 0-255 step's edges), held to Java's bits. Arc
-- has no test of its own for Color. Then what the calls can't show: which methods return their receiver, the setter
-- names, and the overload errors.

local fs = require("@lune/fs")
local assert = require("../../../assert")
local calls = require("../../../calls")
local colors = require("../../../colors")
local json = require("../../../../tools/json")
local Color = require("../../../../src/core/arc/graphics/Color")
local Mathf = require("../../../../src/core/arc/math/Mathf")
local Num = require("../../../../src/core/java/Num")
local Obj = require("../../../../src/core/java/Obj")
local Vec3 = require("../../../../src/core/arc/math/geom/Vec3")

local vectors = json.decode(fs.readFile("data/upstream/vectors/color.json"))

local types: { [string]: calls.Type } = table.clone(colors.types)
types.T = {
	decode = function(v: any): any
		return Vec3.new(calls.float(v[1]), calls.float(v[2]), calls.float(v[3]))
	end,
}

local hooks = {
	["@seed"] = function(seed: number)
		Mathf.rand:setSeed(seed)
	end,
}

-- What the vectors don't call, and the test that covers each instead.
local ELSEWHERE = {
	__index = "the metatable",
	__tostring = "the chaining test below",
}

return {
	["every method and static gives Java's result, bit for bit"] = function()
		local failures, covered = calls.replay(Color, vectors.calls, { types = types, hooks = hooks })
		assert.equal(#failures, 0, calls.summary(failures))

		local missing = {}
		for name in Color do
			if not covered[name] and not ELSEWHERE[name] then
				table.insert(missing, name)
			end
		end
		table.sort(missing)
		assert.none(missing, "Color names the vectors never call")
	end,

	["the methods that change a color return it, so calls chain"] = function()
		local c = Color.new(0.5, 0.5, 0.5, 1)
		for _, step in
			{
				function()
					return c:set(Color.red)
				end,
				function()
					return c:mul(0.5)
				end,
				function()
					return c:add(0.1, 0.1, 0.1)
				end,
				function()
					return c:lerp(Color.blue, 0.5)
				end,
				function()
					return c:aFloat(0.5)
				end,
				function()
					return c:hue(90)
				end,
				function()
					return c:rgba8888(0x11223344)
				end,
				function()
					return c:setInt(0x11223344)
				end,
				function()
					return c:fromHsv({ 10, 0.5, 0.5 })
				end,
			}
		do
			assert.truthy(rawequal(step(), c), "returns its receiver")
		end
		local target = Color.new()
		assert.truthy(rawequal(c:write(target), target), "write returns its target")
		assert.truthy(rawequal(Color.HSVtoRGB(10, 50, 50, target), target), "HSVtoRGB into a target returns it")
		assert.equal(tostring(Color.new(0x0a0b0c0d)), "0a0b0c0d", "__tostring is toString")
		assert.equal(Obj.toString(Color.orange), "ffa500ff", "and Obj.toString reads it")
	end,

	["the setters that share a field's name are rFloat, gFloat, bFloat and aFloat, and set them unclamped"] = function()
		local c = Color.new():rFloat(2):gFloat(-1):bFloat(0.25):aFloat(3)
		assert.equal({ c.r, c.g, c.b, c.a }, { 2, -1, 0.25, 3 })
		assert.equal(c:clamp().r, 1)
	end,

	["equals and hashCode are Java's: a Color equals a Color that packs the same, and Obj uses them"] = function()
		assert.truthy(Obj.equals(Color.new(0.5, 0, 0, 1), Color.new(0.501, 0, 0, 1)), "both pack to 7f")
		assert.truthy(not Obj.equals(Color.white, Color.black))
		assert.truthy(not Obj.equals(Color.white, "ffffffff"), "a string is no Color")
		assert.truthy(not Color.white:equals(nil))
		assert.truthy(Color.white:equals(Color.white), "itself")
		assert.truthy(not Color.white:equals({}), "a table that isn't a Color")
		assert.equal(Obj.hashCode(Color.white), Color.white:hashCode())
	end,

	["edges the calls miss: muli's blue at 254, a component past 255 in bits, randHue's alpha"] = function()
		assert.equal(Color.muliInt(0xfe00, 0xff00), 0xfe00, "254 * 255 / 255 is 254")
		assert.equal(Color.muliInt(-16843010, -1), -16843010, "every channel at 254, as an int")
		local f = Num.f32(259 / 255)
		assert.equal(Color.toDoubleBitsInt(259, 259, 259, 259), Color.toDoubleBits(f, f, f, f))
		local c = Color.new(0.5, 0.5, 0.5, 0.25)
		assert.equal(c:randHue().a, 1, "randHue sets alpha too")
	end,

	["toFloatBits packs what abgr does, in range, a float to either side of each byte, and out of range"] = function()
		-- toFloatBits has a way of its own for a color in range; abgr is held to Java above.
		local values = { 0, 1, -0.5, -1, 1.5, 2.5, 300, 0 / 0 }
		for byte = 1, 255 do
			local value = Num.f32(byte / 255)
			local bits = Num.floatToRawIntBits(value)
			for step = -1, 1 do
				table.insert(values, Num.intBitsToFloat(bits + step))
			end
		end
		local c = Color.new()
		for i, value in values do
			for channel = 1, 4 do
				local parts = { 0.25, 0.5, 0.75, values[#values + 1 - i] }
				parts[channel] = value
				c.r, c.g, c.b, c.a = parts[1], parts[2], parts[3], parts[4]
				assert.equal(
					Num.floatToRawIntBits(c:toFloatBits()),
					Num.floatToRawIntBits(Color.intToFloatColor(Color.abgr(c))),
					`{c.r}, {c.g}, {c.b}, {c.a}`
				)
			end
		end
	end,

	["the overloads Luau can't tell apart by type error rather than guess"] = function()
		assert.errors(function()
			Color.new():set(0x11223344)
		end, "Color.set(int rgba) is setInt")
		assert.errors(function()
			Color.valueOf("#12")
		end, "StringIndexOutOfBoundsException")
	end,

	["the named statics are shared tables, made once"] = function()
		assert.truthy(rawequal(Color.white, Color.white))
		assert.truthy(getmetatable(Color.maroon) == Color)
		assert.equal(Color.whiteFloatBits, Color.white:toFloatBits())
		assert.equal(Color.clearRgba, 0)
		local copy = Color.white:cpy()
		assert.truthy(not rawequal(copy, Color.white) and Obj.equals(copy, Color.white))
	end,
}
