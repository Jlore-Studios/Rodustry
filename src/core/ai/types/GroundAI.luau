--!strict
--!native
-- Rodustry: derived from Mindustry core/src/mindustry/ai/types/GroundAI.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: translated to Luau.

-- A ground unit: it follows the flow field to the enemy core, shoots what it meets, and asks for a way around when
-- others keep it from moving.
local AIController = require("../../entities/units/AIController")
local Mathf = require("../../arc/math/Mathf")
local Num = require("../../java/Num")
local Pathfinder = require("../Pathfinder")
local Time = require("../../arc/util/Time")
local Vars = require("../../Vars")

local Units = require("../../entities/Units")

-- Num.f32, here so that the compiler puts it in place of each call.
local function f32(x: number): number
	return vector.create(x, 0).x
end

local GroundAI = setmetatable({}, AIController)
GroundAI.__index = GroundAI

local stuckRange = Vars.tilesize * 1.5

function GroundAI.construct(self: any)
	AIController.construct(self)
	self.stuckTime = 0
	self.stuckX = -999
	self.stuckY = -999
end

function GroundAI.new(): any
	local self = setmetatable({}, GroundAI)
	GroundAI.construct(self)
	return self
end

function GroundAI.instanceOf(x: any): boolean
	return AIController.isA(x, GroundAI)
end

local function stuckThresholdOf(unit: any): number
	return Num.max(1, f32(stuckRange * 2 / unit.type.speed))
end

function GroundAI.updateMovement(self: any)
	local unit = self.unit
	local rules = Vars.state.rules

	-- if it hasn't moved the stuck range in twice the time it should have taken, it's stuck
	local stuckThreshold = stuckThresholdOf(unit)

	local core = unit:closestEnemyCore()
	local moved = false

	-- unit.within(core, dst), which is asked twice
	local far, near = math.huge, false
	if core ~= nil then
		local dx, dy = f32(core.x - unit.x), f32(core.y - unit.y)
		far = f32(f32(dx * dx) + f32(dy * dy))
		local reach = f32(f32(unit:range() / f32(1.3)) + f32(core.block.size * Vars.tilesize / 2))
		near = far < f32(reach * reach)
	end

	if near then
		self.targetField = core
		for _, mount in unit.mounts do
			if mount.weapon.controllable and mount.weapon.bullet.collidesGround then
				mount.target = core
			end
		end
	end

	local half = f32(unit.type.range * 0.5)
	if core == nil or not (far < f32(half * half)) then
		local move = true

		if rules.waves and unit.team == rules.defaultTeam then
			local spawner = self:getClosestSpawner()
			if spawner ~= nil and unit:within(spawner, f32(rules.dropZoneRadius + 120)) then
				move = false
			end
			if spawner == nil and core == nil then
				move = false
			end
		end

		-- no reason to move if there's nothing there
		if core == nil and (not rules.waves or self:getClosestSpawner() == nil) then
			move = false
		end

		moved = move

		if move then
			self:pathfind(Pathfinder.fieldCore, true, self.stuckTime >= stuckThreshold)
		end
	end

	if unit.type.canBoost and unit.elevation > f32(0.001) and not unit:onSolid() then
		unit.elevation = Mathf.approachDelta(unit.elevation, 0, unit.type.descentSpeed)
	end

	self:faceTarget()

	if moved then
		local dx, dy = f32(self.stuckX - unit.x), f32(self.stuckY - unit.y)
		-- unit.within(stuckX, stuckY, stuckRange)
		if f32(f32(dx * dx) + f32(dy * dy)) < stuckRange * stuckRange then
			self.stuckTime = f32(self.stuckTime + Time.delta)
			if f32(self.stuckTime - Time.delta) < stuckThreshold and self.stuckTime >= stuckThreshold then
				local scale = (Vars :: any).unitCollisionRadiusScale
				local radius = f32(unit.hitSize * scale) * 2
				Units.nearby(unit.team, unit.x, unit.y, radius, function(other: any)
					if other == unit then
						return
					end
					local ai = other.controller
					if
						GroundAI.instanceOf(ai)
						and other:within(unit.x, unit.y, f32(radius + f32(other.hitSize * scale)))
					then
						ai.stuckX = other.x
						ai.stuckY = other.y
						ai.stuckTime = f32(stuckThresholdOf(other) + 1)
					end
				end)
			end
		else
			self.stuckX = unit.x
			self.stuckY = unit.y
			self.stuckTime = 0
		end
	else
		self.stuckTime = 0
	end
end

return GroundAI
