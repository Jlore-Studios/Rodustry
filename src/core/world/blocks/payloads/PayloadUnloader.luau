--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/payloads/PayloadUnloader.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the building's outer fields are read off its block.

-- The loader in reverse: drains a carried container's items and liquid,
-- draws its battery's charge out as power (up to maxPowerUnload a tick),
-- dumps what it drains offloadSpeed at a time, and slides the block out
-- empty. Its power stays the plain consumer (loadPowerDynamic off).
local Num = require("../../../java/Num")
local PayloadLoader = require("./PayloadLoader")
local Vars = require("../../../Vars")

local f32 = Num.f32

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

local PayloadLoaderBuild = PayloadLoader.PayloadLoaderBuild
local PayloadUnloaderBuild = setmetatable({}, PayloadLoaderBuild)
PayloadUnloaderBuild.__index = PayloadUnloaderBuild
PayloadUnloader.PayloadUnloaderBuild = PayloadUnloaderBuild
PayloadUnloader.buildClass = PayloadUnloaderBuild

export type PayloadUnloaderBuild = any

function PayloadUnloaderBuild.construct(self: PayloadUnloaderBuild, block: any)
	PayloadLoaderBuild.construct(self, block)
	self.lastOutputPower = 0
end

function PayloadUnloaderBuild.acceptItem(_self: PayloadUnloaderBuild, _source: any, _item: any): boolean
	return false
end

function PayloadUnloaderBuild.acceptLiquid(_self: PayloadUnloaderBuild, _source: any, _liquid: any): boolean
	return false
end

function PayloadUnloaderBuild.getPowerProduction(self: PayloadUnloaderBuild): number
	return self.lastOutputPower
end

function PayloadUnloaderBuild.updateTile(self: PayloadUnloaderBuild)
	if self.payload ~= nil then
		self.payload:update(nil, self)
		if self.payload:isDead() then
			self.payload = nil
		end
	end
	self.lastOutputPower = 0

	local block = self.block
	local items, liquids = self.items, self.liquids
	if self:shouldExport() then
		local held = self.payload:block()
		--one-use, disposable block
		if held.instantDeconstruct then
			held.breakEffect:at(self, held.size)
			self.payload = nil
		else
			self:moveOutPayload()
		end
	elseif self:moveInPayload() then
		local payload = self.payload
		local held = payload:block()
		local build = payload.build

		--unload items
		if held.hasItems and not self:full() then
			if self.efficiency > f32(0.01) and self:timer(block.timerLoad, f32(block.loadTime / self.efficiency)) then
				--load up items a set amount of times
				local j = 0
				while j < block.itemsLoaded and not self:full() do
					for i = 0, items:length() - 1 do
						if build.items:get(i) > 0 then
							local item = Vars.content:item(i)
							build.items:remove(item, 1)
							items:add(item, 1)
							break
						end
					end
					j += 1
				end
			end
		end

		--unload liquids
		--TODO tile is null may crash
		if
			held.hasLiquids
			and build.liquids:currentAmount() >= f32(0.01)
			and (liquids:current() == build.liquids:current() or liquids:currentAmount() <= f32(0.2))
		then
			local liq = build.liquids:current()
			local remaining = f32(block.liquidCapacity - liquids:currentAmount())
			local flow =
				Num.min(Num.min(f32(block.liquidsLoaded * self:edelta()), remaining), build.liquids:currentAmount())

			liquids:add(liq, flow)
			build.liquids:remove(liq, flow)
		end

		if self:hasBattery() then
			local cap = held.consPower.capacity
			local total = f32(build.power.status * cap)
			local unloaded = Num.min(f32(block.maxPowerUnload * self:edelta()), total)
			self.lastOutputPower = unloaded
			build.power:setStatus(f32(build.power.status - f32(unloaded / cap)))
		end
	end

	self:dumpLiquid(liquids:current())
	for _ = 1, block.offloadSpeed do
		self:dumpAccumulate()
	end
end

function PayloadUnloaderBuild.full(self: PayloadUnloaderBuild): boolean
	return self.items:total() >= self.block.itemCapacity
end

function PayloadUnloaderBuild.shouldExport(self: PayloadUnloaderBuild): boolean
	local payload = self.payload
	if payload == nil then
		return false
	end
	local held = payload:block()
	local build = payload.build
	return (not held.hasItems or build.items:isEmpty())
		and (not held.hasLiquids or build.liquids:currentAmount() <= f32(0.011))
		and (not self:hasBattery() or build.power.status <= f32(0.0000001))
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
