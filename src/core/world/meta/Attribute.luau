--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/meta/Attribute.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-11. Changes: translated to Luau.

-- A kind of environmental resource a floor has (heat, water, ...), each a shared instance with an id: Attribute.all
-- holds them by id, from 1, and map by name.
--
-- Vars is required on first use: its state's Rules hold an Attributes, which requires this module.
local ObjectMap = require("../../arc/struct/ObjectMap")

local Attribute = {}
Attribute.__index = Attribute

export type Attribute = typeof(setmetatable({} :: { id: number, name: string }, Attribute))

-- Every attribute, by id from 1.
Attribute.all = {} :: { Attribute }
Attribute.map = ObjectMap.new()

local function new(id: number, name: string): Attribute
	return setmetatable({ id = id, name = name }, Attribute)
end

local varsModule: any = nil

-- The environmental value for this attribute.
function Attribute.env(self: Attribute): number
	if varsModule == nil then
		varsModule = (require :: any)("../../Vars")
	end
	local state = varsModule.state
	if state == nil then
		return 0
	end
	return state.envAttrs:get(self)
end

function Attribute.toString(self: Attribute): string
	return self.name
end

-- Never returns nil, may throw an exception if not found.
function Attribute.get(name: string): Attribute
	local found = Attribute.map:get(name)
	if found == nil then
		error(`IllegalArgumentException: Unknown Attribute type: {name}`, 2)
	end
	return found
end

-- May return nil.
function Attribute.getOrNull(name: string): Attribute?
	return Attribute.map:get(name)
end

-- Whether an attribute exists.
function Attribute.exists(name: string): boolean
	return Attribute.map:containsKey(name)
end

-- Automatically registers this attribute for use. Do not call after mod init.
function Attribute.add(name: string): Attribute
	local a = new(#Attribute.all, name)
	local prev = Attribute.all
	local all = table.create(#prev + 1)
	table.move(prev, 1, a.id, 1, all)
	all[a.id + 1] = a
	Attribute.all = all
	Attribute.map:put(name, a)
	return a
end

-- Heat content. Used for thermal generator yield.
Attribute.heat = Attribute.add("heat")
-- Spore content. Used for cultivator yield.
Attribute.spores = Attribute.add("spores")
-- Water content. Used for water extractor yield.
Attribute.water = Attribute.add("water")
-- Oil content. Used for oil extractor yield.
Attribute.oil = Attribute.add("oil")
-- Light coverage. Negative values decrease solar panel efficiency.
Attribute.light = Attribute.add("light")
-- Used for sand extraction.
Attribute.sand = Attribute.add("sand")
-- Used for erekir vents only.
Attribute.steam = Attribute.add("steam")

return Attribute
