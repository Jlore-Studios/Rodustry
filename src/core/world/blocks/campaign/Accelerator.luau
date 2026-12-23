--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/campaign/Accelerator.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: partial: all but the launch cutscene and the UI; the field progress is progressField.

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
-- Not yet ported, each path erroring so (port/status.json):
--   - The launch: buildConfiguration past its guard (the planet dialog picks the sector), and the cutscene the
--     renderer runs (beginLaunch, updateLaunch, zoomLaunch). The sounds are nil, as every block's are.
--   - Rendering: drawLaunch, the renderer's. UI: the bar's contents, getCursor. drawSelect's text waits in Block.drawPlaceText, for fonts.
local Angles = require("../../../arc/math/Angles")
local Blending = require("../../../arc/graphics/Blending")
local Block = require("../../Block")
local Blocks = require("../../../content/Blocks")
local Building = require("../../../entities/Building")
local Core = require("../../../arc/Core")
local Draw = require("../../../arc/graphics/g2d/Draw")
local Drawf = require("../../../graphics/Drawf")
local Fill = require("../../../arc/graphics/g2d/Fill")
local Interp = require("../../../arc/math/Interp")
local LaunchAnimator = require("../LaunchAnimator")
local Layer = require("../../../graphics/Layer")
local Lines = require("../../../arc/graphics/g2d/Lines")
local Mathf = require("../../../arc/math/Mathf")
local Num = require("../../../java/Num")
local Pal = require("../../../graphics/Pal")
local Shaders = require("../../../graphics/Shaders")
local Time = require("../../../arc/util/Time")
local Tmp = require("../../../arc/util/Tmp")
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

-- AcceleratorBuild (LaunchAnimator). progress is a field and a method upstream, so the field is progressField, and the
-- block's launchDuration beside the building's launchDuration() is self.block.launchDuration.
local AcceleratorBuild = setmetatable({}, Building)
AcceleratorBuild.__index = AcceleratorBuild
Accelerator.AcceleratorBuild = AcceleratorBuild
Accelerator.buildClass = AcceleratorBuild
AcceleratorBuild[LaunchAnimator :: any] = true

export type AcceleratorBuild = any

function AcceleratorBuild.construct(self: AcceleratorBuild, block: any)
	Building.construct(self, block)
	self.heat = 0
	self.statusLerp = 0
	self.progressField = 0
	self.time = 0
	self.launchHeat = 0
	self.launching = false
	self.launchTime = 0

	self.cloudSeed = 0
end

function AcceleratorBuild.updateTile(self: AcceleratorBuild)
	Building.updateTile(self)
	self.heat = Mathf.lerpDelta(self.heat, if self.launching then 1 else self.efficiency, f32(0.05))
	self.statusLerp = Mathf.lerpDelta(self.statusLerp, self.power.status, f32(0.05))

	if not self.launching then
		self.time = f32(self.time + f32(Time.delta * self.efficiency))
	else
		self.time = Mathf.slerpDelta(self.time, 0, f32(0.4))
	end

	self.launchHeat = Mathf.lerpDelta(self.launchHeat, if self.launching then 1 else 0, f32(0.1))

	if self.efficiency >= 0 then
		self.progressField = f32(self.progressField + f32(f32(Time.delta * self.efficiency) / self.block.buildDuration))
		self.progressField = Num.min(self.progressField, 1)
	end
end

function AcceleratorBuild.progress(self: AcceleratorBuild): number
	return self.progressField
end

function AcceleratorBuild.isCoreBuilt(self: AcceleratorBuild): boolean
	return self.progressField >= 1
end

function AcceleratorBuild.draw(self: AcceleratorBuild)
	(Building :: any).draw(self)

	local block, x, y = self.block, self.x, self.y
	local launchBlock = block.launchBlock

	for l = 0, 3 do
		local length = 7 + l * 5
		Draw.color(
			Tmp.c1:set(Pal.darkMetal):lerp(self.team.color, self.statusLerp),
			Pal.darkMetal,
			Mathf.absin(f32(Time.time + l * 50), 10, 1)
		)

		for i = 0, 3 do
			local rot = i * 90 + 45
			Draw.rect(block.arrowRegion, x + Angles.trnsx(rot, length), y + Angles.trnsy(rot, length), rot + 180)
		end
	end

	if self.launching then
		local charge = f32(self.launchTime / block.chargeDuration)
		Draw.reset()

		Draw.blend(Blending.additive)
		Fill.light(
			x,
			y,
			15,
			launchBlock.size * Vars.tilesize,
			Tmp.c2:set(Pal.accent):aFloat(charge),
			Tmp.c1:set(Pal.accent):aFloat(0)
		)
		Draw.blend()

		Draw.rect(launchBlock.fullIcon, x, y)

		Draw.z(Layer.bullet)
		Draw.mixcol(Pal.accent, Mathf.clamp(charge))
		Draw.color(1, 1, 1, Interp.pow2In(Mathf.clamp(f32(charge * f32(0.7)))))
		Draw.rect(launchBlock.fullIcon, x, y)
		Draw.reset()
	else
		Drawf.shadow(x, y, launchBlock.size * Vars.tilesize * 2, self.progressField)
		Draw.draw(Layer.blockBuilding, function()
			Draw.color(Pal.accent, self.heat)

			local shader = Shaders.blockbuild
			for _, region in launchBlock:getGeneratedIcons() do
				shader.region = region
				shader.time = self.time
				shader.progress = self.progressField

				Draw.rect(region, x, y)
				Draw.flush()
			end

			Draw.color()
		end)
	end

	Draw.reset()

	local heat, launchHeat, spin = self.heat, self.launchHeat, f32(self.time / 2)
	if heat < f32(0.0001) then
		return
	end

	local rad = block.size * Vars.tilesize / 2 * 0.74 * Mathf.lerp(1, 1.3, launchHeat)

	Draw.z(Layer.bullet - 0.0001)
	Lines.stroke(1.75 * heat, Pal.accent)
	Lines.square(x, y, rad * 1.22, Mathf.lerp(45, 0, launchHeat))

	--TODO: lock time when launching

	Lines.stroke(3 * heat, Pal.accent)
	Lines.square(x, y, rad * Mathf.lerp(1, 1.3, launchHeat), f32(45 + spin))
	Lines.square(x, y, rad * Mathf.lerp(1, 1.8, launchHeat), f32(Mathf.lerp(45, 0, launchHeat) - spin))

	Draw.color(self.team.color)
	Draw.alpha(Mathf.clamp(f32(heat * 3)))

	for i = 0, 3 do
		local rot = f32(i * 90 + 45 + f32(math.fmod(f32(-self.time / 3), 360)))
		local length = 26 * heat * Mathf.lerp(1, 1.5, launchHeat)
		Draw.rect(block.arrowRegion, x + Angles.trnsx(rot, length), y + Angles.trnsy(rot, length), rot + 180)
	end

	Draw.reset()
end

function AcceleratorBuild.drawLight(self: AcceleratorBuild)
	local block = self.block
	Drawf.light(self.x, self.y, block.lightRadius, block.lightColor, self.launchHeat)
end

function AcceleratorBuild.canLaunch(self: AcceleratorBuild): boolean
	return self:isValid()
		and not Vars.net:client()
		and Vars.state:isCampaign()
		and self.efficiency > 0
		and self.power.graph:getBatteryStored() >= f32(self.block.powerBufferRequirement - f32(0.00001))
		and self.progressField >= 1
		and not self.launching
end

function AcceleratorBuild.getCursor(_self: AcceleratorBuild): any
	return notPorted("UI")
end

function AcceleratorBuild.drawSelect(self: AcceleratorBuild)
	(Building :: any).drawSelect(self)

	if self.power.graph:getBatteryStored() < self.block.powerBufferRequirement and not self.launching then
		self.block:drawPlaceText(Core.bundle:get("bar.nobatterypower"), self.tile.x, self.tile.y, false)
	end
end

-- Past its guard, the planet dialog picks the sector, and the launch it starts runs from there.
function AcceleratorBuild.buildConfiguration(self: AcceleratorBuild, _table: any)
	self:deselect()

	if not self:canLaunch() then
		return
	end

	notPorted("UI")
end

function AcceleratorBuild.getMaximumAccepted(self: AcceleratorBuild, item: any): number
	return self.block.capacities[item.id + 1] + (if self:isCoreBuilt() then self.block.launchBlock.itemCapacity else 0)
end

function AcceleratorBuild.acceptItem(self: AcceleratorBuild, _source: any, item: any): boolean
	return self.items:get(item) < self:getMaximumAccepted(item)
end

function AcceleratorBuild.version(_self: AcceleratorBuild): number
	return 1
end

function AcceleratorBuild.write(self: AcceleratorBuild, write: any)
	Building.write(self, write)
	write:f(self.progressField)
end

function AcceleratorBuild.read(self: AcceleratorBuild, read: any, revision: number)
	Building.read(self, read, revision)

	if revision >= 1 then
		self.progressField = read:f()
	end
end

--launch animator stuff:
AcceleratorBuild.drawLaunchGlobalZ = function(_self: AcceleratorBuild)
	notPorted("rendering")
end

function AcceleratorBuild.launchDuration(self: AcceleratorBuild): number
	return f32(self.block.launchDuration + self.block.chargeDuration)
end

function AcceleratorBuild.landMusic(_self: AcceleratorBuild): any
	return nil
end

-- The renderer calls this, zoomLaunch and updateLaunch while its launch cutscene runs, on a client.
function AcceleratorBuild.beginLaunch(_self: AcceleratorBuild, launching: boolean)
	if not launching then
		return
	end

	notPorted("rendering")
end

function AcceleratorBuild.endLaunch(self: AcceleratorBuild)
	self.launching = false
	self.launchTime = 0
end

function AcceleratorBuild.zoomLaunch(_self: AcceleratorBuild): number
	return notPorted("rendering")
end

function AcceleratorBuild.updateLaunch(_self: AcceleratorBuild)
	notPorted("rendering")
end

function AcceleratorBuild.drawLaunch(_self: AcceleratorBuild)
	notPorted("rendering")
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
