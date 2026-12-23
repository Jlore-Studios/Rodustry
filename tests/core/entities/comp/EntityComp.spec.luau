--!strict
-- Rodustry: original file (GPL-3.0).
-- EntityComp (src/core/entities/comp/EntityComp.luau): the added flag with add/remove/isAdded, a fresh id for each
-- entity, and who is local.

local assert = require("../../../assert")
local EntityComp = require("../../../../src/core/entities/comp/EntityComp")
local PosTeam = require("../../../../src/core/entities/PosTeam")
local Vars = require("../../../../src/core/Vars")

local function stub(): any
	return { added = EntityComp.fields.added }
end

return {
	["add and remove flip the added flag"] = function()
		local entity = stub()
		assert.truthy(not (EntityComp.isAdded(entity)))
		EntityComp.add(entity)
		assert.truthy(EntityComp.isAdded(entity))
		EntityComp.remove(entity)
		assert.truthy(not (EntityComp.isAdded(entity)))
	end,

	["update is empty"] = function()
		EntityComp.update(stub())
	end,

	["each entity takes the next id"] = function()
		local a, b = PosTeam.create(), PosTeam.create()
		assert.equal(b.id, a.id + 1)
	end,

	["read ends in afterRead"] = function()
		local calls = 0
		EntityComp.read({
			afterRead = function()
				calls += 1
			end,
		}, nil)
		assert.equal(calls, 1)
	end,

	["isLocal is the player and the unit it controls"] = function()
		local player, other = {}, {}
		local components = { UnitComp = true }
		local function unit(controller: any): any
			return {
				components = components,
				controller = controller,
				isPlayer = function(_self: any)
					return true
				end,
				isLocal = EntityComp.isLocal,
			}
		end
		-- a server has no player
		assert.equal(Vars.player, nil)
		assert.truthy(not EntityComp.isLocal(player))
		assert.truthy(EntityComp.isRemote(unit(other)))
		assert.truthy(not EntityComp.isRemote(player), "only a unit is remote")

		Vars.player = player
		local ok, err = pcall(function()
			assert.truthy(EntityComp.isLocal(player))
			assert.truthy(not EntityComp.isLocal(other))
			assert.truthy(EntityComp.isLocal(unit(player)))
			assert.truthy(not EntityComp.isLocal(unit(other)))
			assert.truthy(not EntityComp.isRemote(unit(player)))
			assert.truthy(EntityComp.isRemote(unit(other)))
		end)
		Vars.player = nil
		assert.truthy(ok, err)
	end,
}
