--!strict
-- Rodustry: original file (GPL-3.0).
-- EntityComp (src/core/entities/comp/EntityComp.luau): the added flag with add/remove/isAdded, and the error paths
-- that wait for M9 (id, Vars.player, Unitc).

local assert = require("../../../assert")
local EntityComp = require("../../../../src/core/entities/comp/EntityComp")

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

	["isLocal and isRemote wait for M9"] = function()
		local entity = stub()
		local ok, err = pcall(EntityComp.isLocal, entity)
		assert.truthy(not ok)
		assert.truthy(string.find(err, "not yet ported", 1, true) ~= nil, `isLocal errors: {err}`)
		ok, err = pcall(EntityComp.isRemote, entity)
		assert.truthy(not ok)
		assert.truthy(string.find(err, "not yet ported", 1, true) ~= nil, `isRemote errors: {err}`)
	end,
}
