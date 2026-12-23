--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/abilities/ForceFieldAbility.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: partial: all but the bars.

-- A polygonal shield around the unit that absorbs bullets and regenerates.
--
-- The translation: ForceFieldAbility(radius, regen, max, cooldown), the six-argument form and the
-- package-private ForceFieldAbility() are new(radius?, regen?, max?, cooldown?, sides?, rotation?).
-- breakSound and hitSound aren't ported (LICENSES.md): the fields stay nil, which the content check skips.
-- The private statics realRad, paramUnit, paramField and shieldConsumer are module locals; checkRadius
-- writes realRad, as upstream's does, and returns it.
--
-- A bullet's shieldDamage is the bullets lane's, and errors until it lands.
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
-- displayBars (the ui lane's Bar).
local Ability = require("./Ability")
local Color = require("../../arc/graphics/Color")
local Core = require("../../arc/Core")
local Draw = require("../../arc/graphics/g2d/Draw")
local Fill = require("../../arc/graphics/g2d/Fill")
local Fx = require("../../content/Fx")
local Groups = require("../../gen/Groups")
local Intersector = require("../../arc/math/geom/Intersector")
local Layer = require("../../graphics/Layer")
local Lines = require("../../arc/graphics/g2d/Lines")
local Mathf = require("../../arc/math/Mathf")
local Num = require("../../java/Num")
local Rules = require("../../game/Rules")
local Strings = require("../../arc/util/Strings")
local Time = require("../../arc/util/Time")
local Vars = require("../../Vars")

local f32 = Num.f32

local ForceFieldAbility = setmetatable({}, Ability)
ForceFieldAbility.__index = ForceFieldAbility

export type ForceFieldAbility = any

local realRad = 0
local paramUnit: any = nil
local paramField: any = nil

local function shieldConsumer(b: any)
	if
		b.team ~= paramUnit.team
		and b.type.absorbable
		and Intersector.isInRegularPolygon(
			paramField.sides,
			paramUnit.x,
			paramUnit.y,
			realRad,
			paramField.rotation,
			b.x,
			b.y
		)
		and paramUnit.shield > 0
	then
		b:absorb()
		Fx.absorb:at(b)
		local pitch = f32(1 + Mathf.range(f32(0.1)))
		if paramField.hitSound ~= nil then
			paramField.hitSound:at(b.x, b.y, pitch, paramField.hitSoundVolume)
		end
		paramUnit.shield = f32(paramUnit.shield - b.type:shieldDamage(b))
		paramField.alpha = 1
	end
end

local function notPorted(what: string): never
	error(`ForceFieldAbility: not yet ported ({what})`, 3)
end

function ForceFieldAbility.construct(
	self: ForceFieldAbility,
	radius: number?,
	regen: number?,
	max: number?,
	cooldown: number?,
	sides: number?,
	rotation: number?
)
	Ability.construct(self)
	-- Shield radius.
	self.radius = 60
	-- Shield regen speed in damage/tick.
	self.regen = f32(0.1)
	-- Maximum shield.
	self.max = 200
	-- Cooldown after the shield is broken, in ticks.
	self.cooldown = 300
	-- Sides of shield polygon.
	self.sides = 6
	-- Rotation of shield.
	self.rotation = 0

	self.breakSound = nil
	self.hitSound = nil
	self.hitSoundVolume = f32(0.12)

	-- State.
	self.radiusScale = 0
	self.alpha = 0
	self.wasBroken = true

	-- The constructors' bodies.
	if radius ~= nil then
		self.radius = f32(radius)
		self.regen = f32(regen :: number)
		self.max = f32(max :: number)
		self.cooldown = f32(cooldown :: number)
		if sides ~= nil then
			self.sides = sides
			self.rotation = f32(rotation :: number)
		end
	end
end

function ForceFieldAbility.new(
	radius: number?,
	regen: number?,
	max: number?,
	cooldown: number?,
	sides: number?,
	rotation: number?
): ForceFieldAbility
	local self = setmetatable({}, ForceFieldAbility)
	ForceFieldAbility.construct(self, radius, regen, max, cooldown, sides, rotation)
	return self
end

function ForceFieldAbility.addStats(self: ForceFieldAbility, t: any)
	Ability.addStats(self, t)
	t:add(Core.bundle:format("bullet.range", { Strings.autoFixed(f32(self.radius / Vars.tilesize), 2) }))
	t:row()
	t:add(self:abilityStat("shield", { Strings.autoFixed(self.max, 2) }))
	t:row()
	t:add(self:abilityStat("repairspeed", { Strings.autoFixed(f32(self.regen * 60), 2) }))
	t:row()
	t:add(self:abilityStat("cooldown", { Strings.autoFixed(f32(self.cooldown / 60), 2) }))
end

function ForceFieldAbility.scaledMax(self: ForceFieldAbility, unit: any): number
	return f32(self.max * Rules.unitHealth(Vars.state.rules, unit.team))
end

function ForceFieldAbility.update(self: ForceFieldAbility, unit: any)
	if unit.shield <= 0 and not self.wasBroken then
		unit.shield = f32(unit.shield - f32(self.cooldown * self.regen))

		Fx.shieldBreak:at(unit.x, unit.y, self.radius, unit.type:getShieldColor(unit), self)
		if self.breakSound ~= nil then
			self.breakSound:at(unit.x, unit.y)
		end
	end

	if unit.shield < self:scaledMax(unit) then
		unit.shield = f32(unit.shield + f32(Time.delta * self.regen))
	end

	self.wasBroken = unit.shield <= 0

	self.alpha = Num.max(f32(self.alpha - f32(Time.delta / 10)), 0)

	if unit.shield > 0 then
		self.radiusScale = Mathf.lerpDelta(self.radiusScale, 1, f32(0.06))
		paramUnit = unit
		paramField = self
		self:checkRadius(unit)

		Groups.bullet:intersect(
			f32(unit.x - realRad),
			f32(unit.y - realRad),
			f32(realRad * 2),
			f32(realRad * 2),
			shieldConsumer
		)
	else
		self.radiusScale = 0
	end
end

function ForceFieldAbility.death(self: ForceFieldAbility, unit: any)
	-- self-destructing units can have a shield on death
	if unit.shield > 0 and not self.wasBroken then
		Fx.shieldBreak:at(unit.x, unit.y, self.radius, unit.type:getShieldColor(unit), self.sides)
		if self.breakSound ~= nil then
			self.breakSound:at(unit.x, unit.y)
		end
	end
end

function ForceFieldAbility.draw(self: ForceFieldAbility, unit: any)
	self:checkRadius(unit)

	if unit.shield > 0 then
		Draw.color(unit.type:getShieldColor(unit), Color.white, Mathf.clamp(self.alpha))

		if Vars.renderer.animateShields then
			Draw.z(f32(Layer.shields + f32(f32(0.001) * self.alpha)))
			Fill.poly(unit.x, unit.y, self.sides, realRad, self.rotation)
		else
			Draw.z(Layer.shields)
			Lines.stroke(1.5)
			Draw.alpha(f32(0.09))
			Fill.poly(unit.x, unit.y, self.sides, self.radius, self.rotation)
			Draw.alpha(1)
			Lines.poly(unit.x, unit.y, self.sides, self.radius, self.rotation)
		end
	end
end

function ForceFieldAbility.displayBars(_self: ForceFieldAbility, _unit: any, _bars: any)
	notPorted("the UI bars")
end

function ForceFieldAbility.created(self: ForceFieldAbility, unit: any)
	unit.shield = self:scaledMax(unit)
end

function ForceFieldAbility.checkRadius(self: ForceFieldAbility, _unit: any): number
	-- timer2 is used to store radius scale as an effect
	realRad = f32(self.radiusScale * self.radius)
	return realRad
end

function ForceFieldAbility.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == ForceFieldAbility then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return ForceFieldAbility
