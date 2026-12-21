--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/payloads/PayloadUnloader.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: partial: the data and the output reads; no building.

-- The loader in reverse: drains a carried container's items and liquid,
-- draws its battery's charge out as power (up to maxPowerUnload a tick),
-- dumps what it drains offloadSpeed at a time, and slides the block out
-- empty. Its power stays the plain consumer (loadPowerDynamic off).
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - The building: PayloadUnloaderBuild, upstream's inner class, comes
--     with the buildings, and with it the unloading.
local PayloadLoader = require("./PayloadLoader")

local PayloadUnloader = setmetatable({}, PayloadLoader)
PayloadUnloader.__index = PayloadUnloader

export type PayloadUnloader = any

function PayloadUnloader.construct(self: PayloadUnloader, name: string)
	PayloadLoader.construct(self, name)
	self.offloadSpeed = 4
	--per frame
	self.maxPowerUnload = 80

	self.outputsPower = true
	self.consumesPower = true
	self.outputsLiquid = true
	self.loadPowerDynamic = false
	self.canOverdrive = false
end

function PayloadUnloader.new(name: string): PayloadUnloader
	local self = setmetatable({}, PayloadUnloader)
	PayloadUnloader.construct(self, name)
	return self
end

function PayloadUnloader.outputsItems(_self: PayloadUnloader): boolean
	return true
end

function PayloadUnloader.rotatedOutput(_self: PayloadUnloader, _x: number, _y: number, _destination: any?): boolean
	return false
end

-- Whether x is a PayloadUnloader: its class, or a superclass of its class, is PayloadUnloader.
function PayloadUnloader.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == PayloadUnloader then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return PayloadUnloader
