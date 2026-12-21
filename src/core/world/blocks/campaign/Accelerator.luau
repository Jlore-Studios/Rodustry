--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/campaign/Accelerator.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: partial: the data, init's capacities and item consumer and the bar slot; no building or stats.

-- The interplanetary accelerator: fed one core's worth of items and a
-- battery buffer of power, it builds that core and launches it to a
-- sector of another planet. init sizes the hold from the launch block's
-- requirements: capacities holds each item's amount at the item's id,
-- itemCapacity their sum, and one item consumer takes the whole bill.
--
-- The translation: capacities is a Java array, so its slots sit at id + 1
-- and its length is the item count, as Block's filters' do. The zoom
-- interps are Interp's pow4In function, one function in both fields, as
-- upstream's one instance is. lightningLaunchChance is a double upstream.
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - The building: AcceleratorBuild, upstream's inner class, comes with
--     the buildings, and with it the core building, the launch and its
--     LaunchAnimator work (the charge rings, the lightning, the zooms);
--     the launch data below is what it will read.
--   - The sounds (a RandomSound among them) are nil, as every block's
--     sounds are, and the arrow regions stay nil. setBars still stores
--     the power buffer bar slot, which errors when opened.
local Block = require("../../Block")
local Blocks = require("../../../content/Blocks")
local Interp = require("../../../arc/math/Interp")
local Num = require("../../../java/Num")
local Pal = require("../../../graphics/Pal")
local Vars = require("../../../Vars")

local f32 = Num.f32

local Accelerator = setmetatable({}, Block)
Accelerator.__index = Accelerator

export type Accelerator = any

local function notPorted(what: string): never
	error(`Accelerator: not yet ported ({what})`, 3)
end

function Accelerator.construct(self: Accelerator, name: string)
	Block.construct(self, name)
	self.arrowRegion = nil
	self.selectArrowRegion = nil

	-- Core block that is launched. Should match the starting core of the planet being launched to.
	self.launchBlock = Blocks.coreNucleus
	self.powerBufferRequirement = 0
	-- Override for planets that this block can launch to. If nil, the planet's launch candidates are used.
	self.launchCandidates = nil

	self.lightningSound = nil -- a RandomSound of the accelerator lightning sounds (sounds aren't ported)
	self.lightningSoundVolume = f32(0.85)
	self.chargeSound = nil -- Sounds.acceleratorCharge (sounds aren't ported)
	self.launchSound = nil -- Sounds.acceleratorLaunch (sounds aren't ported)
	self.constructSound = nil -- Sounds.acceleratorConstruct (sounds aren't ported)
	self.launchDuration = 120
	self.chargeDuration = 220
	self.buildDuration = 120
	self.landZoomInterp = Interp.pow4In
	self.chargeZoomInterp = Interp.pow4In
	self.landZoomFrom = f32(0.02)
	self.landZoomTo = 4
	self.chargeZoomTo = 5

	self.chargeRings = 4
	self.ringRadBase = 60
	self.ringRadSpacing = 25
	self.ringRadPow = f32(1.6)
	self.ringStroke = 3
	self.ringSpeedup = f32(1.4)
	self.chargeRingMerge = 2
	self.ringArrowRad = 3
	self.ringHandleTilt = f32(0.8)
	self.ringHandleLen = 30
	self.ringColor = Pal.accent

	self.launchLightning = 20
	self.lightningColor = Pal.accent
	self.lightningDamage = 40
	self.lightningOffset = 24
	self.lightningLengthMin = 5
	self.lightningLengthMax = 25
	self.lightningLaunchChance = 0.8

	self.capacities = {}

	self.update = true
	self.solid = true
	self.hasItems = true
	self.hasPower = true
	self.itemCapacity = 8000
	self.configurable = true
	self.emitLight = true
	self.lightRadius = 70
	self.lightColor = Pal.accent
end

function Accelerator.new(name: string): Accelerator
	local self = setmetatable({}, Accelerator)
	Accelerator.construct(self, name)
	return self
end

function Accelerator.init(self: Accelerator)
	self.itemCapacity = 0
	self.capacities = table.create(Vars.content:items().size, 0)
	for _, stack in self.launchBlock.requirements do
		self.capacities[stack.item.id + 1] = stack.amount
		self.itemCapacity += stack.amount
	end
	self:consumeItems(self.launchBlock.requirements)
	Block.init(self)
end

function Accelerator.checkContentArrayCapacity(self: Accelerator, items: number, liquids: number)
	Block.checkContentArrayCapacity(self, items, liquids)
	if #self.capacities ~= items then
		local out = table.create(items, 0)
		table.move(self.capacities, 1, math.min(#self.capacities, items), 1, out)
		self.capacities = out
	end
end

function Accelerator.setBars(self: Accelerator)
	Block.setBars(self)

	if self.powerBufferRequirement > 0 then
		self:addBar("powerBufferRequirement", function(_b: any): any
			return notPorted("UI")
		end)
	end
end

function Accelerator.outputsItems(_self: Accelerator): boolean
	return false
end

-- Whether x is an Accelerator: its class, or a superclass of its class, is Accelerator.
function Accelerator.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == Accelerator then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return Accelerator
