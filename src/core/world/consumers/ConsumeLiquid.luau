--!strict
--!native
-- Rodustry: derived from Mindustry core/src/mindustry/world/consumers/ConsumeLiquid.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: partial: build waits for the UI tables.

-- A consumer of one liquid at a fixed rate.
--
-- The translation: update(build) is updateBuilding, as Consume's is (the update field keeps its name).
-- Not yet ported, erroring "not yet ported": build(build, table), which draws the liquid's icon into a UI
-- table.
local ConsumeLiquidBase = require("./ConsumeLiquidBase")
local Num = require("../../java/Num")
local Stat = require("../meta/Stat")

local f32 = Num.f32

local ConsumeLiquid = setmetatable({}, ConsumeLiquidBase)
ConsumeLiquid.__index = ConsumeLiquid

export type ConsumeLiquid = any

local function notPorted(what: string): never
	error(`ConsumeLiquid: not yet ported ({what})`, 3)
end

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

function ConsumeLiquid.build(_self: ConsumeLiquid, _build: any, _table: any)
	notPorted("UI")
end

function ConsumeLiquid.updateBuilding(self: ConsumeLiquid, build: any)
	build.liquids:remove(self.liquid, f32(f32(self.amount * build:edelta()) * self.multiplier(build)))
end

function ConsumeLiquid.efficiency(self: ConsumeLiquid, build: any): number
	local ed = f32(build:edelta() * build:efficiencyScale())
	if ed <= f32(0.00000001) then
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
