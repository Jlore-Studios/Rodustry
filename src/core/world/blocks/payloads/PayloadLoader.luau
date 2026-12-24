--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/payloads/PayloadLoader.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: none.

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
local Bar = require("../../../ui/Bar")
local Building = require("../../../entities/Building")
local BuildPayload = require("./BuildPayload")
local Core = require("../../../arc/Core")
local Draw = require("../../../arc/graphics/g2d/Draw")
local Layer = require("../../../graphics/Layer")
local Mathf = require("../../../arc/math/Mathf")
local Num = require("../../../java/Num")
local Pal = require("../../../graphics/Pal")
local PayloadBlock = require("./PayloadBlock")
local Vars = require("../../../Vars")

local f32 = Num.f32

local PayloadLoader = setmetatable({}, PayloadBlock)
PayloadLoader.__index = PayloadLoader

export type PayloadLoader = any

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

	self:addBar("progress", function(build: any): any
		return Bar.new(function(): string
			return Core.bundle:format(
				if build.payload ~= nil and build.payload:block().hasItems then "bar.items" else "bar.loadprogress",
				{
					if build.payload == nil or not build.payload:block().hasItems
						then 0
						else build.payload.build.items:total(),
				}
			)
		end, function(): any
			return Pal.items
		end, function(): number
			return build:fraction()
		end)
	end)
end

function PayloadLoader.drawPlanRegion(self: PayloadLoader, plan: any, _list: any)
	Draw.rect(self.region, plan:drawx(), plan:drawy())
	Draw.rect(self.inRegion, plan:drawx(), plan:drawy(), plan.rotation * 90)
	Draw.rect(self.outRegion, plan:drawx(), plan:drawy(), plan.rotation * 90)
	Draw.rect(self.topRegion, plan:drawx(), plan:drawy())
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

-- PayloadLoaderBuild: its payload is a BuildPayload, and exporting is set once that one can take no more.
local PayloadBlockBuild = PayloadBlock.PayloadBlockBuild
local PayloadLoaderBuild = setmetatable({}, PayloadBlockBuild)
PayloadLoaderBuild.__index = PayloadLoaderBuild
PayloadLoader.PayloadLoaderBuild = PayloadLoaderBuild
PayloadLoader.buildClass = PayloadLoaderBuild

export type PayloadLoaderBuild = any

-- source instanceof PayloadUnloaderBuild. The unloader's module extends this one, so it is required on first use.
local function isUnloader(source: any): boolean
	local PayloadUnloader = (require :: any)("./PayloadUnloader")
	return Building.instanceOf(source, PayloadUnloader.PayloadUnloaderBuild)
end

function PayloadLoaderBuild.construct(self: PayloadLoaderBuild, block: any)
	PayloadBlockBuild.construct(self, block)
	self.exporting = false
end

function PayloadLoaderBuild.acceptPayload(self: PayloadLoaderBuild, source: any, payload: any): boolean
	if
		not PayloadBlockBuild.acceptPayload(self, source, payload)
		or not payload:fits(self.block.maxBlockSize)
		or not BuildPayload.instanceOf(payload)
	then
		return false
	end
	local block = payload:block()
	return
		--item container
		(block.hasItems and block.unloadable and block.itemCapacity >= 10 and block.size <= self.block.maxBlockSize)
			--liquid container
			or (block.hasLiquids and block.liquidCapacity >= 10)
			--battery
			or (block.consPower ~= nil and block.consPower.buffered)
end

function PayloadLoaderBuild.handlePayload(self: PayloadLoaderBuild, source: any, payload: any)
	PayloadBlockBuild.handlePayload(self, source, payload)
	self.exporting = false
end

function PayloadLoaderBuild.acceptItem(self: PayloadLoaderBuild, source: any, _item: any): boolean
	return self.items:total() < self.block.itemCapacity and not isUnloader(source)
end

function PayloadLoaderBuild.acceptLiquid(self: PayloadLoaderBuild, source: any, liquid: any): boolean
	return (self.liquids:current() == liquid or self.liquids:currentAmount() < f32(0.2)) and not isUnloader(source)
end

function PayloadLoaderBuild.draw(self: PayloadLoaderBuild)
	local block = self.block
	Draw.rect(block.region, self.x, self.y)

	--draw input
	local fallback = true
	for i = 0, 3 do
		if self:blends(i) and i ~= self.rotation then
			Draw.rect(block.inRegion, self.x, self.y, i * 90 - 180)
			fallback = false
		end
	end
	if fallback then
		Draw.rect(block.inRegion, self.x, self.y, self.rotation * 90)
	end

	Draw.rect(block.outRegion, self.x, self.y, self:rotdeg())

	--drawn below payload so 3x3 blocks don't look even even weirder
	Draw.rect(block.topRegion, self.x, self.y)

	Draw.z(Layer.blockOver)
	self:drawPayload()

	if block.overRegion:found() then
		Draw.z(Layer.blockOver + 0.1)
		Draw.rect(block.overRegion, self.x, self.y)
	end
end

function PayloadLoaderBuild.updateTile(self: PayloadLoaderBuild)
	PayloadBlockBuild.updateTile(self)
	if self:shouldExport() then
		self:moveOutPayload()
	elseif self:moveInPayload() then
		local block = self.block
		local items, liquids = self.items, self.liquids
		local payload = self.payload
		local held = payload:block()
		local build = payload.build

		--load up items
		if held.hasItems and items:any() then
			local acceptedAny = true
			if self.efficiency > f32(0.01) and self:timer(block.timerLoad, f32(block.loadTime / self.efficiency)) then
				acceptedAny = false
				--load up items a set amount of times
				local j = 0
				while j < block.itemsLoaded and items:any() do
					for i = 0, items:length() - 1 do
						if items:get(i) > 0 then
							local item = Vars.content:item(i)
							if build:acceptItem(build, item) then
								build:handleItem(build, item)
								items:remove(item, 1)
								acceptedAny = true
								break
							elseif held.separateItemCapacity or held:consumesItem(item) then
								self.exporting = true
								break
							end
						end
					end
					j += 1
				end
			end
			if not acceptedAny then
				self.exporting = true
			end
		end

		--load up liquids
		if held.hasLiquids and liquids:currentAmount() >= f32(0.001) then
			local liq = liquids:current()
			local total = liquids:currentAmount()
			local flow = Num.min(
				Num.min(f32(block.liquidsLoaded * self:edelta()), f32(held.liquidCapacity - build.liquids:get(liq))),
				total
			)
			--TODO potential crash here
			if build:acceptLiquid(build, liq) then
				local LiquidVoid = (require :: any)("../sandbox/LiquidVoid")
				if not LiquidVoid.instanceOf(held) then
					build.liquids:add(liq, flow)
				end
				liquids:remove(liq, flow)
			else
				self.exporting = true
			end
		end

		--load up power
		if self:hasBattery() then
			--base power input that in raw units
			local powerInput = f32(self.power.status * f32(block.basePowerUse + block.maxPowerConsumption))
			--how much is actually usable
			local availableInput = Num.max(f32(powerInput - block.basePowerUse), 0)

			--charge the battery
			local cap = held.consPower.capacity
			build.power:setStatus(f32(build.power.status + f32(f32(availableInput / cap) * self:edelta())))

			--export if full
			if build.power.status >= 1 then
				self.exporting = true
				build.power:setStatus(Mathf.clamp(build.power.status))
			end
		end
	end
end

function PayloadLoaderBuild.fraction(self: PayloadLoaderBuild): number
	local payload = self.payload
	if payload == nil then
		return 0
	end
	local build = payload.build
	if build.items ~= nil then
		return f32(build.items:total() / build.block.itemCapacity)
	elseif build.liquids ~= nil then
		return f32(build.liquids:currentAmount() / payload:block().liquidCapacity)
	elseif self:hasBattery() then
		return build.power.status
	end
	return 0
end

function PayloadLoaderBuild.shouldExport(self: PayloadLoaderBuild): boolean
	local payload = self.payload
	if payload == nil then
		return false
	end
	if self.exporting then
		return true
	end
	local held = payload:block()
	local build = payload.build
	return (
		held.hasLiquids
		and self.liquids:currentAmount() >= f32(0.1)
		and build.liquids:currentAmount() >= f32(held.liquidCapacity - f32(0.001))
	)
		or (held.hasItems and self.items:any() and held.separateItemCapacity and Vars.content:items():containsBoolf(
			function(i: any): boolean
				return build.items:get(i) >= held.itemCapacity and self.items:has(i)
			end
		))
		or (self:hasBattery() and build.power.status >= f32(0.999999999))
end

function PayloadLoaderBuild.hasBattery(self: PayloadLoaderBuild): boolean
	return self.payload ~= nil and self.payload:block().consPower ~= nil and self.payload:block().consPower.buffered
end

function PayloadLoaderBuild.shouldConsume(self: PayloadLoaderBuild): boolean
	return self.payload ~= nil
end

function PayloadLoaderBuild.version(_self: PayloadLoaderBuild): number
	return 1
end

function PayloadLoaderBuild.write(self: PayloadLoaderBuild, write: any)
	PayloadBlockBuild.write(self, write)
	write:bool(self.exporting)
end

function PayloadLoaderBuild.read(self: PayloadLoaderBuild, read: any, revision: number)
	PayloadBlockBuild.read(self, read, revision)
	if revision >= 1 then
		self.exporting = read:bool()
	end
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
