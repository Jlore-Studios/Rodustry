--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/consumers/ConsumeLiquids.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: update(build) is updateBuilding.

-- A consumer of a fixed set of liquid stacks, each at its own rate.
--
-- The translation: liquids (a LiquidStack[]) is a Luau array, and update(build) is updateBuilding, as
-- Consume's is.
local Consume = require("./Consume")
local LiquidStack = require("../../type/LiquidStack")
local Num = require("../../java/Num")
local ReqImage = require("../../ui/ReqImage") :: any
local Stat = require("../meta/Stat")
local StatValues = require("../meta/StatValues")
local Vars = require("../../Vars")

local f32 = Num.f32

local ConsumeLiquids = setmetatable({}, Consume)
ConsumeLiquids.__index = ConsumeLiquids

export type ConsumeLiquids = any

-- new(liquids) is the public form; new() is Java's protected ConsumeLiquids(), which the content dump's
-- instances take before their fields are set.
function ConsumeLiquids.construct(self: ConsumeLiquids, liquids: { any }?)
	Consume.construct(self)
	self.liquids = if liquids ~= nil then liquids else LiquidStack.empty
end

function ConsumeLiquids.new(liquids: { any }?): ConsumeLiquids
	local self = setmetatable({}, ConsumeLiquids)
	ConsumeLiquids.construct(self, liquids)
	return self
end

function ConsumeLiquids.apply(self: ConsumeLiquids, block: any)
	block.hasLiquids = true
	for _, stack in self.liquids do
		if stack.liquid.id < #block.liquidFilter then
			block.liquidFilter[stack.liquid.id + 1] = true
		end
	end
end

function ConsumeLiquids.build(self: ConsumeLiquids, build: any, table_: any)
	table_
		:tableCons(function(c: any)
			local i = 0
			for _, stack in self.liquids do
				c:add(ReqImage.new(stack.liquid.uiIcon, function(): boolean
					return build.liquids:get(stack.liquid) > 0
				end))
					:size(Vars.iconMed)
					:padRight(8)
				i += 1
				if i % 4 == 0 then
					c:row()
				end
			end
		end)
		:left()
end

function ConsumeLiquids.updateBuilding(self: ConsumeLiquids, build: any)
	local mult = self.multiplier(build)
	for _, stack in self.liquids do
		build.liquids:remove(stack.liquid, f32(f32(stack.amount * build:edelta()) * mult))
	end
end

function ConsumeLiquids.efficiency(self: ConsumeLiquids, build: any): number
	local mult = self.multiplier(build)
	local ed = f32(build:edelta() * build:efficiencyScale())
	if ed <= f32(0.00000001) then
		return 0
	end
	local min = 1
	for _, stack in self.liquids do
		min = Num.min(f32(build.liquids:get(stack.liquid) / f32(f32(stack.amount * ed) * mult)), min)
	end
	return min
end

function ConsumeLiquids.display(self: ConsumeLiquids, stats: any)
	stats:add(if self.booster then Stat.booster else Stat.input, StatValues.liquids(1, true, self.liquids))
end

function ConsumeLiquids.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == ConsumeLiquids then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return ConsumeLiquids
