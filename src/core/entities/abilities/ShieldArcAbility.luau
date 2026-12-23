--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/abilities/ShieldArcAbility.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: partial: all but the bars.

-- An arc shield in front of the unit that absorbs or deflects bullets and pushes enemy units out. The
-- shield's remaining health is the synced data float.
--
-- The translation: deflectSound, breakSound and hitSound aren't ported (LICENSES.md): the fields stay nil,
-- which the content check skips, and play nothing. The random pitch Java draws for each is
-- drawn all the same, so Mathf.rand stays in step.
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
-- displayBars (the ui lane's Bar).
local Ability = require("./Ability")
local Angles = require("../../arc/math/Angles")
local Color = require("../../arc/graphics/Color")
local Draw = require("../../arc/graphics/g2d/Draw")
local Fx = require("../../content/Fx")
local Groups = require("../../gen/Groups")
local Layer = require("../../graphics/Layer")
local Lines = require("../../arc/graphics/g2d/Lines")
local Mathf = require("../../arc/math/Mathf")
local Needs = require("../units/Needs")
local Num = require("../../java/Num")
local Rules = require("../../game/Rules")
local Strings = require("../../arc/util/Strings")
local Time = require("../../arc/util/Time")
local Tmp = require("../../arc/util/Tmp")
local Vars = require("../../Vars")
local Vec2 = require("../../arc/math/geom/Vec2")

local f32 = Num.f32

local ShieldArcAbility = setmetatable({}, Ability)
ShieldArcAbility.__index = ShieldArcAbility

export type ShieldArcAbility = any

local function notPorted(what: string): never
	error(`ShieldArcAbility: not yet ported ({what})`, 3)
end

local paramUnit: any = nil
local paramField: any = nil
local paramPos = Vec2.new()

-- Whether something at a position, that moved by delta in the last frame, is in the arc's band or crossed it: the test
-- shieldConsumer and unitConsumer share.
local function touches(e: any): boolean
	local field = paramField
	local inner, outer = f32(field.radius - field.width), f32(field.radius + field.width)
	if e:within(paramPos, inner) and paramPos:within(f32(e.x - e.deltaX), f32(e.y - e.deltaY), inner) then
		return false
	end
	if not (Tmp.v1:set(e):add(e.deltaX, e.deltaY):within(paramPos, outer) or e:within(paramPos, outer)) then
		return false
	end
	local facing, half = f32(paramUnit.rotation + field.angleOffset), f32(field.angle / 2)
	return Angles.within(paramPos:angleTo(e), facing, half)
		or Angles.within(paramPos:angleTo(f32(e.x + e.deltaX), f32(e.y + e.deltaY)), facing, half)
end

local function shieldConsumer(b: any)
	if b.team ~= paramUnit.team and b.type.absorbable and paramField.data > 0 and touches(b) then
		if
			paramField.chanceDeflect > 0
			and b.vel:len() >= f32(0.1)
			and b.type.reflectable
			and Mathf.chance(paramField.chanceDeflect)
		then
			-- make sound
			local pitch = Mathf.random(f32(0.9), f32(1.1))
			if paramField.deflectSound ~= nil then
				paramField.deflectSound:at(paramPos, pitch)
			end

			-- translate bullet back to where it was upon collision
			b:trns(-b.vel.x, -b.vel.y)

			local nx, ny = f32(b.x - paramPos.x), f32(b.y - paramPos.y)
			local nlen = Mathf.len(nx, ny)
			if nlen > f32(0.0001) then
				nx = f32(nx / nlen)
				ny = f32(ny / nlen)
			end

			local dot = f32(f32(b.vel.x * nx) + f32(b.vel.y * ny))
			local rx = f32(b.vel.x - f32(f32(2 * dot) * nx))
			local ry = f32(b.vel.y - f32(f32(2 * dot) * ny))
			local outDot = f32(f32(rx * nx) + f32(ry * ny))
			local normalX, normalY = f32(outDot * nx), f32(outDot * ny)
			local tangX, tangY = f32(rx - normalX), f32(ry - normalY)

			b.vel:set(
				f32(normalX + f32(tangX * paramField.reflectVel)),
				f32(normalY + f32(tangY * paramField.reflectVel))
			)

			b.owner = paramUnit
			b.team = paramUnit.team
			b.time = f32(b.lifetime * paramField.reflectTime)
			if paramField.reflectBuildingDamage > 0 then
				b.buildingDamageMultiplier = paramField.reflectBuildingDamage
			end
		else
			b:absorb()
			Fx.absorb:at(b)

			local pitch = f32(1 + Mathf.range(f32(0.1)))
			if paramField.hitSound ~= nil then
				paramField.hitSound:at(b.x, b.y, pitch, paramField.hitSoundVolume)
			end
		end

		-- break shield
		if paramField.data <= b.damage then
			paramField.data = f32(paramField.data - f32(paramField.cooldown * paramField.regen))

			local color = if paramField.color == nil then paramUnit.type:getShieldColor(paramUnit) else paramField.color
			Fx.arcShieldBreak:at(paramPos.x, paramPos.y, 0, color, paramUnit)

			if paramField.breakSound ~= nil then
				paramField.breakSound:at(paramPos.x, paramPos.y)
			end
		end

		-- shieldDamage for consistency
		paramField.data = f32(paramField.data - b.type:shieldDamage(b))
		paramField.alpha = 1
	end
end

local function unitConsumer(unit: any)
	-- ignore core units
	if paramField.data > 0 and unit:targetable(paramUnit.team) and touches(unit) then
		if unit:isMissile() and paramField.missileUnitMultiplier >= 0 then
			Needs.Call.unitSafeDeath(unit)
			Fx.absorb:at(unit)
			paramField.pushEffect:at(unit.x, unit.y, paramUnit.team.color)

			-- consider missile hp and gamerule to damage the shield
			paramField.data = f32(
				paramField.data
					- f32(
						f32(unit.health * paramField.missileUnitMultiplier)
							* Rules.unitDamage(Vars.state.rules, unit.team)
					)
			)
			paramField.alpha = 1
		elseif paramField.pushUnits and (paramField.pushDiffLayer or paramUnit:isFlying() == unit:isFlying()) then
			local reach = f32(paramField.radius + paramField.width)
			local overlapDst = f32(reach - unit:dst(paramPos))

			if overlapDst > 0 then
				-- only nullify velocity if it's heading towards the shield
				if Angles.angleDist(unit:angleTo(paramPos), unit.vel:angle()) < 90 then
					unit.vel:setZero()
				end
				-- get out
				unit:move(Tmp.v1:set(unit):sub(paramPos):setLength(f32(overlapDst + f32(0.01))))

				if Mathf.chanceDelta(f32(f32(0.3) * Time.delta)) then
					paramField.pushEffect:at(unit.x, unit.y, paramUnit.team.color)
				end
			end
		end
	end
end

function ShieldArcAbility.construct(self: ShieldArcAbility)
	Ability.construct(self)
	-- Shield radius.
	self.radius = 60
	-- Shield regen speed in damage/tick.
	self.regen = f32(0.1)
	-- Maximum shield.
	self.max = 200
	-- Cooldown after the shield is broken, in ticks.
	self.cooldown = 300
	-- Angle of shield arc.
	self.angle = 80
	-- Offset parameters for shield.
	self.angleOffset = 0
	self.x = 0
	self.y = 0
	-- If true, only activates when shooting.
	self.whenShooting = true
	-- Width of shield line.
	self.width = 6
	-- Bullet deflection chance. -1 to disable
	self.chanceDeflect = -1
	-- Multiplier for reflected bullet building damage. -1 to disable
	self.reflectBuildingDamage = 1
	-- Velocity multiplier for reflected bullets on the opposite axis. Negative values = concave, positive values = convex
	self.reflectVel = 1
	-- Time multiplier for reflected bullets.
	self.reflectTime = f32(0.5)
	-- Deflection sound.
	self.deflectSound = nil
	self.breakSound = nil
	self.hitSound = nil
	self.hitSoundVolume = f32(0.12)
	-- Multiplier for shield damage taken from missile units.
	self.missileUnitMultiplier = 2

	-- Whether to draw the arc line.
	self.drawArc = true
	-- If not nil, will be drawn on top.
	self.region = nil
	-- Color override of the shield. Uses unit shield colour by default.
	self.color = nil
	-- If true, sprite position will be influenced by x/y.
	self.offsetRegion = false
	-- If true, enemy units are pushed out.
	self.pushUnits = true
	-- If pushUnits is true, allow ground units to push air or air units to push ground
	self.pushDiffLayer = true
	self.pushEffect = Fx.circleColorSpark

	-- State.
	self.widthScale = 0
	self.alpha = 0
end

function ShieldArcAbility.new(): ShieldArcAbility
	local self = setmetatable({}, ShieldArcAbility)
	ShieldArcAbility.construct(self)
	return self
end

function ShieldArcAbility.addStats(self: ShieldArcAbility, t: any)
	Ability.addStats(self, t)
	t:add(self:abilityStat("shield", { Strings.autoFixed(self.max, 2) }))
	t:row()
	t:add(self:abilityStat("repairspeed", { Strings.autoFixed(f32(self.regen * 60), 2) }))
	t:row()
	t:add(self:abilityStat("cooldown", { Strings.autoFixed(f32(self.cooldown / 60), 2) }))
	if self.chanceDeflect > 0 then
		t:row()
		t:add(self:abilityStat("deflectchance", { Strings.autoFixed(f32(self.chanceDeflect * 100), 2) }))
	end
end

function ShieldArcAbility.scaledMax(self: ShieldArcAbility, unit: any): number
	return f32(self.max * Rules.unitHealth(Vars.state.rules, unit.team))
end

function ShieldArcAbility.update(self: ShieldArcAbility, unit: any)
	if self.data < self:scaledMax(unit) then
		self.data = f32(self.data + f32(Time.delta * self.regen))
	end

	local active = self.data > 0 and (unit.isShooting or not self.whenShooting)
	self.alpha = Num.max(f32(self.alpha - f32(Time.delta / 10)), 0)

	if active then
		self.widthScale = Mathf.lerpDelta(self.widthScale, 1, f32(0.06))
		paramUnit = unit
		paramField = self
		paramPos:set(self.x, self.y):rotate(f32(unit.rotation - 90)):add(unit)

		local reach = f32(self.radius + self.width)
		local x, y, size = f32(paramPos.x - reach), f32(paramPos.y - reach), f32(reach * 2)
		Groups.bullet:intersect(x, y, size, size, shieldConsumer)
		Needs.Units.nearbyEnemies(paramUnit.team, x, y, size, size, unitConsumer)
	else
		self.widthScale = Mathf.lerpDelta(self.widthScale, 0, f32(0.11))
	end
end

function ShieldArcAbility.created(self: ShieldArcAbility, unit: any)
	self.data = self:scaledMax(unit)
end

function ShieldArcAbility.draw(self: ShieldArcAbility, unit: any)
	if self.widthScale > f32(0.001) then
		Draw.z(Layer.shields)

		Draw.color(
			if self.color == nil then unit.type:getShieldColor(unit) else self.color,
			Color.white,
			Mathf.clamp(self.alpha)
		)
		local pos = paramPos:set(self.x, self.y):rotate(f32(unit.rotation - 90)):add(unit)

		if not Vars.renderer.animateShields then
			Draw.alpha(f32(0.4))
		end

		if self.region ~= nil then
			local rp = if self.offsetRegion then pos else Tmp.v1:set(unit)
			Draw.yscl = self.widthScale
			Draw.rect(self.region, rp.x, rp.y, f32(unit.rotation - 90))
			Draw.yscl = 1
		end

		if self.drawArc then
			Lines.stroke(f32(self.width * self.widthScale))
			Lines.arc(
				pos.x,
				pos.y,
				self.radius,
				f32(self.angle / 360),
				f32(f32(unit.rotation + self.angleOffset) - f32(self.angle / 2))
			)
		end
		Draw.reset()
	end
end

function ShieldArcAbility.displayBars(_self: ShieldArcAbility, _unit: any, _bars: any)
	notPorted("the UI bars")
end

function ShieldArcAbility.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == ShieldArcAbility then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return ShieldArcAbility
