--!strict
-- Rodustry: original file (GPL-3.0).
-- How many frames a chunk of the floor takes to be painted (roblox/client/render/FloorBaker): 500 sprites in a short one, as ever, and in a
-- long one as many as go into a part of it.
local assert = require("../assert")
local host = require("./host")
local pixels = require("./pixels")

-- Paints so many sprites, each of which takes so many seconds, where a frame is so long. How many times it waited, and how many sprites it
-- drew in a frame at most.
local function painted(count: number, each: number, length: number): (number, number)
	local world = host.new()
	world.services.AssetService = pixels.service()
	local clock = 0
	world.os = {
		clock = function(): number
			return clock
		end,
	}
	local FloorBaker = world.load("roblox/client/render/FloorBaker")
	local texture = { name = "sand" }
	local list = { SPRITE = 1, count = count }
	function list.kind(): number
		return 1
	end
	function list.source(): any
		return texture
	end
	function list.uv(): (number, number, number, number)
		return 0, 0, 1, 1
	end
	function list.rect(): (number, number, number, number, number)
		return 0, 0, 8, 8, 0
	end
	function list.color(): number
		return 0xffffffff
	end
	local drawn, most, waits = 0, 0, 0
	local image = { Size = { X = 960, Y = 960 } }
	function image.DrawRectangle() end
	function image.DrawImageTransformed()
		drawn += 1
		most = math.max(most, drawn)
		clock += each
	end
	local sources = {}
	function sources.get(): any
		return { Size = { X = 32, Y = 32 } }
	end
	FloorBaker.paint(image, { list }, 0, 0, 4, {}, sources, function(): number
		waits += 1
		clock += length
		drawn = 0
		return length
	end)
	return waits, most
end

return {
	["a short frame has 500 sprites, however fast they are"] = function()
		for _, each in { 0, 1e-6, 1e-5 } do
			assert.equal({ painted(2000, each, 1 / 60) }, { 4, 500 })
		end
	end,

	["a long one has as many as go into a part of it, and 500 at least"] = function()
		-- 1 ms for 500 of them: 19 ms of 125.
		assert.equal({ painted(4000, 2e-6, 1 / 8) }, { 1, 3500 })
		local waits, most = painted(40000, 2e-6, 1 / 8)
		assert.truthy(waits <= 5 and most <= 10000, `{waits} {most}`)
		-- And 25 ms.
		assert.equal({ painted(2000, 5e-5, 1 / 8) }, { 4, 500 })
	end,
}
