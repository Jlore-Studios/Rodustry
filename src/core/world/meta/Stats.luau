--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/meta/Stats.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-20. Changes: add's overloads are told apart as it runs.

-- Holds and organizes a list of block stats: by category, then by stat, each a Seq of StatValues in add order.
-- toMap sorts both levels by id (Stat's and StatCat's compareTo) once, when dirty.
--
-- Upstream's add overloads are the one `add`, telling its value apart as it runs: a function is a StatValue
-- (StatValue's header), a number takes an optional StatUnit, a boolean, a string takes its format arguments as a
-- Luau array, an Attribute takes (floating?, scale?, startZero?) or the long form, an Item or ItemStack is an
-- item value, and (liquid, amount, perSecond) is a liquid value. addPercent, addMultModifier and
-- addPercentModifier keep their own names, as upstream's do.
local Core = require("../../arc/Core")
local Attribute = require("./Attribute")
local ItemStack = require("../../type/ItemStack")
local Num = require("../../java/Num")
local OrderedMap = require("../../arc/struct/OrderedMap")
local Seq = require("../../arc/struct/Seq")
local StatUnit = require("./StatUnit")
local StatValues = require("./StatValues")

local Stats = {}
Stats.__index = Stats

export type Stats = any

function Stats.new(): Stats
	return setmetatable({
		-- Whether to display stats with categories. If false, categories are completely ignored during display.
		useCategories = false,
		intialized = false,
		-- Production time period in ticks. Used for crafters.
		timePeriod = Num.f32(-1),
		map = nil,
		dirty = false,
	}, Stats)
end

local function addValue(self: Stats, stat: any, value: (any) -> ())
	if self.map == nil then
		self.map = OrderedMap.new()
	end
	if not self.map:containsKey(stat.category) then
		self.map:put(stat.category, OrderedMap.new())
	end
	self.map
		:get(stat.category)
		:getProv(stat, function(): any
			return Seq.new()
		end)
		:add(value)
	self.dirty = true
end

function Stats.addPercent(self: Stats, stat: any, value: number)
	self:add(stat, StatValues.number(Num.toInt(Num.f32(Num.f32(value) * 100)), StatUnit.percent))
end

function Stats.addMultModifier(self: Stats, stat: any, value: number)
	self:add(stat, StatValues.multiplierModifier(value))
end

function Stats.addPercentModifier(self: Stats, stat: any, value: number)
	self:add(stat, StatValues.percentModifier(value))
end

-- Replaces a stat, removing the old value if it exists.
function Stats.replace(self: Stats, stat: any, value: (any) -> ())
	self:remove(stat)
	self:add(stat, value)
end

function Stats.add(self: Stats, stat: any, a: any, b: any?, c: any?, d: any?, e: any?, f: any?, g: any?)
	local kind = type(a)
	if kind == "function" then
		addValue(self, stat, a)
	elseif kind == "number" then
		addValue(self, stat, StatValues.number(a, b or StatUnit.none))
	elseif kind == "boolean" then
		addValue(self, stat, StatValues.bool(a))
	elseif kind == "string" then
		addValue(self, stat, StatValues.string(a, b))
	elseif getmetatable(a) == Attribute then
		if f ~= nil then
			-- add(stat, attr, floating, scale1, scale2, outputs, timePeriod, startZero)
			addValue(self, stat, StatValues.blocks(a, b, c, d, e, f, g))
		else
			addValue(
				self,
				stat,
				StatValues.blocks(
					a,
					b == true,
					if type(b) == "number" then b elseif type(c) == "number" then c else 1,
					d == true
				)
			)
		end
	elseif ItemStack.instanceOf(a) then
		addValue(self, stat, StatValues.items({ a }))
	elseif kind == "table" and type(b) == "number" and type(c) == "boolean" then
		addValue(self, stat, StatValues.liquid(a, b, c))
	elseif kind == "table" then
		-- An Item.
		addValue(self, stat, StatValues.items({ ItemStack.new(a, 1) }))
	else
		error("Stats.add: no overload for this value", 2)
	end
end

-- Removes a stat, if it exists.
function Stats.remove(self: Stats, stat: any)
	if self.map == nil then
		self.map = OrderedMap.new()
	end
	if not self.map:containsKey(stat.category) then
		return
	end
	self.map:get(stat.category):remove(stat)
	self.dirty = true
end

function Stats.toMap(self: Stats): any
	if self.map == nil then
		self.map = OrderedMap.new()
	end
	-- sort stats by index if they've been modified
	if self.dirty then
		self.map:orderedKeys():sort()
		for _, entry in self.map:entries() do
			entry.value:orderedKeys():sort()
		end
		self.dirty = false
	end
	return self.map
end

function Stats.statInfo(_self: Stats, cell: any, stat: any)
	if cell == nil or stat == nil then
		return
	end

	local key = "stat." .. string.lower(stat.name)
	if Core.bundle:has(key .. ".info") then
		cell:tooltip("@" .. key .. ".info")
	end
end

function Stats.instanceOf(x: any): boolean
	return getmetatable(x) == Stats
end

return Stats
