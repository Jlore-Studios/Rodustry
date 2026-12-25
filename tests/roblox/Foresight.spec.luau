--!strict
-- Rodustry: original file (GPL-3.0).
-- What is got of a world before the camera is there (roblox/client/render/Foresight): held to all that its floor is really painted with.
local assert = require("../assert")
local host = require("./host")
local pixels = require("./pixels")
local Assets = require("../../roblox/client/render/Assets")

local PAGE, OTHER, THIRD = "rbxassetid://3", "rbxassetid://4", "rbxassetid://5"

local function region(name: string, u: number?): any
	return { texture = { name = name }, u = u or 0, v = 0, u2 = (u or 0) + 0.5, v2 = 0.5 }
end

local function setup(): (any, any, any, any)
	local world = host.new()
	local service = pixels.service()
	world.services.AssetService = service
	local assets = Assets.new()
	local at = 0
	local function on(image: string): any
		at += 2
		return { image = image, width = 2, height = 2, left = at % 30, top = 0 }
	end
	assets:add({
		sand1 = on(PAGE),
		sand2 = on(OTHER),
		["sand-edge"] = on(PAGE),
		wall = on(OTHER),
		["wall-large"] = on(PAGE),
		duo = on(THIRD),
		["block-1"] = on(OTHER),
		["duo-icon"] = on("rbxassetid://6"),
	})
	return world.load("roblox/client/render/Foresight"), world, service, assets
end

-- Three tiles: sand, sand with a wall on it, and sand with a turret.
local function scene(): (any, any)
	local air = { name = "air", ground = true }
	local sand = {
		ground = true,
		variantRegions = { region("sand1"), region("sand2") },
		edges = { { region("sand-edge"), region("sand-edge", 0.5) } },
		consumes = { { name = "no region" } },
	}
	local wall = { ground = true, region = region("wall"), split = { { region("wall-large") } } }
	local duo =
		{ region = region("duo"), uiIcon = region("duo-icon"), drawer = { base = region("block-1"), parts = {} } }
	local tiles = {}
	for _, block in { air, wall, duo } do
		table.insert(tiles, {
			floor = function()
				return sand
			end,
			overlay = function()
				return air
			end,
			block = function()
				return block
			end,
		})
	end
	return tiles, function(block: any): boolean
		return block.ground == true
	end
end

return {
	["the ground's pixels are read, a page once, and the pages of all others are loaded"] = function()
		local Foresight, world, service, assets = setup()
		local loaded: { string } = {}
		world.services.ContentProvider.PreloadAsync = function(_self: any, objects: { any })
			for _, object in objects do
				table.insert(loaded, object.Texture)
			end
		end
		local sources = world.load("roblox/client/render/Sources").new(assets)
		local tiles, isGround = scene()
		Foresight.run(tiles, isGround, assets, sources, function(): boolean
			return true
		end)
		assert.equal(loaded, { OTHER, THIRD })
		assert.equal(service.read, { PAGE, OTHER })
		-- All that the floor's images are painted with is here.
		for _, one in
			{ region("sand1"), region("sand2"), region("sand-edge", 0.5), region("wall"), region("wall-large") }
		do
			assert.truthy(sources:get(one.texture.name, one.u, one.v, one.u2, one.v2))
		end
		assert.equal(#service.read, 2)
	end,

	["it ends with its world"] = function()
		local Foresight, world, service, assets = setup()
		local sources = world.load("roblox/client/render/Sources").new(assets)
		local tiles, isGround = scene()
		local asked = 0
		Foresight.run(tiles, isGround, assets, sources, function(): boolean
			asked += 1
			return asked < 3
		end)
		assert.equal({ asked, #service.read }, { 3, 1 })
		Foresight.run(tiles, isGround, assets, sources, function(): boolean
			return false
		end)
		assert.equal(#service.read, 1)
	end,
}
