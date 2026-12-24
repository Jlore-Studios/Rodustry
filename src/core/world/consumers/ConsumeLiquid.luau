--!strict
--!native
-- Rodustry: derived from Mindustry core/src/mindustry/world/consumers/ConsumeLiquid.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: update(build) is updateBuilding.

-- A consumer of one liquid at a fixed rate.
--
-- The translation: update(build) is updateBuilding, as Consume's is (the update field keeps its name).
local ConsumeLiquidBase = require("./ConsumeLiquidBase")
local Num = require("../../java/Num")
local ReqImage = require("../../ui/ReqImage") :: any
local Stat = require("../meta/Stat")
local Time = require("../../arc/util/Time")
local Vars = require("../../Vars")

-- Num.f32, here so that the compiler puts it in place of each call.
local function f32(x: number): number
	return vector.create(x, 0, 0).x
end

local LEAST_EDELTA = f32(0.00000001)

local ConsumeLiquid = setmetatable({}, ConsumeLiquidBase)
ConsumeLiquid.__index = ConsumeLiquid

export type ConsumeLiquid = any

-- new(liquid, amount) is the public form; new() is Java's protected ConsumeLiquid(), which the content dump's
-- instances take before their fields are set.
function ConsumeLiquid.construct(self: ConsumeLiquid, liquid: any?, amount: number?)
	ConsumeLiquidBase.construct(self, amount)
	self.liquid = liquid
end

function ConsumeLiquid.new(liquid: any?, amount: number?): ConsumeLiquid
	local self = setmetatable({}, ConsumeLiquid)
	ConsumeLiquid.construct(self, liquid, amount)
	return self
end

function ConsumeLiquid.apply(self: ConsumeLiquid, block: any)
	ConsumeLiquidBase.apply(self, block)
	if self.liquid.id < #block.liquidFilter then
		block.liquidFilter[self.liquid.id + 1] = true
	end
end

function ConsumeLiquid.build(self: ConsumeLiquid, build: any, table_: any)
	table_
		:add(ReqImage.new(self.liquid.uiIcon, function(): boolean
			return build.liquids:get(self.liquid) > 0
		end))
		:size(Vars.iconMed)
		:top()
		:left()
end

function ConsumeLiquid.updateBuilding(self: ConsumeLiquid, build: any)
	build.liquids:remove(self.liquid, f32(f32(self.amount * build:edelta()) * self.multiplier(build)))
end

function ConsumeLiquid.efficiency(self: ConsumeLiquid, build: any): number
	-- edelta(), which nobody has another of
	local ed = f32(f32(build.efficiency * f32(Time.delta * build.timeScale)) * build:efficiencyScale())
	if ed <= LEAST_EDELTA then
		return 0
	end
	-- there can be more liquid than necessary, so cap at 1
	return Num.min(f32(build.liquids:get(self.liquid) / f32(f32(self.amount * ed) * self.multiplier(build))), 1)
end

function ConsumeLiquid.display(self: ConsumeLiquid, stats: any)
	stats:add(if self.booster then Stat.booster else Stat.input, self.liquid, f32(self.amount * 60), true)
end

function ConsumeLiquid.consumes(self: ConsumeLiquid, liquid: any): boolean
	return liquid == self.liquid
end

function ConsumeLiquid.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == ConsumeLiquid then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return ConsumeLiquid
