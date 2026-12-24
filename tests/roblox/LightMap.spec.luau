--!strict
-- Rodustry: original file (GPL-3.0).
-- The picture of the lights in the dark (roblox/client/render/LightMap), against upstream's light buffer and light.frag
-- worked out cell by cell.
local assert = require("../assert")
local LightMap = require("../../roblox/client/render/LightMap")
local Rand = require("../../src/core/arc/math/Rand") :: any

type Pixel = { number }

-- The picture's pixel over a place in the world.
local function at(map: any, x: number, y: number): Pixel
	local column, row = (x - map.x) // map.cell, (y - map.y) // map.cell
	assert.truthy(column >= 0 and column < map.columns and row >= 0 and row < map.rows, "off the picture")
	local i = ((map.rows - 1 - row) * map.columns + column) * 4
	return {
		buffer.readu8(map.pixels, i),
		buffer.readu8(map.pixels, i + 1),
		buffer.readu8(map.pixels, i + 2),
		buffer.readu8(map.pixels, i + 3),
	}
end

local function packed(r: number, g: number, b: number, a: number): number
	return r + g * 256 + b * 65536 + a * 16777216
end

-- How bright circle-shadow is so far from its middle, of its radius: its alphas at each eighth.
local SPRITE = { 255, 254, 244, 224, 184, 128, 64, 23, 1 }

return {
	["covers the box, on the world's cells"] = function()
		local map = LightMap.new()
		for _, box in
			{
				{ 0, 0, 480, 270 },
				{ 0, 0, 640, 270 },
				{ -35.5, 12.25, 444.5, 282.25 },
				{ 100, 100, 130, 130 },
				{ 0, 0, 1920, 1080 },
			}
		do
			map:start(box[1], box[2], box[3], box[4])
			map:write(0, 0, 0, 0.5)
			assert.equal(map.x % map.cell, 0)
			assert.equal(map.y % map.cell, 0)
			assert.truthy(map.x + map.cell / 2 <= box[1] and map.y + map.cell / 2 <= box[2])
			assert.truthy(map.x + (map.columns - 0.5) * map.cell >= box[3])
			assert.truthy(map.y + (map.rows - 0.5) * map.cell >= box[4])
			assert.truthy(map.columns <= 1024 and map.rows <= 1024)
			assert.equal(buffer.len(map.pixels), map.columns * map.rows * 4)
		end
		assert.equal(map.cell, 32)
	end,

	["reaches beside the box as far as the camera may go, with cells as large as without"] = function()
		local map = LightMap.new()
		for _, box in { { 0, 0, 480, 270 }, { -35.5, 12.25, 444.5, 282.25 }, { 0, 0, 1000, 560 } } do
			map:start(box[1], box[2], box[3], box[4])
			local cell = map.cell
			for _, beside in { 3, 40, 130 } do
				map:start(box[1], box[2], box[3], box[4], beside)
				map:write(0, 0, 0, 0.5)
				assert.equal(map.cell, cell)
				assert.truthy(map.x + cell / 2 <= box[1] - beside and map.y + cell / 2 <= box[2] - beside)
				assert.truthy(map.x + (map.columns - 0.5) * cell >= box[3] + beside)
				assert.truthy(map.y + (map.rows - 0.5) * cell >= box[4] + beside)
			end
		end
	end,

	["is the ambient color where there is no light"] = function()
		local map = LightMap.new()
		map:start(0, 0, 200, 100)
		map:write(0.2, 0.4, 0.6, 0.8)
		for i = 0, map.columns * map.rows - 1 do
			assert.equal(buffer.readu32(map.pixels, i * 4), packed(51, 102, 153, 204))
		end
	end,

	["a glow fades as upstream's sprite does"] = function()
		local map = LightMap.new()
		map:start(0, 0, 400, 400)
		-- On a cell's middle.
		map:glow(204, 204, 1024, 1024, 0, packed(255, 255, 255, 254))
		map:write(0, 0, 0, 1)
		for i = 0, 2 do
			local alpha = at(map, 204 + i * 64, 204)[4]
			assert.near(255 - alpha, SPRITE[i + 1], 10, `an eighth times {i}`)
		end
		map:start(0, 0, 400, 400)
		map:glow(204, 204, 256, 256, 0, packed(255, 255, 255, 254))
		map:write(0, 0, 0, 1)
		for i = 0, 7 do
			assert.near(255 - at(map, 204 + i * 16, 204)[4], SPRITE[i + 1], 11, `an eighth times {i}`)
			assert.near(255 - at(map, 204, 204 - i * 16)[4], SPRITE[i + 1], 11, `an eighth times {i}, down`)
		end
		assert.equal(at(map, 204 + 136, 204)[4], 255)
	end,

	["a turned glow is as wide as its box"] = function()
		local map = LightMap.new()
		map:start(0, 0, 400, 400)
		map:glow(204, 204, 256, 64, 90, packed(255, 0, 0, 254))
		map:write(0, 0, 0, 1)
		assert.truthy(at(map, 204, 204 + 64)[4] < 200)
		assert.equal(at(map, 204 + 40, 204)[4], 255)
		map:start(0, 0, 400, 400)
		map:glow(204, 204, 256, 64, 45, packed(255, 0, 0, 254))
		map:write(0, 0, 0, 1)
		assert.truthy(at(map, 204 + 48, 204 + 48)[4] < 200)
		assert.equal(at(map, 204 + 48, 204 - 48)[4], 255)
	end,

	["a line glows on both sides of it, and past its ends"] = function()
		local map = LightMap.new()
		map:start(0, 0, 400, 400)
		map:line(100, 204, 300, 204, 40, packed(0, 0, 255, 254))
		map:write(0, 0, 0, 1)
		assert.truthy(at(map, 204, 204)[4] < 3)
		local side = at(map, 204, 204 + 24)[4]
		assert.equal(at(map, 204, 204 - 24)[4], side)
		assert.truthy(side > 60 and side < 220)
		assert.truthy(at(map, 300 + 24, 204)[4] < 255)
		assert.equal(at(map, 300 + 48, 204)[4], 255)
		assert.equal(at(map, 204, 204 + 48)[4], 255)
		-- One of no length is a round glow.
		map:start(0, 0, 400, 400)
		map:line(204, 204, 204, 204, 40, packed(0, 0, 255, 254))
		map:write(0, 0, 0, 1)
		assert.equal(at(map, 204 + 24, 204)[4], at(map, 204, 204 + 24)[4])
		assert.truthy(at(map, 204, 204)[4] < 3)
	end,

	["lights blend as upstream's do: each color over the last, and the most alpha"] = function()
		local rand = Rand.new(5)
		local map = LightMap.new()
		for case = 1, 30 do
			map:start(0, 0, 160, 160)
			-- Quads that cover it all are as bright everywhere.
			local r, g, b, a = 0, 0, 0, 0
			for _ = 1, rand:randomInt(0, 4) do
				local cr, cg, cb, ca =
					rand:randomInt(0, 255), rand:randomInt(0, 255), rand:randomInt(0, 255), rand:randomInt(0, 127) * 2
				if rand:chance(0.5) then
					map:quad(-900, -900, -900, 900, 900, 900, 900, -900, packed(cr, cg, cb, ca))
				else
					map:quad(-900, -900, 900, -900, 900, 900, -900, 900, packed(cr, cg, cb, ca))
				end
				local alpha = ca / 254
				r, g, b =
					cr / 255 * alpha + r * (1 - alpha),
					cg / 255 * alpha + g * (1 - alpha),
					cb / 255 * alpha + b * (1 - alpha)
				a = math.max(a, alpha)
			end
			local ambient = { rand:random(1), rand:random(1), rand:random(1), rand:random(1) }
			map:write(ambient[1], ambient[2], ambient[3], ambient[4])
			-- light.frag: vec4(mix(u_ambient.rgb, color.rgb, color.a), u_ambient.a - color.a), clamped.
			local wanted = {
				ambient[1] * (1 - a) + r * a,
				ambient[2] * (1 - a) + g * a,
				ambient[3] * (1 - a) + b * a,
				ambient[4] - a,
			}
			for _, place in { { 4, 4 }, { 80, 120 }, { 156, 4 } } do
				local pixel = at(map, place[1], place[2])
				for i, value in wanted do
					assert.near(pixel[i], math.clamp(value, 0, 1) * 255, 0.51, `case {case}, {i}`)
				end
			end
		end
	end,

	["whatever its shape and turn, each cell has what its middle's place in the light gives"] = function()
		local rand = Rand.new(11)
		local map = LightMap.new()
		-- The sprite's alpha so far from the middle, of its radius, by the formula the picture has it from.
		local function glow(far: number): number
			return if far < 1 then math.cos(math.pi / 2 * far ^ 1.45) ^ 2 else 0
		end
		for case = 1, 60 do
			local left, bottom = rand:random(-300, 300), rand:random(-300, 300)
			-- A few sizes in turn, so that a picture is used again, and isn't.
			local across = 160 + case % 3 * 120
			map:start(left, bottom, left + across, bottom + 160)
			local x, y = left + rand:random(across), bottom + rand:random(160)
			local color = packed(255, 255, 255, 254)
			local want: (px: number, py: number) -> number
			if case % 3 == 0 then
				local w, h, turn = rand:random(20, 200), rand:random(20, 200), rand:random(360)
				map:glow(x, y, w, h, turn, color)
				local cos, sin = math.cos(math.rad(turn)), math.sin(math.rad(turn))
				want = function(px: number, py: number): number
					local dx, dy = px - x, py - y
					local u, v = (dx * cos + dy * sin) / (w / 2), (-dx * sin + dy * cos) / (h / 2)
					return glow(math.sqrt(u * u + v * v))
				end
			elseif case % 3 == 1 then
				local turn, long, wide = math.rad(rand:random(360)), rand:random(10, 150), rand:random(8, 60)
				local ax, ay = math.cos(turn), math.sin(turn)
				map:line(x, y, x + ax * long, y + ay * long, wide, color)
				want = function(px: number, py: number): number
					local along = (px - x) * ax + (py - y) * ay
					local off = (py - y) * ax - (px - x) * ay
					local past = math.max(-along, along - long, 0)
					return glow(math.sqrt(off * off + past * past) / wide)
				end
			else
				local turn, long, wide = math.rad(rand:random(360)), rand:random(10, 150), rand:random(8, 60)
				local ax, ay = math.cos(turn), math.sin(turn)
				local x2, y2 = x + ax * long, y + ay * long
				map:quad(x, y, x2, y2, x2 - ay * wide, y2 + ax * wide, x - ay * wide, y + ax * wide, color)
				want = function(px: number, py: number): number
					local along = (px - x) * ax + (py - y) * ay
					local off = (py - y) * ax - (px - x) * ay
					return if along > 0 and along < long and off > 0 and off < wide then 1 else 0
				end
			end
			map:write(0, 0, 0, 1)
			for column = 0, map.columns - 1 do
				for row = 0, map.rows - 1 do
					local px, py = map.x + (column + 0.5) * map.cell, map.y + (row + 0.5) * map.cell
					local alpha = 1 - at(map, px, py)[4] / 255
					if math.abs(alpha - want(px, py)) > 0.03 then
						error(`case {case}: {alpha} at {px}, {py}, not {want(px, py)}`)
					end
				end
			end
		end
	end,

	["a quad lights only what it covers"] = function()
		local map = LightMap.new()
		map:start(0, 0, 160, 160)
		map:quad(40, 40, 40, 80, 120, 80, 120, 40, packed(255, 255, 255, 254))
		map:write(0, 0, 0, 1)
		for x = 4, 156, 8 do
			for y = 4, 156, 8 do
				local inside = x > 40 and x < 120 and y > 40 and y < 80
				assert.equal(at(map, x, y)[4], if inside then 0 else 255, `{x}, {y}`)
			end
		end
	end,

	["lights off the picture, and ones without a size or an alpha, change nothing"] = function()
		local map = LightMap.new()
		map:start(0, 0, 160, 160)
		local white = packed(255, 255, 255, 254)
		map:glow(5000, 80, 100, 100, 0, white)
		map:glow(80, -5000, 100, 100, 0, white)
		map:glow(80, 80, 0, 100, 0, white)
		map:glow(80, 80, 100, 100, 0, packed(255, 255, 255, 0))
		map:line(-900, -900, -800, -900, 30, white)
		map:line(0, 0, 100, 100, 0, white)
		map:quad(500, 500, 500, 600, 600, 600, 600, 500, white)
		map:write(0, 0, 0, 1)
		for i = 0, map.columns * map.rows - 1 do
			assert.equal(buffer.readu32(map.pixels, i * 4), 0xff000000)
		end
		-- The last frame's lights are gone from the next.
		map:glow(80, 80, 100, 100, 0, white)
		map:start(0, 0, 160, 160)
		map:write(0, 0, 0, 1)
		assert.equal(at(map, 80, 80)[4], 255)
	end,
}
