--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/ai/types/HugAI.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: translated to Luau.

-- A unit that fights by touch: it follows the flow field until it can go straight at its target, then circles it.
local AIController = require("../../entities/units/AIController")
local Geometry = require("../../arc/math/geom/Geometry")
local Mathf = require("../../arc/math/Mathf")
local Num = require("../../java/Num")
local Vars = require("../../Vars")
local World = require("../../core/World")

local f32 = Num.f32
local vec = AIController.vec

-- Pathfinder.fieldCore, a constant.
local fieldCore = 0

local HugAI = setmetatable({}, AIController)
HugAI.__index = HugAI

function HugAI.new(): any
	local self = setmetatable({}, HugAI)
	AIController.construct(self)
	return self
end

function HugAI.instanceOf(x: any): boolean
	return AIController.isA(x, HugAI)
end

function HugAI.updateMovement(self: any)
	local unit = self.unit
	local rules = Vars.state.rules
	local core = unit:closestEnemyCore()

	if
		core ~= nil and unit:within(core, f32(f32(unit:range() / f32(1.1)) + f32(core.block.size * Vars.tilesize / 2)))
	then
		self.targetField = core
		for _, mount in unit.mounts do
			if mount.weapon.controllable and mount.weapon.bullet.collidesGround then
				mount.target = core
			end
		end
	end

	local move = true

	if rules.waves and unit.team == rules.defaultTeam then
		local spawner = self:getClosestSpawner()
		if spawner ~= nil and unit:within(spawner, f32(rules.dropZoneRadius + 120)) then
			move = false
		end
	end

	-- raycast for target
	local target = self.targetField
	if
		target ~= nil
		and unit:within(target, unit.type.range)
		and not World.raycast(
			unit:tileX(),
			unit:tileY(),
			target:tileX(),
			target:tileY(),
			function(x: number, y: number): boolean
				for _, p in Geometry.d4c do
					if not unit:canPass(x + p.x, y + p.y) then
						return true
					end
				end
				return false
			end
		)
	then
		local size = if target.hitSize ~= nil then AIController.sizeOf(target) else 1
		if unit:within(target, f32(f32(unit.hitSize + size) * 0.5)) then
			-- circle target
			unit:movePref(vec:set(target):sub(unit):rotate(90):setLength(unit:speed()))
		else
			-- move toward target in a straight line
			unit:movePref(vec:set(target):sub(unit):limit(unit:speed()))
		end
	elseif move then
		self:pathfind(fieldCore)
	end

	if unit.type.canBoost and unit.elevation > f32(0.001) and not unit:onSolid() then
		unit.elevation = Mathf.approachDelta(unit.elevation, 0, unit.type.descentSpeed)
	end

	self:faceTarget()
end

return HugAI
