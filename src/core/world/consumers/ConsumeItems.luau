--!strict
--!native
-- Rodustry: derived from Mindustry core/src/mindustry/world/consumers/ConsumeItems.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: partial: build waits for the UI tables.

-- A consumer of a fixed set of item stacks, taken when triggered.
--
-- The translation: items (an ItemStack[]) is a Luau array, and Java's Math.round(float) is the local round
-- below (ties up), as World's is. Not yet ported, erroring "not yet ported": build(build, table) (the UI
-- tables).
local Consume = require("./Consume")
local ItemStack = require("../../type/ItemStack")
local Num = require("../../java/Num")
local Stat = require("../meta/Stat")
local StatValues = require("../meta/StatValues")

local f32 = Num.f32

local ConsumeItems = setmetatable({}, Consume)
ConsumeItems.__index = ConsumeItems

export type ConsumeItems = any

local function notPorted(what: string): never
	error(`ConsumeItems: not yet ported ({what})`, 3)
end

-- Java's Math.round(float): the closest int, ties rounding up.
local function round(value: number): number
	return Num.toInt(math.floor(f32(value) + 0.5))
end

-- new(items) is the public form; new() is Java's protected ConsumeItems(), which the content dump's instances
-- take before their fields are set.
function ConsumeItems.construct(self: ConsumeItems, items: { any }?)
	Consume.construct(self)
	self.items = if items ~= nil then items else ItemStack.empty
end

function ConsumeItems.new(items: { any }?): ConsumeItems
	local self = setmetatable({}, ConsumeItems)
	ConsumeItems.construct(self, items)
	return self
end

function ConsumeItems.apply(self: ConsumeItems, block: any)
	block.hasItems = true
	block.acceptsItems = true
	for _, stack in self.items do
		if stack.item.id < #block.itemFilter then
			block.itemFilter[stack.item.id + 1] = true
		end
	end
end

function ConsumeItems.build(_self: ConsumeItems, _build: any, _table: any)
	notPorted("UI")
end

function ConsumeItems.trigger(self: ConsumeItems, build: any)
	for _, stack in self.items do
		build.items:remove(stack.item, round(f32(stack.amount * self.multiplier(build))))
	end
end

function ConsumeItems.efficiency(self: ConsumeItems, build: any): number
	return if build:consumeTriggerValid() or build.items:has(self.items, self.multiplier(build)) then 1 else 0
end

function ConsumeItems.display(self: ConsumeItems, stats: any)
	stats:add(
		if self.booster then Stat.booster else Stat.input,
		if stats.timePeriod < 0 then StatValues.items(self.items) else StatValues.items(stats.timePeriod, self.items)
	)
end

function ConsumeItems.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == ConsumeItems then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return ConsumeItems
