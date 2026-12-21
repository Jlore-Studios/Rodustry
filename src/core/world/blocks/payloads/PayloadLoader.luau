--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/payloads/PayloadLoader.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: partial: the data, init's power swap and the progress bar slot; no building or drawing.

-- Loads a carried container block up - items, liquid, or charge for a
-- battery - and slides it out full. init swaps its plain power consumer
-- for a dynamic one: the base usage, plus maxPowerConsumption while it
-- charges a battery it isn't exporting (loadPowerDynamic; the unloader
-- turns that off). basePowerUse is written by init and read by no one else.
--
-- init reads and replaces its power consumer before Block's init runs, so
-- it first puts each dumped consumer back in its class
-- (Block.convertConsumers), as BaseTurret's init does for its coolant
-- lookup; upstream's are born instances.
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - The building: PayloadLoaderBuild, upstream's inner class, comes with
--     the buildings, and with it the loading. The dynamic usage is live
--     over anything with its shouldConsume and hasBattery.
--   - Rendering: drawPlanRegion. UI: the progress bar is stored by Block's
--     addBar, its contents error, as every bar's do.
local PayloadBlock = require("./PayloadBlock")

local PayloadLoader = setmetatable({}, PayloadBlock)
PayloadLoader.__index = PayloadLoader

export type PayloadLoader = any

local function notPorted(what: string): never
	error(`PayloadLoader: not yet ported ({what})`, 3)
end

function PayloadLoader.construct(self: PayloadLoader, name: string)
	PayloadBlock.construct(self, name)
	self.timerLoad = self.timers
	self.timers += 1

	self.loadTime = 2
	self.itemsLoaded = 8
	self.liquidsLoaded = 40
	self.maxBlockSize = 3
	self.maxPowerConsumption = 40
	self.loadPowerDynamic = true

	self.overRegion = nil

	--initialized in init(), do not touch
	self.basePowerUse = 0

	self.hasItems = true
	self.hasLiquids = true
	self.hasPower = true
	self.itemCapacity = 100
	self.liquidCapacity = 100
	self.update = true
	self.outputsPayload = true
	self.size = 3
	self.rotate = true
	self.canOverdrive = false
end

function PayloadLoader.new(name: string): PayloadLoader
	local self = setmetatable({}, PayloadLoader)
	PayloadLoader.construct(self, name)
	return self
end

function PayloadLoader.icons(self: PayloadLoader): { any }
	return { self.region, self.inRegion, self.outRegion, self.topRegion }
end

function PayloadLoader.outputsItems(_self: PayloadLoader): boolean
	return false
end

function PayloadLoader.setBars(self: PayloadLoader)
	PayloadBlock.setBars(self)

	self:addBar("progress", function(_entity: any): any
		return notPorted("UI")
	end)
end

function PayloadLoader.drawPlanRegion(_self: PayloadLoader, _plan: any, _list: any)
	notPorted("rendering")
end

function PayloadLoader.init(self: PayloadLoader)
	self:convertConsumers()

	if self.loadPowerDynamic then
		self.basePowerUse = if self.consPower ~= nil then self.consPower.usage else 0
		self:consumePowerDynamic(self.basePowerUse, function(loader: any): number
			if not loader:shouldConsume() then
				return 0
			end
			if loader:hasBattery() and not loader.exporting then
				return self.maxPowerConsumption + self.basePowerUse
			end
			return self.basePowerUse
		end)
	end

	PayloadBlock.init(self)
end

-- Whether x is a PayloadLoader: its class, or a superclass of its class, is PayloadLoader.
function PayloadLoader.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == PayloadLoader then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return PayloadLoader
