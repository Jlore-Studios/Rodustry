--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/abilities/ShieldArcAbility.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: partial: the data, scaledMax and created; no units, drawing, sounds or stats.

-- An arc shield in front of the unit that absorbs or deflects bullets and pushes enemy units out. The
-- shield's remaining health is the synced data float.
--
-- The translation: deflectSound, breakSound and hitSound aren't ported (LICENSES.md): the fields stay nil,
-- which the content check skips. The private statics paramUnit, paramField, paramPos, shieldConsumer and
-- unitConsumer wait for update (M9).
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - Units (M9): update (the bullet group, Units) and displayBars (the UI bars).
--   - Rendering: draw.
--   - Stats: addStats (Ability's, which errors the same way).
local Ability = require("./Ability")
local Fx = require("../../content/Fx")
local Num = require("../../java/Num")
local Rules = require("../../game/Rules")
local Vars = require("../../Vars")

local f32 = Num.f32

local ShieldArcAbility = setmetatable({}, Ability)
ShieldArcAbility.__index = ShieldArcAbility

export type ShieldArcAbility = any

local function notPorted(what: string): never
	error(`ShieldArcAbility: not yet ported ({what})`, 3)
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

function ShieldArcAbility.scaledMax(self: ShieldArcAbility, unit: any): number
	return f32(self.max * Rules.unitHealth(Vars.state.rules, unit.team))
end

function ShieldArcAbility.update(_self: ShieldArcAbility, _unit: any)
	notPorted("units (M9)")
end

function ShieldArcAbility.created(self: ShieldArcAbility, unit: any)
	self.data = self:scaledMax(unit)
end

function ShieldArcAbility.draw(_self: ShieldArcAbility, _unit: any)
	notPorted("rendering")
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
