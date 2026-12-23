--!strict
-- Rodustry: original file (GPL-3.0).
-- mindustry.gen.EntityMapping, held to the class upstream generates (tools/extract/VectorsEntities.java, mapping): which
-- class each id and each name makes. One that isn't ported yet says so.
local assert = require("../../assert")
local entities = require("../../entities")
local Building = require("../../../src/core/entities/Building")
local EntityMapping = require("../../../src/core/gen/EntityMapping")
local Vars = require("../../../src/core/Vars")

local java = entities.vectors("mapping")

-- The entity classes the port doesn't have yet. An entry goes when its class comes.
local MISSING = {
	Bullet = true,
	Decal = true,
	LaunchCore = true,
	LaunchPayload = true,
	Player = true,
	WorldLabel = true,
}

local function holds(prov: any, class: string, label: string)
	if prov == nil then
		error(`{label} makes nothing, not a {class}`, 0)
	end
	local ok, made = pcall(prov)
	if MISSING[class] then
		assert.equal(ok, false, `{label} makes a {class}, so it isn't missing`)
		assert.truthy(string.find(made, `not yet ported ({class})`, 1, true), `{label}: {made}`)
	elseif not ok then
		error(`{label}: {made}`, 0)
	elseif class == "Building" then
		assert.truthy(Building.instanceOf(made), label)
	else
		assert.equal(made.className, class, label)
	end
end

-- Unit types with a constructor of their own (missiles, the build tower's unit) add their names as they initialize.
local function content()
	Vars.init()
	Vars.content:createBaseContent()
	Vars.content:init()
end

return {
	["each id makes the class upstream's does"] = function()
		entities.content()
		local count = 0
		for _, entry in java.ids do
			holds(EntityMapping.mapInt(entry[1]), entry[2], `id {entry[1]}`)
			count += 1
		end
		for id = 0, 255 do
			if EntityMapping.mapInt(id) ~= nil and EntityMapping.customIdMap:get(id) == nil then
				count -= 1
			end
		end
		assert.equal(count, 0, "ids upstream doesn't have")
	end,

	["each name makes the class upstream's does"] = function()
		content()
		for _, entry in java.names do
			holds(EntityMapping.map(entry[1]), entry[2], entry[1])
		end
	end,

	["a mod's class takes the first free id"] = function()
		local function made() end
		local free = 0
		while EntityMapping.mapInt(free) ~= nil do
			free += 1
		end
		local id = EntityMapping.register("rodustry-test", made)
		assert.equal(id, free, "the id")
		assert.equal(EntityMapping.mapInt(id), made, "by id")
		assert.equal(EntityMapping.map("rodustry-test"), made, "by name")
		assert.equal(EntityMapping.customIdMap:get(id), "rodustry-test", "its name")
		EntityMapping.idMap[id] = nil
		EntityMapping.nameMap:remove("rodustry-test")
		EntityMapping.customIdMap:remove(id)
	end,
}
