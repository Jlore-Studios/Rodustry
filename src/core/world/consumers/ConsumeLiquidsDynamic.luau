--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/consumers/ConsumeLiquidsDynamic.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: a function of the building is a Luau function, and update(build) is updateBuilding.

-- A consumer of whichever liquid stacks its function names for a building, each at its own rate.
--
-- The translation: liquids (a Func<Building, LiquidStack[]>) is a Luau function taking a building and
-- returning an array of stacks, and update(build) is updateBuilding, as Consume's is. Its efficiency
-- reads the multiplier inside the loop, where ConsumeLiquids' reads it once, as upstream's do. A dumped
-- one's liquids is the dump's marker rather than a function, so it errors where it is called instead of
-- guessing (ConsumePowerDynamic's lambda does the same).
local Consume = require("./Consume")
local Num = require("../../java/Num")
local ReqImage = require("../../ui/ReqImage") :: any
local Vars = require("../../Vars")

local f32 = Num.f32

local ConsumeLiquidsDynamic = setmetatable({}, Consume)
ConsumeLiquidsDynamic.__index = ConsumeLiquidsDynamic

export type ConsumeLiquidsDynamic = any

function ConsumeLiquidsDynamic.construct(self: ConsumeLiquidsDynamic, liquids: ((any) -> { any })?)
	Consume.construct(self)
	self.liquids = liquids
end

function ConsumeLiquidsDynamic.new(liquids: ((any) -> { any })?): ConsumeLiquidsDynamic
	local self = setmetatable({}, ConsumeLiquidsDynamic)
	ConsumeLiquidsDynamic.construct(self, liquids)
	return self
end

function ConsumeLiquidsDynamic.apply(_self: ConsumeLiquidsDynamic, block: any)
	block.hasLiquids = true
end

local function rebuild(self: ConsumeLiquidsDynamic, build: any, table_: any)
	table_:clear()
	local i = 0

	for _, stack in self.liquids(build) do
		table_
			:add(ReqImage.new(stack.liquid.uiIcon, function(): boolean
				return build.liquids ~= nil and build.liquids:get(stack.liquid) > 0
			end))
			:size(Vars.iconMed)
			:padRight(8)
		i += 1
		if i % 4 == 0 then
			table_:row()
		end
	end
end

function ConsumeLiquidsDynamic.build(self: ConsumeLiquidsDynamic, build: any, table_: any)
	local current = self.liquids(build)

	table_:tableCons(function(cont: any)
		table_:update(function()
			if not rawequal(current, self.liquids(build)) then
				rebuild(self, build, cont)
				current = self.liquids(build)
			end
		end)

		rebuild(self, build, cont)
	end)
end

function ConsumeLiquidsDynamic.updateBuilding(self: ConsumeLiquidsDynamic, build: any)
	local mult = self.multiplier(build)
	for _, stack in self.liquids(build) do
		build.liquids:remove(stack.liquid, f32(f32(stack.amount * build:edelta()) * mult))
	end
end

function ConsumeLiquidsDynamic.efficiency(self: ConsumeLiquidsDynamic, build: any): number
	local ed = build:edelta()
	if ed <= f32(0.00000001) then
		return 0
	end
	local min = 1
	for _, stack in self.liquids(build) do
		min = Num.min(f32(build.liquids:get(stack.liquid) / f32(f32(stack.amount * ed) * self.multiplier(build))), min)
	end
	return min
end

function ConsumeLiquidsDynamic.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == ConsumeLiquidsDynamic then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return ConsumeLiquidsDynamic
