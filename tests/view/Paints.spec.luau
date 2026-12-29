--!strict
-- Rodustry: original file (GPL-3.0).
-- The painted skins of units and turrets (src/view/Paints): what a sprite's pixels become, which sprites are painted, and that the
-- draw list has the painted ones where there are any.
local Core: any = require("../../src/core/arc/Core")
local DrawList = require("../../src/view/DrawList")
local Paints = require("../../src/view/Paints")
local Skins = require("../../src/net/Skins")
local Texture: any = require("../../src/core/arc/graphics/Texture")
local assert = require("../assert")
local keep = require("../keep")

local skins = Skins.check({
	gray = { colors = { "000000", "ffffff" } },
	red = { colors = { "400000", "ff0000" } },
	all = { colors = { "000000", "000000" }, pattern = "hive", paint = { "00ff00" }, glows = true },
})

local function pixels(colors: { { number } }): buffer
	local out = buffer.create(#colors * 4)
	for i, color in colors do
		for n = 1, 4 do
			buffer.writeu8(out, (i - 1) * 4 + n - 1, color[n])
		end
	end
	return out
end

local function at(data: buffer, i: number): { number }
	local out = {}
	for n = 0, 3 do
		out[n + 1] = buffer.readu8(data, i * 4 + n)
	end
	return out
end

-- Paints whose images come when `come` is called.
local function waiting(): (any, { () -> () }, { string })
	local waits: { () -> () }, asked = {}, {}
	local paints = Paints.new(skins, function(region: any, ready: (any) -> ())
		table.insert(asked, region.texture.name)
		assert.equal({ region.u, region.v, region.u2, region.v2 }, { 0, 0, 1, 1 })
		table.insert(waits, function()
			ready(
				if string.find(region.texture.name, "none")
					then nil
					else { data = pixels({ { 90, 90, 90, 255 } }), width = 1, height = 1 }
			)
		end)
	end, function(width: number, height: number, data: buffer, ready: (any) -> ())
		ready({ width = width, height = height, data = data })
	end)
	return paints, waits, asked
end

return keep({ Core }, {
	["a sprite's brightness goes along the skin's colors, and what is strong keeps its own"] = function()
		local data = pixels({
			{ 0, 0, 0, 255 },
			{ 255, 255, 255, 200 },
			{ 125, 125, 125, 255 },
			{ 10, 20, 30, 0 },
			{ 255, 40, 20, 255 },
		})
		local gray = Paints.painted(data, 5, 1, skins.gray)
		assert.equal(at(gray, 0), { 0, 0, 0, 255 })
		assert.equal(at(gray, 1), { 255, 255, 255, 200 })
		local middle = at(gray, 2)
		assert.truthy(middle[1] > 100 and middle[1] < 150 and middle[1] == middle[2] and middle[2] == middle[3])
		-- What is clear is as it was, and so is a color that says something.
		assert.equal(at(gray, 3), { 10, 20, 30, 0 })
		assert.equal(at(gray, 4), { 255, 40, 20, 255 })
		assert.equal(at(Paints.painted(data, 5, 1, skins.red), 1), { 255, 0, 0, 200 })
		assert.equal(at(data, 1), { 255, 255, 255, 200 })
	end,

	["a pattern goes over the middle and not over the outline, the same each time, and none over what is calm"] = function()
		local colors = {}
		for i = 1, 1024 do
			colors[i] = if i <= 32 then { 40, 40, 45, 255 } else { 140, 140, 140, 255 }
		end
		local data = pixels(colors)
		for _, pattern in Skins.PATTERNS do
			local skin =
				Skins.check({ one = { colors = { "000000", "000000" }, pattern = pattern, paint = { "00ff00" } } }).one
			local rests = 0
			local painted = Paints.painted(data, 32, 32, skin, false, function()
				rests += 1
			end)
			assert.equal(rests, 32)
			local green = 0
			for i = 0, 1023 do
				local color = at(painted, i)
				assert.truthy(color[1] == 0 and color[3] == 0, pattern)
				if color[2] > 0 then
					green += 1
					assert.truthy(i >= 32, pattern)
				end
			end
			assert.truthy(green > 50 and green < 992, `{pattern}: {green}`)
			assert.equal(buffer.tostring(Paints.painted(data, 32, 32, skin)), buffer.tostring(painted))
			assert.equal(at(Paints.painted(data, 32, 32, skin, true), 500), { 0, 0, 0, 255 })
		end
	end,

	["cells, heat, shadows and the like stay as they are"] = function()
		for _, name in { "dagger", "dagger-leg", "large-weapon", "block-2", "ripple", "duo-barrel-l", "atrax-foot" } do
			assert.equal(Paints.takes(name), true, name)
		end
		for _, name in
			{
				"dagger-cell",
				"ripple-heat",
				"wave-liquid",
				"circle-shadow",
				"circle",
				"white",
				"error",
				"item-copper",
				"laser",
			}
		do
			assert.equal(Paints.takes(name), false, name)
		end
		assert.equal(Paints.calm("block-3"), true)
		assert.equal(Paints.calm("ripple"), false)
	end,

	["a sprite is asked for once, is as it was until it is painted, and is asked for again if there was none"] = function()
		local paints, waits, asked = waiting()
		assert.equal(paints:of("nothing"), nil)
		local paint = paints:of("red")
		assert.equal(paints:of("red"), paint)
		local dagger, none = Texture.new("dagger", 1, 1), Texture.new("none", 1, 1)
		assert.equal(paint.of[dagger], false)
		assert.equal(paint.of[dagger], false)
		assert.equal(paint.of[none], false)
		assert.equal(paint.of[Texture.new("dagger-cell", 1, 1)], false)
		assert.equal(asked, { "dagger", "none" })
		assert.equal(paint.version, 0)
		for _, come in waits do
			come()
		end
		assert.equal(paint.version, 1)
		local shown = paint.of[dagger]
		assert.equal({ shown.name, shown.width, shown.height }, { "dagger", 1, 1 } :: { any })
		assert.truthy(shown.object ~= nil)
		assert.equal(at(shown.object.data, 0)[2], 0)
		-- What was made isn't painted again.
		assert.equal(paint.of[shown], false)
		assert.equal(#asked, 2)
		paints:retry()
		assert.equal(paint.of[none], false)
		assert.equal(paint.of[dagger], shown)
		assert.equal(asked, { "dagger", "none", "none" })
	end,

	["of a sprite with clear edges only the rest is read, and the image is as large as before"] = function()
		local dagger = Texture.new("dagger", 4, 3)
		local before, asked, made = Core.atlas, nil :: any, nil :: any
		Core.atlas = {
			find = function(_: any, name: string): any
				assert.equal(name, "dagger")
				return { texture = dagger, u = 0.25, v = 1 / 3, u2 = 0.75, v2 = 2 / 3 }
			end,
		} :: any
		local paints = Paints.new(skins, function(region: any, ready: (any) -> ())
			asked = { region.u, region.v, region.u2, region.v2 }
			ready({ data = pixels({ { 255, 255, 255, 255 }, { 255, 255, 255, 128 } }), width = 2, height = 1 })
		end, function(width: number, height: number, data: buffer, ready: (any) -> ())
			made = { width, height, data }
			ready({})
		end)
		local paint: any = paints:of("red")
		assert.equal(paint.of[dagger].width, 4)
		Core.atlas = before
		assert.equal(asked, { 0.25, 1 / 3, 0.75, 2 / 3 })
		assert.equal({ made[1], made[2] }, { 4, 3 })
		for i = 0, 11 do
			assert.equal(
				at(made[3], i),
				if i == 5 then { 255, 0, 0, 255 } elseif i == 6 then { 255, 0, 0, 128 } else { 0, 0, 0, 0 }
			)
		end
	end,

	["the draw list has the painted sprite, also of what is drawn later"] = function()
		local paints, waits = waiting()
		local paint = paints:of("red")
		local dagger = Texture.new("dagger", 1, 1)
		local region = { texture = dagger, u = 0, v = 0, u2 = 1, v2 = 1 }
		local function drawn(): { any }
			local list = DrawList.new()
			Core.batch = list
			list:begin()
			list:setSort(true)
			list:draw(region, 0, 0, 0, 0, 8, 8, 0)
			local before = DrawList.setPaint(paint)
			list:draw(region, 0, 0, 0, 0, 8, 8, 0)
			list:drawRunnable(function()
				list:draw(region, 0, 0, 0, 0, 8, 8, 0)
			end)
			assert.equal(before, nil)
			assert.equal(DrawList.setPaint(nil), paint.of)
			list:draw(region, 0, 0, 0, 0, 8, 8, 0)
			list:flush()
			local out = {}
			for i = 0, list.count - 1 do
				out[i + 1] = list:source(i)
				assert.equal(list:look(i), nil)
			end
			return out
		end
		assert.equal(drawn(), { dagger, dagger, dagger, dagger })
		waits[1]()
		local shown = paint.of[dagger]
		local after = drawn()
		assert.equal(#after, 4)
		for i, texture in { dagger, shown, shown, dagger } do
			assert.truthy(rawequal(after[i], texture), tostring(i))
		end
	end,
})
