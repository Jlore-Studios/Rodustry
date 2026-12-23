--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/campaign/Accelerator.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: partial: all but the planet dialog; the field progress is progressField.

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
-- beginLaunch and updateLaunch both strike lightning from the edge, one method here (strike); the fins that three
-- methods work out from the launch's time are liftFin and chargingFin.
-- Not yet ported, erroring so (port/status.json): buildConfiguration without a planet dialog (PlanetDialog, the game
-- lane's). drawSelect's text waits in Block.drawPlaceText, for fonts.
local Actions = require("../../../arc/scene/actions/Actions")
local Angles = require("../../../arc/math/Angles")
local Bar = require("../../../ui/Bar")
local Blending = require("../../../arc/graphics/Blending")
local Block = require("../../Block")
local Blocks = require("../../../content/Blocks")
local Building = require("../../../entities/Building")
local Color = require("../../../arc/graphics/Color")
local Core = require("../../../arc/Core")
local CoreBlock = require("../storage/CoreBlock")
local Draw = require("../../../arc/graphics/g2d/Draw")
local Drawf = require("../../../graphics/Drawf")
local Effect = require("../../../entities/Effect")
local Events = require("../../../arc/Events")
local EventType = require("../../../game/EventType")
local Fill = require("../../../arc/graphics/g2d/Fill")
local Fx = require("../../../content/Fx")
local Graphics = require("../../../arc/Graphics")
local Image = require("../../../arc/scene/ui/Image")
local Interp = require("../../../arc/math/Interp")
local ItemSeq = require("../../../type/ItemSeq")
local LaunchAnimator = require("../LaunchAnimator")
local Layer = require("../../../graphics/Layer")
local Lightning = require("../../../entities/Lightning")
local Lines = require("../../../arc/graphics/g2d/Lines")
local Mathf = require("../../../arc/math/Mathf")
local Num = require("../../../java/Num")
local Pal = require("../../../graphics/Pal")
local RandomSound = require("../../../arc/audio/RandomSound")
local Scl = require("../../../arc/scene/ui/layout/Scl")
local Shaders = require("../../../graphics/Shaders")
local Sounds = require("../../../gen/Sounds")
local Texture = require("../../../arc/graphics/Texture")
local Time = require("../../../arc/util/Time")
local Tmp = require("../../../arc/util/Tmp")
local Touchable = require("../../../arc/scene/event/Touchable")
local UI = require("../../../core/UI")
local Vars = require("../../../Vars")

local f32 = Num.f32
local SystemCursor = Graphics.Cursor.SystemCursor

local Accelerator = setmetatable({}, Block)
Accelerator.__index = Accelerator

export type Accelerator = any

local function notPorted(what: string): never
	error(`Accelerator: not yet ported ({what})`, 3)
end

-- Java's (long) cast of a float that is never negative.
local function toLong(x: number): number
	return math.floor(x)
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

	self.lightningSound =
		RandomSound.new({ Sounds.acceleratorLightning1, Sounds.acceleratorLightning2, Sounds.shootArc })
	self.lightningSoundVolume = f32(0.85)
	self.chargeSound = Sounds.acceleratorCharge
	self.launchSound = Sounds.acceleratorLaunch
	self.constructSound = Sounds.acceleratorConstruct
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
		self:addBar("powerBufferRequirement", function(b: any): any
			return Bar.new(function(): string
				return Core.bundle:format("bar.powerbuffer", {
					UI.formatAmount(toLong(b.power.graph:getBatteryStored())),
					UI.formatAmount(toLong(self.powerBufferRequirement)),
				})
			end, function(): any
				return Pal.powerBar
			end, function(): number
				return f32(b.power.graph:getBatteryStored() / self.powerBufferRequirement)
			end)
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

function AcceleratorBuild.getCursor(self: AcceleratorBuild): any
	return if self:canLaunch() then SystemCursor.hand else (Building :: any).getCursor(self)
end

function AcceleratorBuild.drawSelect(self: AcceleratorBuild)
	(Building :: any).drawSelect(self)

	if self.power.graph:getBatteryStored() < self.block.powerBufferRequirement and not self.launching then
		self.block:drawPlaceText(Core.bundle:get("bar.nobatterypower"), self.tile.x, self.tile.y, false)
	end
end

-- The planet dialog picks the sector, and the launch it starts runs from there.
function AcceleratorBuild.buildConfiguration(self: AcceleratorBuild, _table: any)
	self:deselect()

	if not self:canLaunch() then
		return
	end

	local ui, state, block = Vars.ui :: any, Vars.state, self.block
	if ui == nil or ui.planet == nil then
		notPorted("PlanetDialog")
	end

	local from: any = state.rules.sector
	local candidates = if block.launchCandidates == nil then from.planet.launchCandidates else block.launchCandidates
	ui.planet:showPlanetLaunch(from, candidates, function(sector: any)
		if self:canLaunch() then
			self:consume()
			local resources = ItemSeq.new()
			resources:add(self.items)
			self.items:clear()

			self.power.graph:useBatteries(block.powerBufferRequirement)
			self.progressField = 0

			local renderer: any = Vars.renderer
			renderer:showLaunch(self)

			Time.runTask(f32(self:launchDuration() - 6), function()
				--unlock right before launch
				self.launching = false
				sector.planet.unlockedOnLand:each(function(content: any)
					content:unlock()
				end)

				local universe: any = Vars.universe
				universe:clearLoadoutInfo()
				universe:updateLaunchResources(resources)
				universe:updateLoadout(block.launchBlock)

				local control: any = (Vars :: any).control
				control:playSector(sector)
			end)
		end
	end)

	Events.fire(EventType.Trigger.acceleratorUse)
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

function AcceleratorBuild.launchDuration(self: AcceleratorBuild): number
	return f32(self.block.launchDuration + self.block.chargeDuration)
end

function AcceleratorBuild.landMusic(_self: AcceleratorBuild): any
	return nil
end

function AcceleratorBuild.beginLaunch(self: AcceleratorBuild, launching: boolean)
	if not launching then
		return
	end

	local block = self.block
	self.launching = true
	Fx.coreLaunchConstruct:at(self.x, self.y, block.launchBlock.size)

	self.cloudSeed = Mathf.random(1)
	local margin = 30

	local image = Image.new()
	image.color.a = 0
	image.touchableField = Touchable.disabled
	image:setFillParent(true)
	image:actions({
		Actions.delay(f32(f32(self:launchDuration() - margin) / 60)),
		Actions.fadeIn(f32(margin / 60), Interp.pow2In),
		Actions.delay(f32(6 / 60)),
		Actions.remove(),
	})
	image:update(function()
		local ui: any = Vars.ui
		image:toFront()
		ui.loadfrag:toFront()
		if Vars.state:isMenu() then
			image:remove()
		end
	end)
	Core.scene:add(image)
	block.chargeSound:at(self)
	block.constructSound:at(self)

	Time.run(block.chargeDuration, function()
		Fx.coreLaunchConstruct:at(self.x, self.y, block.launchBlock.size)
		Fx.launchAccelerator:at(self.x, self.y)
		Effect.shake(10, 14, self)
		block.launchSound:at(self)

		for _ = 1, block.launchLightning do
			self:strike(Mathf.random(360))
		end

		local spacing = 12
		for fi = 0, 12 do
			Time.run(fi * 2, function()
				local radius = f32(f32(block.size / 2) + 1 + spacing * fi)
				local rays = Mathf.ceil(f32(f32(f32(radius * Mathf.PI) * 2) / 6))
				for r = 0, rays - 1 do
					if Mathf.chance(f32(f32(0.7) - f32(fi * f32(0.02)))) then
						local angle = f32(r * 360 / rays)
						local ox, oy = Angles.trnsx(angle, radius), Angles.trnsy(angle, radius)
						local t: any = Vars.world:tileWorld(f32(self.x + ox), f32(self.y + oy))
						if t ~= nil then
							Fx.coreLandDust:at(
								t:worldx(),
								t:worldy(),
								f32(angle + Mathf.range(30)),
								Tmp.c1:set(t:floor().mapColor):mul(f32(f32(1.7) + Mathf.range(f32(0.15))))
							)
						end
					end
				end
			end)
		end
	end)
end

-- Lightning from the edge at an angle, which beginLaunch and updateLaunch each write out in Java.
function AcceleratorBuild.strike(self: AcceleratorBuild, a: number)
	local block = self.block
	Lightning.create(
		self.team,
		block.lightningColor,
		block.lightningDamage,
		f32(self.x + Angles.trnsx(a, block.lightningOffset)),
		f32(self.y + Angles.trnsy(a, block.lightningOffset)),
		a,
		Mathf.randomInt(block.lightningLengthMin, block.lightningLengthMax)
	)
end

function AcceleratorBuild.endLaunch(self: AcceleratorBuild)
	self.launching = false
	self.launchTime = 0
end

-- How much of the launch is the charge, before the core lifts off.
local function chargePart(block: any): number
	return f32(block.chargeDuration / f32(block.launchDuration + block.chargeDuration))
end

-- fin once the core lifts off: 1 to 0. It is 1 while the accelerator charges.
local function liftFin(block: any, rawFin: number): number
	local part = chargePart(block)
	return f32(1 - f32(Mathf.clamp(f32(f32(1 - rawFin) - part)) / f32(1 - part)))
end

-- chargeFin: 1 to 0 as the accelerator charges.
local function chargingFin(block: any, rawFin: number): number
	return f32(1 - Mathf.clamp(f32(f32(1 - rawFin) / chargePart(block))))
end

function AcceleratorBuild.zoomLaunch(self: AcceleratorBuild): number
	local renderer: any, block = Vars.renderer, self.block
	local rawTime = f32(self:launchDuration() - renderer:getLandTime())
	local shake = if rawTime < block.chargeDuration
		then Interp.pow10In(Mathf.clamp(f32(rawTime / block.chargeDuration)))
		else 0

	Core.camera.position:set(self.x, self.y):add(Tmp.v1:setToRandomDirection():scl(f32(shake * 2)))

	if rawTime < block.chargeDuration then
		local fin = f32(rawTime / block.chargeDuration)

		return Interp.apply(block.chargeZoomInterp, Scl.scl(block.landZoomTo), Scl.scl(block.chargeZoomTo), fin)
	else
		local fin = liftFin(block, renderer:getLandTimeIn())

		return Interp.apply(block.landZoomInterp, Scl.scl(block.landZoomFrom), Scl.scl(block.landZoomTo), fin)
	end
end

function AcceleratorBuild.updateLaunch(self: AcceleratorBuild)
	local renderer: any, block = Vars.renderer, self.block
	local in_ = f32(renderer:getLandTimeIn() * self:launchDuration())
	self.launchTime = f32(self:launchDuration() - in_)

	local chargeFout = f32(1 - chargingFin(block, renderer:getLandTimeIn()))

	if in_ > block.launchDuration then
		if Mathf.chanceDelta(block.lightningLaunchChance * Interp.pow3In(chargeFout)) then
			local a = Mathf.random(360)
			block.lightningSound:at(self, f32(1 + Mathf.range(f32(0.1))), block.lightningSoundVolume)
			self:strike(a)
		end
	end
end

function AcceleratorBuild.drawLaunch(self: AcceleratorBuild)
	local renderer: any, rules: any = Vars.renderer, Vars.state.rules
	local block, x, y = self.block, self.x, self.y
	local clouds = Core.assets:get("sprites/clouds.png", Texture)

	local rawTime = f32(self:launchDuration() - renderer:getLandTime())
	local fin = liftFin(block, renderer:getLandTimeIn())

	local cameraScl = renderer:getDisplayScale()

	local fout = f32(1 - fin)
	local scl = f32(Scl.scl(4) / cameraScl)
	local pfin, pf = Interp.pow3Out(fin), Interp.pow2In(fout)

	--draw particles
	Draw.color(Pal.lightTrail)
	Angles.randLenVectorsParticle(
		1,
		pfin,
		100,
		f32(f32(800 * scl) * pfin),
		function(ax: number, ay: number, ffin: number, _ffout: number)
			Lines.stroke(f32(f32(f32(scl * ffin) * pf) * 3))
			Lines.lineAngle(x + ax, y + ay, Mathf.angle(ax, ay), f32(f32(f32(ffin * 20) + 1) * scl))
		end
	)
	Draw.color()

	if rawTime >= block.chargeDuration then
		self:drawLanding(fin, x, y)
	end

	Draw.color()
	Draw.mixcol(Color.white, Interp.pow5In(fout))

	--accent tint indicating that the core was just constructed
	if renderer:isLaunching() then
		local f = Mathf.clamp(f32(1 - f32(fout * 12)))
		if f > f32(0.001) then
			Draw.mixcol(Pal.accent, f)
		end
	end

	--draw clouds
	if rules.cloudColor.a > f32(0.0001) then
		local camera = Core.camera
		local position, width, height = camera.position, camera.width, camera.height
		local scaling = CoreBlock.cloudScaling
		local sscl =
			f32(math.max(f32(1 + f32(Mathf.clamp(f32(fin + CoreBlock.cfinOffset)) * CoreBlock.cfinScl)), 0) * cameraScl)

		Tmp.tr1:set(clouds)
		Tmp.tr1:set(
			f32(f32(position.x - f32(f32(width / 2) * sscl)) / scaling),
			f32(f32(position.y - f32(f32(height / 2) * sscl)) / scaling),
			f32(f32(position.x + f32(f32(width / 2) * sscl)) / scaling),
			f32(f32(position.y + f32(f32(height / 2) * sscl)) / scaling)
		)

		Tmp.tr1:scroll(f32(10 * self.cloudSeed), f32(10 * self.cloudSeed))

		Draw.alpha(
			f32(Mathf.sample(CoreBlock.cloudAlphas, f32(fin + CoreBlock.calphaFinOffset)) * CoreBlock.cloudAlpha)
		)
		Draw.mixcol(rules.cloudColor, rules.cloudColor.a)
		Draw.rect(Tmp.tr1, position.x, position.y, width, height)
		Draw.reset()
	end
end

AcceleratorBuild.drawLaunchGlobalZ = function(self: AcceleratorBuild)
	local renderer: any, block = Vars.renderer, self.block
	local rawFin = renderer:getLandTimeIn()

	local fout = f32(1 - liftFin(block, rawFin))
	local chargeFout = f32(1 - chargingFin(block, rawFin))

	--fade out rings during launch.
	chargeFout = Mathf.clamp(f32(chargeFout - f32(fout * 2)))

	local spacing = f32(1 / f32(block.chargeRings + block.chargeRingMerge))

	for i = 0, block.chargeRings - 1 do
		local cfin = Mathf.clamp(
			f32(
				f32(f32(chargeFout * block.ringSpeedup) - f32(spacing * i))
					/ f32(spacing * f32(1 + block.chargeRingMerge))
			)
		)
		if cfin > 0 then
			self:drawRing(f32(block.ringRadBase + f32(block.ringRadSpacing * Mathf.pow(i, block.ringRadPow))), cfin)
		end
	end
end

function AcceleratorBuild.drawRing(self: AcceleratorBuild, radius: number, fin: number)
	local block, x, y = self.block, self.x, self.y
	Draw.z(Layer.effect)

	local fout = f32(1 - fin)
	local rotate = f32(Interp.pow4In(fout) * 90)
	local rad = f32(radius + f32(20 * Interp.pow4In(fout)))

	Lines.stroke(f32(block.ringStroke * fin), block.ringColor)

	Draw.color(Pal.command, block.ringColor, fin)

	--handles
	for i = 0, 3 do
		local angle = f32(i * 90 + 45 + rotate)
		local len, tilted = block.ringHandleLen, f32(rad * block.ringHandleTilt)
		Lines.beginLine()
		Lines.linePoint(Tmp.v1:trns(f32(angle - len), tilted):add(x, y))
		Lines.linePoint(Tmp.v2:trns(angle, rad):add(x, y))
		Lines.linePoint(Tmp.v3:trns(f32(angle + len), tilted):add(x, y))
		Lines.endLine(false)
	end

	Draw.scl(fin)

	--selection triangles
	for i = 0, 3 do
		local angle = f32(i * 90 + rotate)

		Draw.rect(
			block.selectArrowRegion,
			x + Angles.trnsx(angle, rad),
			y + Angles.trnsy(angle, rad),
			f32(angle + 180 + 45)
		)

		--shape variant:
		--Lines.poly(x + Angles.trnsx(angle, rad), y + Angles.trnsy(angle, rad), 3, ringArrowRad * fin, angle + 180f);
	end

	Draw.scl()
end

function AcceleratorBuild.drawLanding(self: AcceleratorBuild, fin: number, x: number, y: number)
	local renderer: any, block = Vars.renderer, self.block
	local launchBlock, team = block.launchBlock, self.team
	local size = launchBlock.size
	local rawTime = f32(self:launchDuration() - renderer:getLandTime())
	local fout = f32(1 - fin)

	local scl = if rawTime < block.chargeDuration then 1 else f32(Scl.scl(4) / renderer:getDisplayScale())
	local shake = 0
	local s = launchBlock.region.width * launchBlock.region:scl() * scl * 3.6 * Interp.pow2Out(fout)
	local rotation = f32(Interp.pow2In(fout) * 135)
	x += Mathf.range(shake)
	y += Mathf.range(shake)
	local thrustOpen = 0.25
	local thrusterFrame = if fin >= thrustOpen then 1 else f32(fin / thrustOpen)
	local thrusterSize = Mathf.sample(CoreBlock.thrusterSizes, fin)

	--when launching, thrusters stay out the entire time.
	if renderer:isLaunching() then
		local i = Interp.pow2Out
		thrusterFrame = i(Mathf.clamp(f32(fout * 13)))
		thrusterSize = i(Mathf.clamp(f32(fout * 9)))
	end

	Draw.color(Pal.lightTrail)
	--TODO spikier heat
	Draw.rect("circle-shadow", x, y, s, s)

	Draw.scl(scl)

	--draw thruster flame
	local strength = (1 + (size - 3) / 2.5) * scl * thrusterSize * (0.95 + Mathf.absin(2, 0.1))
	local offset = (size - 3) * 3 * scl

	for i = 0, 3 do
		Tmp.v1:trns(f32(i * 90 + rotation), 1)

		Tmp.v1:setLength((size * Vars.tilesize / 2 + 1) * scl + strength * 2 + offset)
		Draw.color(team.color)
		Fill.circle(Tmp.v1.x + x, Tmp.v1.y + y, 6 * strength)

		Tmp.v1:setLength((size * Vars.tilesize / 2 + 1) * scl + strength * 0.5 + offset)
		Draw.color(Color.white)
		Fill.circle(Tmp.v1.x + x, Tmp.v1.y + y, 3.5 * strength)
	end

	self:drawLandingThrusters(x, y, rotation, thrusterFrame)

	Drawf.spinSprite(launchBlock.region, x, y, rotation)

	Draw.alpha(Interp.pow4In(thrusterFrame))
	self:drawLandingThrusters(x, y, rotation, thrusterFrame)
	Draw.alpha(1)

	local teamRegion = launchBlock.teamRegions[team.id + 1]
	if teamRegion == launchBlock.teamRegion then
		Draw.color(team.color)
	end

	Drawf.spinSprite(teamRegion, x, y, rotation)

	Draw.color()
	Draw.scl()
	Draw.reset()
end

function AcceleratorBuild.drawLandingThrusters(
	self: AcceleratorBuild,
	x: number,
	y: number,
	rotation: number,
	frame: number
)
	local core = self.block.launchBlock
	local length = core.thrusterLength * (frame - 1) - 1 / 4
	local alpha = Draw.getColorAlpha()

	--two passes for consistent lighting
	for j = 0, 1 do
		for i = 0, 3 do
			local reg = if i >= 2 then core.thruster2 else core.thruster1
			local rot = f32(i * 90 + math.fmod(rotation, 90))
			Tmp.v1:trns(rot, f32(length * Draw.xscl))

			--second pass applies extra layer of shading
			if j == 1 then
				Tmp.v1:rotate(-90)
				Draw.alpha(f32(f32(math.fmod(rotation, 90) / 90) * alpha))
				rot -= 90
				Draw.rect(reg, x + Tmp.v1.x, y + Tmp.v1.y, rot)
			else
				Draw.alpha(alpha)
				Draw.rect(reg, x + Tmp.v1.x, y + Tmp.v1.y, rot)
			end
		end
	end
	Draw.alpha(1)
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
