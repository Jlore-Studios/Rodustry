--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/meta/StatCat.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-20. Changes: the statics are the module's fields.

-- A specific category for a stat. Each one registers itself in `all` (a Seq) at construction, which gives it its id.
local Core = require("../../arc/Core")
local Seq = require("../../arc/struct/Seq")

local StatCat = {}
StatCat.__index = StatCat

export type StatCat = typeof(setmetatable({} :: { name: string, id: number }, StatCat))

StatCat.all = Seq.new()

function StatCat.new(name: string): StatCat
	local self = setmetatable({ name = name, id = StatCat.all.size }, StatCat)
	StatCat.all:add(self)
	return self
end

function StatCat.localized(self: StatCat): string
	return Core.bundle:get("category." .. self.name)
end

function StatCat.toString(self: StatCat): string
	return self.name
end

function StatCat.compareTo(self: StatCat, o: StatCat): number
	return self.id - o.id
end

StatCat.general = StatCat.new("general")
StatCat.power = StatCat.new("power")
StatCat.liquids = StatCat.new("liquids")
StatCat.items = StatCat.new("items")
StatCat.crafting = StatCat.new("crafting")
-- Upstream's `function` category: the name is a Luau keyword, so it is set (and read) with brackets.
StatCat["function"] = StatCat.new("function")
StatCat.optional = StatCat.new("optional")

return StatCat
