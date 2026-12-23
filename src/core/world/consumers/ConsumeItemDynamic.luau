--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/consumers/ConsumeItemDynamic.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: a function of the building is a Luau function.

-- A consumer of whichever item stacks its function names for a building, taken when triggered.
--
-- The translation: items (a Func<Building, ItemStack[]>) is a Luau function taking a building and returning
-- an array of stacks, and Java's Math.round(float) is the local round below (ties up), as World's is. A
-- dumped one's items is the dump's marker rather than a function, so it errors where it is called instead
-- of guessing (ConsumePowerDynamic's lambda does the same).
local Consume = require("./Consume")
local Num = require("../../java/Num")
local ReqImage = require("../../ui/ReqImage") :: any
local StatValues = require("../meta/StatValues")

local f32 = Num.f32

local ConsumeItemDynamic = setmetatable({}, Consume)
ConsumeItemDynamic.__index = ConsumeItemDynamic

export type ConsumeItemDynamic = any

-- Java's Math.round(float): the closest int, ties rounding up.
local function round(value: number): number
	return Num.toInt(math.floor(f32(value) + 0.5))
end

function ConsumeItemDynamic.construct(self: ConsumeItemDynamic, items: ((any) -> { any })?)
	Consume.construct(self)
	self.items = items
end

function ConsumeItemDynamic.new(items: ((any) -> { any })?): ConsumeItemDynamic
	local self = setmetatable({}, ConsumeItemDynamic)
	ConsumeItemDynamic.construct(self, items)
	return self
end

function ConsumeItemDynamic.apply(_self: ConsumeItemDynamic, block: any)
	block.hasItems = true
	block.acceptsItems = true
end

local function rebuild(self: ConsumeItemDynamic, build: any, table_: any)
	table_:clear()
	local i = 0

	for _, stack in self.items(build) do
		table_
			:add(
				ReqImage.new(
					StatValues.stack(stack.item, round(f32(stack.amount * self.multiplier(build)))),
					function(): boolean
						return build.items ~= nil
							and build.items:has(stack.item, round(f32(stack.amount * self.multiplier(build))))
					end
				)
			)
			:padRight(8)
			:left()
		i += 1
		if i % 4 == 0 then
			table_:row()
		end
	end
end

function ConsumeItemDynamic.build(self: ConsumeItemDynamic, build: any, table_: any)
	local current = self.items(build)

	table_:tableCons(function(cont: any)
		table_:update(function()
			if not rawequal(current, self.items(build)) then
				rebuild(self, build, cont)
				current = self.items(build)
			end
		end)

		rebuild(self, build, cont)
	end)
end

function ConsumeItemDynamic.trigger(self: ConsumeItemDynamic, build: any)
	for _, stack in self.items(build) do
		build.items:remove(stack.item, round(f32(stack.amount * self.multiplier(build))))
	end
end

function ConsumeItemDynamic.efficiency(self: ConsumeItemDynamic, build: any): number
	return if build:consumeTriggerValid() or build.items:has(self.items(build), self.multiplier(build)) then 1 else 0
end

function ConsumeItemDynamic.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == ConsumeItemDynamic then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return ConsumeItemDynamic
