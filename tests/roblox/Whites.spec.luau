--!strict
-- Rodustry: original file (GPL-3.0).
-- Sprites' white shapes (roblox/client/render/Whites), which a mix color is shown with.
local assert = require("../assert")
local host = require("./host")
local pixels = require("./pixels")
local Assets = require("../../roblox/client/render/Assets")

local function setup(count: number, clock: (() -> number)?): (any, any, any)
	local world = host.new()
	if clock ~= nil then
		world.os = { clock = clock }
	end
	local service = pixels.service()
	world.services.AssetService = service
	service.world = world
	local create = service.CreateEditableImageAsync
	service.CreateEditableImageAsync = function(self: any, content: any): any
		local image = create(self, content)
		for i = 0, 32 * 32 - 1 do
			buffer.writeu32(image.data, i * 4, bit32.bor(0x302010, bit32.lshift(i % 256, 24)))
		end
		return image
	end
	local assets = Assets.new()
	for n = 1, count do
		assets:add({ [`s{n}`] = { image = `rbxassetid://{n}`, width = 32, height = 32 } })
	end
	local sources = world.load("roblox/client/render/Sources").new(assets)
	return world.load("roblox/client/render/Whites").new(sources), service, sources
end

return {
	["a sprite's part is white, as clear as it was, and made once"] = function()
		local whites, service, sources = setup(1)
		whites:get("s1", 0.25, 0, 0.75, 1)
		local image = whites:get("s1", 0.25, 0, 0.75, 1)
		assert.equal(image.Size.X, 16)
		assert.equal(image.Size.Y, 32)
		for x = 0, 15 do
			local r, g, b, a = pixels.at(image, x, 3)
			assert.equal({ r, g, b, a }, { 255, 255, 255, 3 * 32 + 8 + x })
		end
		assert.equal(#service.read, 1)
		assert.equal(service.count(), 1)
		-- The pixels that others draw with keep their colors.
		assert.equal((pixels.at(sources:get("s1", 0.25, 0, 0.75, 1), 0, 3)), 0x10)
	end,

	["it is made from pixels that are here already, and they and their colored copies stay"] = function()
		local whites, service, sources = setup(1)
		local plain = sources:get("s1", 0, 0, 1, 1)
		local red = sources:tinted("s1", 0, 0, 1, 1, 255, 0, 0, 255)
		whites:get("s1", 0, 0, 1, 1)
		local white = whites:get("s1", 0, 0, 1, 1)
		assert.equal(#service.read, 1)
		assert.equal({ pixels.at(white, 1, 0) }, { 255, 255, 255, 1 })
		assert.equal({ pixels.at(plain, 1, 0) }, { 0x10, 0x20, 0x30, 1 })
		assert.equal({ pixels.at(red, 1, 0) }, { 0x10, 0, 0, 1 })
	end,

	["it says between which colors a sprite of nearly one color is, and nothing of others"] = function()
		local whites, service = setup(2)
		local create = service.CreateEditableImageAsync
		local change: { [number]: number } = {}
		service.CreateEditableImageAsync = function(self: any, content: any): any
			local image = create(self, content)
			for at, pixel in change do
				buffer.writeu32(image.data, at * 4, pixel)
			end
			return image
		end
		-- Pixels as clear as these aren't seen, whatever they are.
		change = { [40] = 0xff40243c, [41] = 0x80181a34, [42] = 0x19ffffff, [43] = 0 }
		whites:get("s1", 0, 0, 1, 1)
		local image, range = whites:get("s1", 0, 0, 1, 1)
		assert.truthy(image ~= nil)
		assert.equal(range, { 0x10, 0x1a, 0x18, 0x3c, 0x24, 0x40 })
		assert.equal(select(2, whites:get("s1", 0, 0, 1, 1)), range)
		-- One light pixel, the last of them.
		change = { [32 * 32 - 1] = 0xffffffff }
		whites:get("s2", 0, 0, 1, 1)
		image, range = whites:get("s2", 0, 0, 1, 1)
		assert.truthy(image ~= nil)
		assert.equal(range, nil)
	end,

	["what can't be had is asked for again only once there are more images"] = function()
		local whites, service = setup(1)
		assert.equal(whites:get("none", 0, 0, 1, 1), nil)
		service.locked["rbxassetid://1"] = true
		for _ = 1, 3 do
			assert.equal(whites:get("s1", 0, 0, 1, 1), nil)
		end
		assert.equal(#service.read, 1)
		service.locked["rbxassetid://1"] = nil
		whites:retry()
		whites:get("s1", 0, 0, 1, 1)
		assert.truthy(whites:get("s1", 0, 0, 1, 1) ~= nil)
	end,

	["many that are asked for at once are made one a frame, and all of them"] = function()
		local whites, service = setup(5)
		local frames: { thread } = {}
		service.world.task.wait = function()
			table.insert(frames, coroutine.running())
			coroutine.yield()
		end
		local function made(): number
			local count = 0
			for n = 1, 5 do
				if whites:get(`s{n}`, 0, 0, 1, 1) ~= nil then
					count += 1
				end
			end
			return count
		end
		assert.equal(made(), 1)
		for n = 2, 5 do
			assert.equal(#frames, 1)
			coroutine.resume(table.remove(frames) :: thread)
			assert.equal(made(), n)
		end
		assert.equal(service.count(), 5)
		-- What is asked for later is made at once again.
		coroutine.resume(table.remove(frames) :: thread)
		assert.truthy(whites:get("s1", 0, 0, 0.5, 1) ~= nil)
		assert.equal(#frames, 1)
	end,

	["where frames are long there are as many in one as go into a part of it"] = function()
		local now = 0
		local whites, service = setup(40, function(): number
			return now
		end)
		local read = service.CreateEditableImageAsync
		-- Each takes 2 ms.
		service.CreateEditableImageAsync = function(...: any): any
			now += 0.002
			return read(...)
		end
		local frames: { thread } = {}
		service.world.task.wait = function(): number
			table.insert(frames, coroutine.running())
			coroutine.yield()
			return 1 / 8
		end
		for n = 1, 40 do
			whites:get(`s{n}`, 0, 0, 1, 1)
		end
		assert.equal(whites.made, 1)
		local count = 0
		while #frames > 0 do
			local before, began = whites.made, now
			coroutine.resume(table.remove(frames) :: thread)
			count += 1
			if whites.made < 40 then
				assert.truthy(whites.made - before > 3, "some of them")
			end
			assert.truthy(now - began < 0.03, "and no more than the frame has for it")
		end
		assert.equal(whites.made, 40)
		assert.truthy(count <= 10, tostring(count))
	end,

	["there are at most 8 MB of them"] = function()
		local whites, service = setup(3)
		whites:get("s1", 0, 0, 1, 1)
		assert.equal(whites.pixels, 32 * 32)
		whites.pixels = 2 * 1048576
		whites:get("s2", 0, 0, 1, 1)
		assert.equal(whites:get("s2", 0, 0, 1, 1), nil)
		assert.equal(service.count(), 1)
	end,
}
