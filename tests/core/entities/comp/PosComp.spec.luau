--!strict
-- Rodustry: original file (GPL-3.0).
-- PosComp (src/core/entities/comp/PosComp.luau): position storage with set/trns/getX/getY. The set/trns overloads by
-- class tell two numbers from a Position as they run. The World reads (tileX, tileY, tileOn, buildOn, blockOn,
-- floorOn, onSolid) wait for M4's World and error meanwhile.

local assert = require("../../../assert")
local PosComp = require("../../../../src/core/entities/comp/PosComp")

local function stub(): any
	return { x = PosComp.fields.x, y = PosComp.fields.y }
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

local function worldError(what: string, err: string): string
	assert.truthy(string.find(err, "not yet ported", 1, true) ~= nil, `{what} errors: {err}`)
	assert.truthy(string.find(err, "World", 1, true) ~= nil, `{what} names World: {err}`)
	return err
end

return {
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

	["the World reads wait for M4"] = function()
		local entity = stub()
		for _, name in { "tileX", "tileY", "tileOn", "buildOn", "blockOn", "floorOn" } do
			local ok, err = pcall((PosComp :: any)[name], entity)
			assert.truthy(not ok)
			worldError(`PosComp.{name}`, err)
		end
		local ok, err = pcall(PosComp.onSolid, entity)
		assert.truthy(not ok)
		worldError("PosComp.onSolid", err)
	end,
}
