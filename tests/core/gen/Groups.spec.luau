--!strict
-- Rodustry: original file (GPL-3.0).
-- Groups (src/core/gen/Groups.luau): the groups GroupDefs names, as upstream's processor generates them, the order an
-- update runs in, and the queue of entities to free.

local fs = require("@lune/fs")
local assert = require("../../assert")
local json = require("../../../tools/json")
local GroupDefs = require("../../../src/core/entities/GroupDefs")
local Groups = require("../../../src/core/gen/Groups")
local PosTeam = require("../../../src/core/entities/PosTeam")

return {
	["the definitions are upstream's"] = function()
		local java = json.decode(fs.readFile("data/entities/comps.json")).groups
		assert.equal(#GroupDefs.groups, #java)
		local function comps(names: { string }?): { string }?
			if names == nil then
				return nil
			end
			local out = {}
			for i, name in names do
				out[i] = `{name}Comp`
			end
			return out
		end
		for i, def in java do
			assert.equal(GroupDefs.groups[i] :: any, {
				name = def.name,
				value = (comps(def.value) :: any)[1],
				exclude = comps(def.exclude),
				collide = def.collide,
				spatial = def.spatial,
				mapping = def.mapping,
				update = def.update,
			}, def.name)
			local group = (Groups :: any)[def.name]
			assert.equal(group:useTree(), def.spatial == true, `{def.name}: tree`)
			assert.equal(group:mappingEnabled(), def.mapping == true, `{def.name}: map`)
		end
	end,

	["an update places, updates, then collides"] = function()
		local calls = {}
		local restore = {}
		for _, def in GroupDefs.groups do
			local group = (Groups :: any)[def.name]
			for _, method in { "updatePhysics", "update", "collide" } do
				group[method] = function(_self: any)
					table.insert(calls, `{def.name}.{method}`)
				end
				table.insert(restore, function()
					group[method] = nil
				end)
			end
		end
		Groups.update()
		for _, undo in restore do
			undo()
		end
		assert.equal(calls, {
			"bullet.updatePhysics",
			"unit.updatePhysics",
			"all.update",
			"build.update",
			"bullet.collide",
		})
	end,

	["clear empties every group"] = function()
		local entity = PosTeam.create()
		entity:add()
		assert.equal(Groups.all:index(entity.index__all) == entity, true)
		local clearing = false
		function entity.remove(self: any)
			clearing = Groups.isClearing
			getmetatable(self).remove(self)
		end
		Groups.clear()
		assert.truthy(clearing, "isClearing is set while it runs")
		assert.equal({ Groups.isClearing, entity.added, Groups.all:isEmpty() }, { false, false, true })
	end,
}
