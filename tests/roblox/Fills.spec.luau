--!strict
-- Rodustry: original file (GPL-3.0).
-- The planet view's filled sectors (roblox/client/render/Fills): no gap between two, and no pixel that has two.
local assert = require("../assert")
local host = require("./host")
local pixels = require("./pixels")
local Rand: any = require("../../src/core/arc/math/Rand")

-- Black, seven tenths of it, as a draw list has it: PlanetDialog's shadowColor.
local DARK = 0xb2000000
local ALPHA = 179

local function setup(): (any, any)
	local world = host.new()
	local service = pixels.service()
	world.services.AssetService = service
	return world.load("roblox/client/render/Fills").new(), service
end

type Corner = { number }

-- A grid of corners that are off their places, and the sectors between them: fans around their middles.
local function sectors(side: number, seed: number): { { Corner } }
	local rand = Rand.new(seed)
	local corners: { { Corner } } = {}
	for x = 0, 8 do
		corners[x] = {}
		for y = 0, 8 do
			corners[x][y] = {
				20 + (x + (rand:randomInt(1000) / 1000 - 0.5) * 0.6) * side,
				20 + (y + (rand:randomInt(1000) / 1000 - 0.5) * 0.6) * side,
			}
		end
	end
	local out: { { Corner } } = {}
	for x = 0, 7 do
		for y = 0, 7 do
			table.insert(out, { corners[x][y], corners[x + 1][y], corners[x + 1][y + 1], corners[x][y + 1] })
		end
	end
	return out
end

local function draw(fills: any, all: { { Corner } }, color: number, backwards: boolean?): any
	fills:begin()
	for _, corners in all do
		local x, y = 0, 0
		for _, corner in corners do
			x += corner[1] / #corners
			y += corner[2] / #corners
		end
		for i = 1, #corners do
			local a, b = corners[i], corners[i % #corners + 1]
			if backwards then
				a, b = b, a
			end
			fills:add(a[1], a[2], b[1], b[2], x, y, color)
		end
	end
	return fills:finish(0, 0, 2000, 2000)
end

-- The alphas in a box of the screen, from the bottom left, by how many pixels of the image have them.
local function alphas(placed: any, left: number, bottom: number, right: number, top: number): { [number]: number }
	local image = placed.image
	local coarse = placed.width / image.Size.X
	local out: { [number]: number } = {}
	for y = 0, image.Size.Y - 1 do
		for x = 0, image.Size.X - 1 do
			local sx = placed.x - placed.width / 2 + (x + 0.5) * coarse
			local sy = placed.y + placed.height / 2 - (y + 0.5) * coarse
			if sx > left and sx < right and sy > bottom and sy < top then
				local _, _, _, alpha = pixels.at(image, x, y)
				out[alpha] = (out[alpha] or 0) + 1
			end
		end
	end
	return out
end

return {
	["between two sectors there is no gap, and no pixel is darker than another"] = function()
		for seed = 1, 6 do
			local fills = setup()
			-- Inside of all their outer edges.
			local placed = draw(fills, sectors(37.3, seed), DARK, seed % 2 == 0)
			local found = alphas(placed, 40, 40, 20 + 37.3 * 7.5, 20 + 37.3 * 7.5)
			assert.truthy(found[ALPHA] > 60000)
			found[ALPHA] = nil
			assert.equal(found, {})
			assert.equal({ placed.width, placed.image.Size.X }, { 320, 320 })
		end
	end,

	["on a large planet a pixel of the image is several of the screen's"] = function()
		local fills = setup()
		local placed = draw(fills, sectors(110, 3), DARK)
		assert.equal({ placed.image.Size.X, placed.width }, { 512, 1024 })
		local found = alphas(placed, 80, 80, 840, 840)
		found[ALPHA] = nil
		assert.equal(found, {})
	end,

	["it is where the triangles are, and cut to the box"] = function()
		local fills = setup()
		fills:begin()
		fills:add(100, 50, 140, 50, 100, 90, DARK)
		local placed = fills:finish(0, 0, 2000, 2000)
		assert.equal({ placed.x - placed.width / 2, placed.y + placed.height / 2 }, { 100, 90 })
		-- The right angle is at the bottom left.
		local function alpha(x: number, y: number): number
			local _, _, _, a = pixels.at(placed.image, x, y)
			return a
		end
		assert.equal({ alpha(0, 39), alpha(37, 39), alpha(39, 0), alpha(0, 1) }, { ALPHA, ALPHA, 0, ALPHA })
		fills:begin()
		fills:add(100, 50, 140, 50, 100, 90, DARK)
		placed = fills:finish(110, 0, 2000, 60)
		assert.equal({ placed.x - placed.width / 2, placed.y + placed.height / 2 }, { 110, 60 })
		assert.equal(alpha(0, 0), ALPHA)
		fills:begin()
		fills:add(100, 50, 140, 50, 100, 90, DARK)
		assert.equal(fills:finish(500, 500, 600, 600), nil)
	end,

	["one color over another is what blending makes of them"] = function()
		local fills = setup()
		fills:begin()
		fills:add(0, 0, 60, 0, 0, 60, 0xfe0000ff)
		fills:add(0, 0, 60, 0, 0, 60, 0x80ff0000)
		local placed = fills:finish(0, 0, 100, 100)
		local red, green, blue, alpha = pixels.at(placed.image, 2, 55)
		assert.near(red, 127, 1)
		assert.equal(green, 0)
		assert.near(blue, 128, 1)
		assert.equal(alpha, 255)
	end,

	["one that is under another shows beside it, and it is told where there is any"] = function()
		local fills = setup()
		fills:begin()
		fills:add(0, 0, 60, 0, 0, 60, DARK)
		fills:add(0, 0, 90, 0, 0, 90, 0xfe0000ff, true)
		local placed = fills:finish(0, 0, 100, 100)
		local function color(x: number, y: number): { number }
			return { pixels.at(placed.image, x, placed.height - 1 - y) }
		end
		local up = 90 - placed.height
		assert.equal(color(2, 5 - up), { 0, 0, 0, ALPHA })
		assert.equal(color(70, 5 - up), { 255, 0, 0, 255 })
		assert.equal({ fills:covers(2, 5), fills:covers(70, 5), fills:covers(80, 80) }, { true, true, false })
		assert.equal(fills:covers(500, 5), false)
		fills:begin()
		assert.equal(fills:finish(0, 0, 100, 100), nil)
		assert.equal(fills:covers(2, 5), false)
	end,

	["the image is written only when something changed, and goes when it is let go of"] = function()
		local fills, service = setup()
		local all = sectors(30, 1)
		local placed = draw(fills, all, DARK)
		local writes = placed.image.writes
		draw(fills, all, DARK)
		assert.equal(placed.image.writes, writes)
		all[1][1][1] += 1
		assert.equal(draw(fills, all, DARK).image, placed.image)
		assert.equal(placed.image.writes, writes + 1)
		assert.equal(draw(fills, {}, DARK), nil)
		assert.equal(service.count(), 1)
		fills:free()
		assert.equal(service.count(), 0)
		-- With no memory there is none, and it isn't asked for each frame.
		service.memory = 0
		assert.equal(draw(fills, all, DARK), nil)
		service.memory = nil
		assert.equal(draw(fills, all, DARK), nil)
		fills:free()
		assert.truthy(draw(fills, all, DARK) ~= nil)
	end,
}
