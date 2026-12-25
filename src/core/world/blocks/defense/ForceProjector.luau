--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/defense/ForceProjector.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: none.

-- Projects a hexagonal shield that absorbs enemy bullets and explosions until its health runs
-- out; coolant speeds its regrowth, and an item booster widens it and deepens its health.
--
-- The translation:
--   - The boolean field consumeCoolant keeps its name, which the content dump uses (CLAUDE.md
--     rule 3), so on an instance it shadows Block's consumeCoolant builder: call
--     Block.consumeCoolant(self, ...) for that. The constructor's own coolant consumer is made
--     with consume(...):boost():updateBool(false).
--   - The protected statics paramBlock, paramEntity and shieldConsumer are module fields.
local Blending = require("../../../arc/graphics/Blending")
local Bar = require("../../../ui/Bar")
local Block = require("../../Block")
local BlockFlag = require("../../meta/BlockFlag")
local BlockGroup = require("../../meta/BlockGroup")
local Building: any = require("../../../entities/Building")
local Color = require("../../../arc/graphics/Color")
local ConsumeCoolant = require("../../consumers/ConsumeCoolant")
local ConsumeItems = require("../../consumers/ConsumeItems")
local Core: any = require("../../../arc/Core")
local Draw = require("../../../arc/graphics/g2d/Draw")
local EnumSet = require("../../../arc/struct/EnumSet")
local Env = require("../../meta/Env")
local Events = require("../../../arc/Events")
local EventType = require("../../../game/EventType")
local ExplosionShield = require("../ExplosionShield")
local Fill = require("../../../arc/graphics/g2d/Fill")
local Fx = require("../../../content/Fx")
local Idle = require("../../../entities/Idle")
local Intersector = require("../../../arc/math/geom/Intersector")
local LAccess = require("../../../logic/LAccess")
local Layer = require("../../../graphics/Layer")
local Lines = require("../../../arc/graphics/g2d/Lines")
local Mathf = require("../../../arc/math/Mathf")
local Num = require("../../../java/Num")
local Pal = require("../../../graphics/Pal")
local Scaling = require("../../../arc/util/Scaling")
local Sounds = require("../../../gen/Sounds")
local Stat = require("../../meta/Stat")
local StatUnit = require("../../meta/StatUnit")
local StatValues = require("../../meta/StatValues")
local Strings = require("../../../arc/util/Strings")
local Styles: any = require("../../../ui/Styles")
local Time = require("../../../arc/util/Time")
local Vars = require("../../../Vars")
local Zones = require("../../../entities/Zones")

-- Num.f32, here so that the compiler puts it in place of each call.
local function f32(x: number): number
	return vector.create(x, 0).x
end

-- A shield this close to what it grows or shrinks to may be drawn as if it was that.
local NEAR = 0.001

local ForceProjector = setmetatable({}, Block)
ForceProjector.__index = ForceProjector

export type ForceProjector = any

-- The entity groups, required on first use.
local function groups(): any
	return (require :: any)("../../../gen/Groups")
end

--lambdas need to be static to prevent GC
-- The building whose deflectBullets runs the consumer, and its block.
ForceProjector.paramBlock = nil :: any
ForceProjector.paramEntity = nil :: any
ForceProjector.shieldConsumer = function(bullet: any)
	local paramBlock, paramEntity = ForceProjector.paramBlock, ForceProjector.paramEntity
	if
		bullet.team ~= paramEntity.team
		and bullet.type.absorbable
		and not bullet.absorbed
		and Intersector.isInRegularPolygon(
			paramBlock.sides,
			paramEntity.x,
			paramEntity.y,
			paramEntity:realRadius(),
			paramBlock.shieldRotation,
			bullet.x,
			bullet.y
		)
	then
		bullet:absorb()
		paramBlock.hitSound:at(bullet.x, bullet.y, f32(1 + Mathf.range(f32(0.1))), paramBlock.hitSoundVolume)
		paramBlock.absorbEffect:at(bullet)
		paramEntity.hit = 1
		paramEntity.buildup = f32(paramEntity.buildup + bullet.type:shieldDamage(bullet))
	end
end

function ForceProjector.construct(self: ForceProjector, name: string)
	Block.construct(self, name)
	self.timerUse = self.timers
	self.timers += 1
	self.phaseUseTime = 350

	self.phaseRadiusBoost = 80
	self.phaseShieldBoost = 400
	self.radius = f32(101.7)
	self.sides = 6
	self.shieldRotation = 0
	self.shieldHealth = 700
	self.cooldownNormal = f32(1.75)
	self.cooldownLiquid = f32(1.5)
	self.cooldownBrokenBase = f32(0.35)
	self.coolantConsumption = f32(0.1)
	self.consumeCoolant = true
	self.crashDamageMultiplier = 2
	self[Block.BREAK_SOUND] = self.breakSound -- Block's, which this class's own hides
	self.breakSound = Sounds.shieldBreak
	self.hitSound = Sounds.shieldHit
	self.hitSoundVolume = f32(0.12)
	self.absorbEffect = Fx.absorb
	self.shieldBreakEffect = Fx.shieldBreak
	self.forceShrinkEffect = Fx.forceShrink
	self.topRegion = nil

	--TODO json support
	self.itemConsumer = nil
	self.coolantConsumer = nil

	self.update = true
	self.solid = true
	self.group = BlockGroup.projectors
	self.hasPower = true
	self.hasLiquids = true
	self.hasItems = true
	self.envEnabled = Num.int32(bit32.bor(self.envEnabled, Env.space))
	self.ambientSound = Sounds.loopShield
	self.ambientSoundVolume = f32(0.1)
	self.flags = EnumSet.of(BlockFlag.shield)

	if self.consumeCoolant then
		local coolant = ConsumeCoolant.new(self.coolantConsumption)
		self.coolantConsumer = coolant
		self:consume(coolant):boost():updateBool(false)
	end
end

function ForceProjector.new(name: string): ForceProjector
	local self = setmetatable({}, ForceProjector)
	ForceProjector.construct(self, name)
	return self
end

function ForceProjector.init(self: ForceProjector)
	self:updateClipRadius(f32(f32(self.radius + self.phaseRadiusBoost) + 3))
	Block.init(self)
end

function ForceProjector.setBars(self: ForceProjector)
	Block.setBars(self)
	self:addBar("shield", function(entity: any): any
		return Bar.new("stat.shieldhealth", Pal.accent, function(): number
			local health = f32(self.shieldHealth + f32(self.phaseShieldBoost * entity.phaseHeat))
			return if entity.broken then 0 else f32(1 - f32(entity.buildup / health))
		end):blink(Color.white)
	end)
end

function ForceProjector.outputsItems(_self: ForceProjector): boolean
	return false
end

function ForceProjector.setStats(self: ForceProjector)
	local consItems = self.itemConsumer ~= nil

	if consItems then
		self.stats.timePeriod = self.phaseUseTime
	end
	Block.setStats(self)
	self.stats:add(Stat.shieldHealth, self.shieldHealth, StatUnit.none)
	self.stats:add(Stat.range, f32(self.radius / Vars.tilesize), StatUnit.blocks)
	self.stats:add(Stat.regenerationRate, f32(self.cooldownNormal * 60), StatUnit.perSecond)
	self.stats:add(
		Stat.cooldownTime,
		Num.toInt(f32(f32(self.shieldHealth / self.cooldownBrokenBase) / 60)),
		StatUnit.seconds
	)

	if consItems and ConsumeItems.instanceOf(self.itemConsumer) then
		local coni = self.itemConsumer
		self.stats:remove(Stat.booster)
		self.stats:add(
			Stat.booster,
			StatValues.itemBoosters(
				"+{0} " .. StatUnit.shieldHealth:localized(),
				self.stats.timePeriod,
				self.phaseShieldBoost,
				self.phaseRadiusBoost,
				coni.items
			)
		)

		self.stats:add(Stat.booster, function(root: any)
			root:row()
			root
				:tableCons(function(c)
					for _, liquid in Vars.content:liquids() do
						if not self:consumesLiquid(liquid) then
							continue
						end

						c
							:table(Styles.grayPanel, function(b)
								b:image(liquid.uiIcon):size(40):pad(10):left():scaling(Scaling.fit):with(function(i)
									StatValues.withTooltip(i, liquid, false)
								end)
								b:tableCons(function(info)
									info:add(liquid.localizedName):left():row()
									info:add(
										Strings.autoFixed(f32(self.coolantConsumption * 60), 2)
											.. StatUnit.perSecond:localized()
									)
										:left()
										:color(Color.lightGray)
								end)

								local heat = f32(1 + f32(f32(liquid.heatCapacity - f32(0.4)) * f32(0.9)))
								local cooling = f32(self.cooldownLiquid * heat)
								local regenBoost =
									f32(f32(f32(self.cooldownNormal * cooling) - self.cooldownNormal) * 60)
								local broken = self.cooldownBrokenBase
								local cooldownBoost = f32(
									f32(
										f32(self.shieldHealth / f32(broken * cooling)) - f32(self.shieldHealth / broken)
									) / 60
								)

								b:tableCons(function(bt)
									bt:right():defaults():padRight(3):left()
									bt:add(
										"[lightgray]+"
											.. Core.bundle:format(
												"bar.regenerationrate",
												{ Strings.autoFixed(regenBoost, 2) }
											)
									)
										:pad(5)
										:row()
									bt:add(
										Core.bundle:format(
											"ability.stat.cooldown",
											{ Strings.autoFixed(cooldownBoost, 2) }
										)
									):pad(5)
								end)
									:right()
									:grow()
									:pad(10)
									:padRight(15)
							end)
							:growX()
							:pad(5)
							:row()
					end
				end)
				:growX()
				:colspan(root:getColumns())
			root:row()
		end)
	end
end

function ForceProjector.drawPlace(self: ForceProjector, x: number, y: number, rotation: number, valid: boolean)
	Block.drawPlace(self, x, y, rotation, valid)

	local cx, cy = x * Vars.tilesize + self.offset, y * Vars.tilesize + self.offset
	Draw.color(Pal.gray)
	Lines.stroke(3)
	Lines.poly(cx, cy, self.sides, self.radius, self.shieldRotation)
	Draw.color(Vars.player.team.color)
	Lines.stroke(1)
	Lines.poly(cx, cy, self.sides, self.radius, self.shieldRotation)
	Draw.color()
end

-- Upstream's inner class ForceBuild (Ranged, ExplosionShield). Its field warmup is warmupField, as every building's is:
-- warmup() is a method of Building.
local ForceBuild: any = setmetatable({}, Building)
ForceBuild.__index = ForceBuild
ForceProjector.ForceBuild = ForceBuild
ForceProjector.buildClass = ForceBuild
ForceBuild[ExplosionShield :: any] = true

function ForceBuild.construct(self: any, block: any)
	Building.construct(self, block)
	self.broken = true
	self.buildup = 0
	self.radscl = 0
	self.hit = 0
	self.warmupField = 0
	self.phaseHeat = 0
end

-- The health of the shield as it is boosted now.
local function maxShield(self: any): number
	local block = self.block
	return f32(block.shieldHealth + f32(block.phaseShieldBoost * self.phaseHeat))
end

function ForceBuild.setProp(self: any, prop: any, value: number)
	Idle.wake(self)
	if prop == LAccess.shield then
		self.buildup = Num.max(f32(maxShield(self) - f32(value)), 0)
	else
		Building.setProp(self, prop, value)
	end
end

function ForceBuild.range(self: any): number
	return self:realRadius()
end

function ForceBuild.shouldAmbientSound(self: any): boolean
	return not self.broken and self:realRadius() > 1
end

function ForceBuild.onRemoved(self: any)
	local radius = self:realRadius()
	if not self.broken and radius > 1 then
		self.block.forceShrinkEffect:at(self.x, self.y, radius, self.team.color)
	end
	Building.onRemoved(self)
end

function ForceBuild.pickedUp(self: any)
	Building.pickedUp(self)
	self.warmupField = 0
	self.radscl = 0
end

function ForceBuild.inFogTo(_self: any, _viewer: any): boolean
	return false
end

function ForceBuild.updateTile(self: any)
	local block = self.block
	local phaseValid = block.itemConsumer ~= nil and block.itemConsumer:efficiency(self) > 0

	self.phaseHeat = Mathf.lerpDelta(self.phaseHeat, Mathf.num(phaseValid), f32(0.1))

	if
		phaseValid
		and not self.broken
		and self:timer(block.timerUse, f32(block.phaseUseTime / self.timeScale))
		and self.efficiency > 0
	then
		self:consume()
	end

	self.radscl = Mathf.lerpDelta(self.radscl, if self.broken then 0 else self.warmupField, f32(0.05))

	if Mathf.chanceDelta(f32(f32(self.buildup / block.shieldHealth) * f32(0.1))) then
		local ex = f32(self.x + Mathf.range(Vars.tilesize / 2));
		(Fx :: any).reactorsmoke:at(ex, f32(self.y + Mathf.range(Vars.tilesize / 2)))
	end

	self.warmupField = Mathf.lerpDelta(self.warmupField, self.efficiency, f32(0.1))

	if self.buildup > 0 then
		local scale = if not self.broken then block.cooldownNormal else block.cooldownBrokenBase

		--TODO I hate this system
		if block.coolantConsumer ~= nil then
			if block.coolantConsumer:efficiency(self) > 0 then
				block.coolantConsumer:updateBuilding(self)
				local heat = f32(self.liquids:current().heatCapacity - f32(0.4))
				scale = f32(scale * f32(block.cooldownLiquid * f32(1 + f32(heat * f32(0.9)))))
			end
		end

		self.buildup = f32(self.buildup - f32(self:delta() * scale))
	end

	if self.broken and self.buildup <= 0 then
		self.broken = false
	end

	if self.buildup >= maxShield(self) and not self.broken then
		self.broken = true
		self.buildup = block.shieldHealth
		block.shieldBreakEffect:at(self.x, self.y, self:realRadius(), self.team.color, block)
		block.breakSound:at(self.x, self.y)
		if self.team ~= Vars.state.rules.defaultTeam then
			Events.fire(EventType.Trigger.forceProjectorBreak)
		end
	end

	if self.hit > 0 then
		self.hit = f32(self.hit - f32(f32(1 / 5) * Time.delta))
	end

	self:deflectBullets()
end

-- Whole, and with no bullet near. Each update still asks whether it smokes.
function ForceBuild.idleFor(self: any): (number, number?)
	local block, efficiency = self.block, self.efficiency
	local boosted = block.itemConsumer ~= nil and block.itemConsumer:efficiency(self) > 0
	if
		not self.enabled
		or self.broken
		or self.buildup > 0
		or self.hit > 0
		or math.abs(self.phaseHeat - (if boosted then 1 else 0)) > NEAR
		or math.abs(self.warmupField - efficiency) > NEAR
		or math.abs(self.radscl - efficiency) > NEAR
		or not Zones.quiet(self, Zones.BULLET, block.radius + block.phaseRadiusBoost * (if boosted then 1 else NEAR))
	then
		return 0
	end
	local most = Idle.steady(self, false, true)
	if boosted then
		-- until it takes the next item
		most = math.min(most, Idle.left(self, block.timerUse, block.phaseUseTime / self.timeScale) - 0.5)
	end
	return most, 0
end

function ForceBuild.catchUp(self: any, idle: any, from: number, to: number)
	local boost = self.block.itemConsumer
	local heat = if boost ~= nil and boost:efficiency(self) > 0 then 1 else 0
	self.phaseHeat = Idle.lerps(idle, self.phaseHeat, heat, f32(0.1), from, to)
	local radscl, warmup, efficiency = self.radscl, self.warmupField, self.efficiency
	local deltas, kept = idle.deltas, Idle.KEPT
	-- the longest delta that moved neither any more
	local still = 0
	for pass = from + 1, to do
		local delta = deltas[pass % kept + 1]
		if delta > still then
			local radius, warm = radscl, warmup
			radscl = Idle.lerps(idle, radscl, warmup, f32(0.05), pass - 1, pass)
			warmup = Idle.lerps(idle, warmup, efficiency, f32(0.1), pass - 1, pass)
			if radius == radscl and warm == warmup then
				if pass >= idle.turned then
					-- those that are left are as long
					break
				end
				still = delta
			end
		end
	end
	self.radscl, self.warmupField = radscl, warmup
end

function ForceBuild.deflectBullets(self: any)
	local realRadius = self:realRadius()

	if realRadius > 0 and not self.broken then
		ForceProjector.paramBlock = self.block
		ForceProjector.paramEntity = self
		groups().bullet:intersect(
			f32(self.x - realRadius),
			f32(self.y - realRadius),
			f32(realRadius * 2),
			f32(realRadius * 2),
			ForceProjector.shieldConsumer
		)
	end
end

function ForceBuild.absorbExplosion(self: any, ex: number, ey: number, damage: number): boolean
	Idle.wake(self)
	local block = self.block
	local absorb = not self.broken
		and Intersector.isInRegularPolygon(block.sides, self.x, self.y, self:realRadius(), block.shieldRotation, ex, ey)
	if absorb then
		block.absorbEffect:at(ex, ey)
		self.hit = 1
		self.buildup = f32(self.buildup + f32(damage * block.crashDamageMultiplier))
	end
	return absorb
end

function ForceBuild.realRadius(self: any): number
	local block = self.block
	return f32(f32(block.radius + f32(self.phaseHeat * block.phaseRadiusBoost)) * self.radscl)
end

function ForceBuild.sense(self: any, sensor: any): any
	if sensor == LAccess.heat then
		return self.buildup
	end
	if sensor == LAccess.shield then
		return if self.broken then 0 else Num.max(f32(maxShield(self) - self.buildup), 0)
	end
	return Building.sense(self, sensor)
end

function ForceBuild.draw(self: any)
	Building.draw(self)

	if self.buildup > 0 then
		Draw.alpha(f32(f32(self.buildup / self.block.shieldHealth) * 0.75))
		Draw.z(Layer.blockAdditive)
		Draw.blend(Blending.additive)
		Draw.rect(self.block.topRegion, self.x, self.y)
		Draw.blend()
		Draw.z(Layer.block)
		Draw.reset()
	end

	self:drawShield()
end

function ForceBuild.drawShield(self: any)
	if not self.broken then
		local block = self.block
		local radius = self:realRadius()

		if radius > f32(0.001) then
			Draw.color(self.team.color, Color.white, Mathf.clamp(self.hit))

			if Vars.renderer.animateShields then
				Draw.z(f32(Layer.shields + f32(f32(0.001) * self.hit)))
				Fill.poly(self.x, self.y, block.sides, radius, block.shieldRotation)
			else
				Draw.z(Layer.shields)
				Lines.stroke(1.5)
				Draw.alpha(f32(f32(0.09) + Mathf.clamp(f32(f32(0.08) * self.hit))))
				Fill.poly(self.x, self.y, block.sides, radius, block.shieldRotation)
				Draw.alpha(1)
				Lines.poly(self.x, self.y, block.sides, radius, block.shieldRotation)
				Draw.reset()
			end
		end
	end

	Draw.reset()
end

function ForceBuild.overwrote(self: any, previous: any)
	if previous.size > 0 and previous:first().block == self.block then
		local b = previous:first()
		if Building.instanceOf(b, ForceBuild) then
			self.broken = b.broken
			self.buildup = b.buildup
		end
	end
end

function ForceBuild.write(self: any, write: any)
	Building.write(self, write)
	write:bool(self.broken)
	write:f(self.buildup)
	write:f(self.radscl)
	write:f(self.warmupField)
	write:f(self.phaseHeat)
end

function ForceBuild.read(self: any, read: any, revision: number)
	Building.read(self, read, revision)
	self.broken = read:bool()
	self.buildup = read:f()
	self.radscl = read:f()
	self.warmupField = read:f()
	self.phaseHeat = read:f()
end

-- Whether x is a ForceProjector: its class, or a superclass of its class, is ForceProjector.
function ForceProjector.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == ForceProjector then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return ForceProjector
