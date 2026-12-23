--!strict
-- Rodustry: original file (GPL-3.0).
-- The floor on the screen, as images (roblox/client/render/Charts), with an AssetService whose images hold their pixels,
-- and how SpriteFrame shows them.
local assert = require("../assert")
local drawn = require("../drawn")
local host = require("./host")
local keep = require("../keep")
local newBackend = require("./backend")
local pixels = require("./pixels")
local roblox: any = require("@lune/roblox")
local Core = require("../../src/core/arc/Core") :: any
local DrawList = require("../../src/view/DrawList") :: any
local Mat = require("../../src/core/arc/math/Mat") :: any
local SpriteFrame = require("../../roblox/client/render/SpriteFrame")

local FLOOR, DEEP, WALLS = { id = 0 }, { id = 1 }, { id = 2 }

-- The tiles are drawn where Core.atlas has "wide", of which there is an image, and "half", which can't be read.
local function setup(): any
	drawn.setup()
	local world = host.new()
	local service = pixels.service()
	world.services.AssetService = service
	local assets = world.load("roblox/client/render/Assets").new()
	local texture = Core.atlas:find("wide").texture.name
	assets:add({ [texture] = { image = "rbxassetid://7", width = 64, height = 64 } })
	local Sources = world.load("roblox/client/render/Sources")
	local set: any =
		{ world = world, service = service, assets = assets, size = { 30, 30 }, walls = nil, texture = texture }
	set.charts = world.load("roblox/client/render/Charts").new(assets, Sources.new(assets), function(): any
		return set.walls
	end, function(): (number, number)
		return set.size[1], set.size[2]
	end)
	return set
end

-- A chunk as FloorRenderer caches it, with one sprite in each layer that is named.
local function newChunk(x: number, y: number, layers: { any }): { any }
	local chunk: { any } = { false, false, false }
	for _, layer in layers do
		local list = DrawList.new()
		list:begin()
		local region = Core.atlas:find("wide")
		list:draw(region, x * 240 + 100, y * 240 + 60, 4, 4, 8, 8, 0)
		list:finish()
		chunk[layer.id + 1] = { name = "list", list = list, chunk = chunk, x = x, y = y, layer = layer }
	end
	return chunk
end

-- So many of the screen's pixels to a unit, from a corner.
local function zoom(by: number, x: number?, y: number?): { number }
	return { by, 0, 0, 0, by, 0, x or 0, y or 0, 1 }
end

local BOX = { 0, 0, 10000, 10000 }

local tests = {
	["a chunk's floor is one image and its walls another, a frame after they are first seen"] = function()
		local set = setup()
		local charts = set.charts
		charts:finish()
		assert.equal(set.service.made, 0)
		-- The game makes its layers after the interface.
		set.walls = WALLS
		local chunk = newChunk(0, 0, { FLOOR, DEEP, WALLS })
		local function see(): { any }
			local out = {}
			for i = 1, 3 do
				local seen, image, x, y, width, height = charts:see(chunk[i], zoom(2, 30, 50), BOX)
				assert.equal(seen, true)
				-- The middle of the chunk is at (116, 116).
				assert.equal({ x, y, width, height }, { 262, 282, 480, 480 })
				out[i] = image or false
			end
			charts:finish()
			return out
		end
		assert.equal(see(), { false, false, false })
		local images = see()
		assert.truthy(images[1] and images[3] and images[1] ~= images[3])
		assert.equal(images[2], false)
		assert.equal(images[1].Size, roblox.Vector2.new(480, 480))
		-- Both layers of floor are on the first, at two pixels to a unit from its top left (-4, 236).
		local on = {}
		for _, draw in images[1].drawn do
			if draw[1] == "image" then
				table.insert(on, `{draw[2].X} {draw[2].Y}`)
			end
		end
		assert.equal(on, { "216 344", "216 344" })
		assert.equal(see(), images)
	end,

	["an image is as sharp as the zoom has use for"] = function()
		local set = setup()
		set.walls = WALLS
		local chunk = newChunk(0, 0, { FLOOR })
		local function side(by: number): number
			set.charts:see(chunk[1], zoom(by), BOX)
			set.charts:finish()
			local _, image = set.charts:see(chunk[1], zoom(by), BOX)
			set.charts:finish()
			return (image :: any).Size.X
		end
		local sides = {}
		for _, by in { 0.1, 0.5, 0.51, 1, 2, 3, 4, 20 } do
			table.insert(sides, side(by))
		end
		assert.equal(sides, { 120, 120, 240, 240, 480, 960, 960, 960 })
		-- One of each, and no more than one stays, after the frame that may still show the last.
		set.charts:finish()
		local sizes = {}
		for image in set.service.images do
			table.insert(sizes, image.Size.X)
		end
		table.sort(sizes)
		-- The other is the pixels of the sprite's texture, and its part of them.
		assert.equal(sizes[#sizes], 960)
		assert.truthy(sizes[#sizes - 1] <= 64)
	end,

	["an image goes a frame after another took its place, and all of them when the floor isn't seen"] = function()
		local set = setup()
		set.walls = WALLS
		local charts, live = set.charts, set.service.images
		local function see(chunk: any): any
			local _, image = charts:see(chunk[1], zoom(1), BOX)
			charts:finish()
			return image
		end
		local chunk = newChunk(0, 0, { FLOOR })
		see(chunk)
		local first = see(chunk)
		-- A tile changed: the image shows until the next is there, and is on the screen for the rest of that frame.
		chunk = newChunk(0, 0, { FLOOR })
		assert.equal(see(chunk), first)
		assert.equal(live[first], true)
		local second = see(chunk)
		assert.truthy(second ~= first)
		assert.equal(live[first], nil)
		assert.equal(live[second], true)

		for _ = 1, 119 do
			charts:finish()
		end
		assert.equal(live[second], true)
		charts:finish()
		charts:finish()
		assert.equal(live[second], nil)
		assert.equal(see(chunk), nil)
		assert.truthy(see(chunk) ~= nil)
	end,

	["only chunks in the view are made, and few stay that aren't"] = function()
		local set = setup()
		set.walls, set.size = WALLS, { 900, 30 }
		local chunks = {}
		for x = 0, 29 do
			chunks[x + 1] = newChunk(x, 0, { FLOOR })
		end
		local function see(from: number, frames: number): number
			for _ = 1, frames do
				for _, chunk in chunks do
					-- The view is two chunks wide, at half a pixel to a unit.
					set.charts:see(chunk[1], zoom(0.5, 10 - from * 120, 0), { 10, 0, 240, 100 })
				end
				set.charts:finish()
			end
			local images = 0
			for image in set.service.images do
				images += if image.Size.X == 120 then 1 else 0
			end
			return images
		end
		assert.equal(see(0, 5), 2)
		for from = 2, 26, 2 do
			see(from, 5)
		end
		assert.equal(see(28, 5), 16)
	end,

	["what can't be an image is left to its sprites"] = function()
		local set = setup()
		set.walls = WALLS
		local chunk = newChunk(0, 0, { FLOOR })
		-- Turned, mirrored.
		assert.equal(set.charts:see(chunk[1], { 0, 1, 0, -1, 0, 0, 0, 0, 1 }, BOX), false)
		assert.equal(set.charts:see(chunk[1], { -1, 0, 0, 0, 1, 0, 0, 0, 1 }, BOX), false)
		assert.equal(set.charts:see(chunk[1], { 1, 0, 0, 0, -1, 0, 0, 0, 1 }, BOX), false)
		-- With no memory.
		set.service.memory = 0
		assert.equal(set.charts:see(chunk[1], zoom(1), BOX), true)
		set.charts:finish()
		assert.equal(set.charts:see(chunk[1], zoom(1), BOX), false)
		set.charts:finish()
		-- Another pack of images may bring one that was missing: all is made anew.
		set.service.memory = nil
		set.assets:add({ other = { image = "rbxassetid://8", width = 8, height = 8 } })
		set.charts:see(chunk[1], zoom(1), BOX)
		set.charts:finish()
		assert.equal(set.charts:see(chunk[1], zoom(1), BOX), true)
		set.charts:finish()
		local seen, image = set.charts:see(chunk[1], zoom(1), BOX)
		assert.equal({ seen, image ~= nil }, { true, true })
	end,

	["a frame shows them where the transform has them, cut to the scissor, in the order of the steps"] = function()
		local list = drawn.setup()
		local backend = newBackend()
		function backend.setCut(_self: any, sprite: any, left: number, bottom: number, right: number, top: number)
			sprite.cut = { left, bottom, right, top }
		end
		local ground, walls = { Size = 1 }, { Size = 2 }
		local calls: { any } = {}
		local answers: { [any]: { any } } = {
			[FLOOR] = { true, ground, 50, 50, 40, 40 },
			-- It is on the way.
			[DEEP] = { true, nil, 0, 0, 0, 0 },
			[WALLS] = { true, walls, 50, 50, 40, 40 },
		}
		local sprites = SpriteFrame.new(backend, {
			charts = {
				see = function(_self: any, step: any, transform: { number }, box: { number }): ...any
					table.insert(calls, { step.layer, transform[1], table.concat(box, " ") })
					return table.unpack(answers[step.layer], 1, 6)
				end,
			} :: any,
		})
		local chunk = newChunk(0, 0, { FLOOR, DEEP, WALLS })
		local function frame(scissor: any?): { any }
			table.clear(calls)
			list:begin()
			list:setTransform(Mat.new():set(zoom(3)))
			list:call(scissor or { name = "scissor" })
			for i = 1, 3 do
				list:call(chunk[i])
			end
			list:finish()
			sprites:show(list, 0, 0, 400, 300)
			local shown = backend.visible()
			table.sort(shown, function(a: any, b: any): boolean
				return a.level < b.level
			end)
			return shown
		end
		local shown = frame()
		assert.equal(#shown, 2)
		assert.equal({ shown[1].look.object, shown[2].look.object }, { ground, walls })
		assert.truthy(shown[1].level < shown[2].level)
		assert.equal({ shown[1].x, shown[1].y, shown[1].width, shown[1].height }, { 50, 50, 40, 40 })
		assert.equal(calls, { { FLOOR, 3, "0 0 400 300" }, { DEEP, 3, "0 0 400 300" }, { WALLS, 3, "0 0 400 300" } })

		-- The scissor's left edge goes through the middle.
		shown = frame({ name = "scissor", x = 50, y = 0, width = 100, height = 100 })
		assert.equal(#shown, 2)
		assert.equal(shown[1].cut, { 0.5, 0, 0, 0 })
		assert.equal(calls[1][3], "50 0 150 100")
		assert.equal(#frame({ name = "scissor", x = 80, y = 0, width = 100, height = 100 }), 0)

		-- One without an image: its sprites, as any list that is kept.
		answers[FLOOR] = { false, nil, 0, 0, 0, 0 }
		shown = frame()
		assert.equal(#shown, 2)
		assert.equal({ shown[1].look.kind, shown[1].look.object }, { "image", nil })
	end,
}

return keep({ Core }, tests)
