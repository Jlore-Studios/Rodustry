--!strict
-- Rodustry: original file (GPL-3.0).
-- HealthComp (src/core/entities/comp/HealthComp.luau): health, hitTime, maxHealth and dead with every method. NaN
-- health reads as 0, as Float.isNaN does; Math.min on floats is Num.min, so NaN stays NaN as Java's does.

local assert = require("../../../assert")
local entities = require("../../../entities")
local HealthComp = require("../../../../src/core/entities/comp/HealthComp")

local function stub(health: number): any
	local calls: { string } = {}
	local entity = {
		health = health,
		hitTime = HealthComp.fields.hitTime,
		maxHealth = 100,
		dead = false,
		calls = calls,
		killed = function(self: any)
			table.insert(self.calls, "killed")
		end,
		remove = function(self: any)
			table.insert(self.calls, "removed")
		end,
		isAdded = function(_self: any)
			return true
		end,
	}
	-- the methods call each other on the entity
	return setmetatable(entity, { __index = HealthComp })
end

return {
	["isValid needs life and added"] = function()
		local entity = stub(50)
		assert.truthy(HealthComp.isValid(entity))
		entity.dead = true
		assert.truthy(not (HealthComp.isValid(entity)))
	end,

	["healthf and damaged read the fraction"] = function()
		local entity = stub(50)
		assert.equal(HealthComp.healthf(entity), 0.5)
		assert.truthy(HealthComp.damaged(entity))
		entity.health = 100
		assert.truthy(not (HealthComp.damaged(entity)))
	end,

	["update decays the hit flash"] = function()
		-- Java's own update, from 9 at a delta of 1 and then from random values (tools/extract/VectorsEntities.java)
		local updates = entities.vectors("base").updates
		for i, update in updates do
			local delta, hitTime = entities.float(update[1][1]), entities.float(update[1][2])
			if i == 1 then
				assert.equal({ delta, hitTime }, { 1, 9 })
			end
			local entity = stub(50)
			entity.hitTime = hitTime
			entities.withDelta(delta, function()
				HealthComp.update(entity)
			end)
			entities.same({ entity.hitTime }, { update[2][1] }, `update {i}`)
		end
	end,

	["kill pins health at 0 and runs once"] = function()
		local entity = stub(30)
		HealthComp.kill(entity)
		assert.truthy(entity.dead)
		assert.equal(entity.health, 0)
		assert.equal(entity.calls, { "killed", "removed" })
		HealthComp.kill(entity)
		assert.equal(entity.calls, { "killed", "removed" })
	end,

	["damage drops NaN health to 0 first"] = function()
		local entity = stub(0 / 0)
		HealthComp.damage(entity, 10, true)
		assert.equal(entity.health, -10)
		assert.truthy(entity.dead)
	end,

	["damage without effect restores the hit flash"] = function()
		local entity = stub(100)
		entity.hitTime = 0.5
		HealthComp.damage(entity, 10, false)
		assert.equal(entity.health, 90)
		assert.equal(entity.hitTime, 0.5)
		HealthComp.damage(entity, 10, true)
		assert.equal(entity.health, 80)
		assert.equal(entity.hitTime, 1)
	end,

	["damage defaults to with effect"] = function()
		local entity = stub(100)
		HealthComp.damage(entity, 10)
		assert.equal(entity.health, 90)
		assert.equal(entity.hitTime, 1)
	end,

	["pierce and armor damage are plain damage"] = function()
		local entity = stub(100)
		HealthComp.damagePierce(entity, 10)
		assert.equal(entity.health, 90)
		assert.equal(entity.hitTime, 1)
		HealthComp.damageArmorMult(entity, 10, 2)
		assert.equal(entity.health, 80)
		entity.hitTime = 0.5
		HealthComp.damagePierce(entity, 10, false)
		assert.equal(entity.health, 70)
		assert.equal(entity.hitTime, 0.5)
		HealthComp.damageArmorMult(entity, 10, 2, false)
		assert.equal(entity.health, 60)
		assert.equal(entity.hitTime, 0.5)
	end,

	["continuous damage scales by the delta"] = function()
		local entity = stub(100)
		-- Time.delta is 1 and hitTime starts at 0, so the flash is restored.
		HealthComp.damageContinuous(entity, 30)
		assert.equal(entity.health, 70)
		assert.equal(entity.hitTime, 0)
		HealthComp.damageContinuousPierce(entity, 20)
		assert.equal(entity.health, 50)
		HealthComp.damageContinuousArmorMult(entity, 10, 3)
		assert.equal(entity.health, 40)
	end,

	["heal fills, clamps and fractions"] = function()
		local entity = stub(30)
		entity.dead = true
		HealthComp.heal(entity)
		assert.truthy(not entity.dead)
		assert.equal(entity.health, 100)
		entity.health = 90
		HealthComp.heal(entity, 20)
		assert.equal(entity.health, 100)
		entity.health = 40
		HealthComp.healFract(entity, 0.5)
		assert.equal(entity.health, 90)
		entity.health = 0 / 0
		HealthComp.clampHealth(entity)
		assert.equal(entity.health, 0)
	end,
}
