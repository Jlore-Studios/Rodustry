--!strict
-- Rodustry: original file (GPL-3.0).
-- PosComp (src/core/entities/comp/PosComp.luau): position storage with set/trns/getX/getY. The set/trns overloads by
-- class tell two numbers from a Position as they run. The World reads (tileX, tileY, tileOn, buildOn, blockOn,
-- floorOn, onSolid) go through Vars.world.

local assert = require("../../../assert")
local keep = require("../../../keep")
local entities = require("../../../entities")
local Blocks = require("../../../../src/core/content/Blocks")
local PosComp = require("../../../../src/core/entities/comp/PosComp")

local function stub(): any
	-- the methods call each other on the entity
	return setmetatable({ x = PosComp.fields.x, y = PosComp.fields.y }, { __index = PosComp })
end

local function pos(x: number, y: number): any
	return {
		getX = function()
			return x
		end,
		getY = function()
			return y
		end,
	}
end

return keep({}, {
	["set takes two numbers or a Position"] = function()
		local entity = stub()
		PosComp.set(entity, 3, 4)
		assert.equal(entity.x, 3)
		assert.equal(entity.y, 4)
		PosComp.set(entity, pos(7, 8))
		assert.equal(entity.x, 7)
		assert.equal(entity.y, 8)
		assert.equal(PosComp.getX(entity), 7)
		assert.equal(PosComp.getY(entity), 8)
	end,

	["trns moves by two numbers or a Position"] = function()
		local entity = stub()
		PosComp.set(entity, 1, 2)
		PosComp.trns(entity, 3, 4)
		assert.equal(entity.x, 4)
		assert.equal(entity.y, 6)
		PosComp.trns(entity, pos(-4, 1))
		assert.equal(entity.x, 0)
		assert.equal(entity.y, 7)
	end,

	["the World reads take the tile under the entity"] = function()
		entities.content()
		entities.withWorld(3, 2, { { 1, 0, Blocks.stone, Blocks.stoneWall } }, function(world: any)
			local wall = world:rawTile(1, 0)
			local entity = stub()
			-- tiles are centered on their position: 3.9 is still tile 0, and 4.1 is tile 1
			PosComp.set(entity, 3.9, 9)
			assert.equal({ PosComp.tileX(entity), PosComp.tileY(entity) }, { 0, 1 })
			assert.truthy(PosComp.tileOn(entity) == world:rawTile(0, 1))
			assert.truthy(PosComp.floorOn(entity) == Blocks.stone)
			assert.truthy(PosComp.blockOn(entity) == Blocks.air)
			assert.equal(PosComp.buildOn(entity), nil)
			assert.equal(PosComp.onSolid(entity), false)

			PosComp.set(entity, 4.1, 0)
			assert.truthy(PosComp.tileOn(entity) == wall)
			assert.truthy(PosComp.floorOn(entity) == Blocks.air, "a block hides its floor")
			assert.truthy(PosComp.blockOn(entity) == Blocks.stoneWall)
			assert.equal(PosComp.onSolid(entity), true)
			local build = {}
			wall.build = build
			assert.truthy(PosComp.buildOn(entity) == build)

			PosComp.set(entity, 100, 0)
			assert.equal(PosComp.tileOn(entity), nil)
			assert.truthy(PosComp.floorOn(entity) == Blocks.air and PosComp.blockOn(entity) == Blocks.air)
			assert.equal(PosComp.onSolid(entity), true)
		end)
	end,

	["Position's distances are the entity's"] = function()
		local entity = stub()
		PosComp.set(entity, 3, 4)
		assert.equal(PosComp.dst(entity, 0, 0), 5)
		assert.equal(PosComp.dst2(entity, 0, 0), 25)
		assert.equal(PosComp.within(entity, pos(0, 0), 5.1), true)
	end,
})
