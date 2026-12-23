--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/ai/types/SuicideAI.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: partial: whole, but for calls to Units, not yet ported.

-- A unit that blows itself up on what it reaches: it runs straight at its target, and shoots any block in its way.
local AIController = require("../../entities/units/AIController")
local BlockGroup = require("../../world/meta/BlockGroup")
local Building = require("../../entities/Building")
local Conduit = require("../../world/blocks/liquid/Conduit")
local Conveyor = require("../../world/blocks/distribution/Conveyor")
local CoreBlock = require("../../world/blocks/storage/CoreBlock")
local Geometry = require("../../arc/math/geom/Geometry")
local GroundAI = require("./GroundAI")
local Num = require("../../java/Num")
local Pending = require("../Pending")
local Vars = require("../../Vars")
local World = require("../../core/World")

local Units = Pending.module("Units")

local f32 = Num.f32
local isA = AIController.isA
local vec = AIController.vec

-- Pathfinder.fieldCore, a constant.
local fieldCore = 0

-- Float.MAX_VALUE
local FLOAT_MAX = 3.4028234663852886e38

local SuicideAI = setmetatable({}, GroundAI)
SuicideAI.__index = SuicideAI

function SuicideAI.new(): any
	local self = setmetatable({}, SuicideAI)
	GroundAI.construct(self)
	return self
end

function SuicideAI.instanceOf(x: any): boolean
	return isA(x, SuicideAI)
end

function SuicideAI.updateUnit(self: any)
	local unit = self.unit
	if Units.invalidateTarget(self.targetField, unit.team, unit.x, unit.y, FLOAT_MAX) then
		self.targetField = nil
	end

	if self:retarget() then
		self.targetField = self:target(unit.x, unit.y, unit:range(), unit.type.targetAir, unit.type.targetGround)
	end

	local core = unit:closestEnemyCore()

	local rotate, shoot, moveToTarget = false, false, false

	if self.targetField == nil then
		self.targetField = core
	end
	local target = self.targetField

	if not Units.invalidateTarget(target, unit, unit:range()) and unit:hasWeapons() then
		local isBuilding = Building.instanceOf(target)
		rotate = true
		shoot = unit:within(
			target,
			f32(
				unit.type.weapons:first().bullet.range
					+ (if isBuilding then target.block.size * Vars.tilesize / 2 else AIController.sizeOf(target) / 2)
			)
		)

		-- do not move toward walls or transport blocks
		local block = if isBuilding then target.block else nil
		if
			not (
				isBuilding
				and not isA(block, CoreBlock)
				and (
					block.group == BlockGroup.walls
					or block.group == BlockGroup.liquids
					or block.group == BlockGroup.transportation
				)
			)
		then
			local blockedByBlock = false

			-- raycast for target
			local blocked = World.raycast(
				unit:tileX(),
				unit:tileY(),
				target:tileX(),
				target:tileY(),
				function(x: number, y: number): boolean
					for _, p in Geometry.d4c do
						local tile = Vars.world:tile(x + p.x, y + p.y)
						if tile ~= nil and tile.build == target then
							return false
						end
						if tile ~= nil and tile.build ~= nil and tile.build.team ~= unit.team then
							blockedByBlock = true
							return true
						else
							return tile == nil or tile:solid()
						end
					end
					return false
				end
			)

			-- shoot when there's an enemy block in the way
			if blockedByBlock then
				shoot = true
			end

			if not blocked then
				moveToTarget = true
				-- move towards target directly
				unit:movePref(vec:set(target):sub(unit):limit(unit:speed()))
			end
		end
	end

	if not moveToTarget then
		local move = true

		-- stop moving toward the drop zone if applicable
		local rules = Vars.state.rules
		if core == nil and rules.waves and unit.team == rules.defaultTeam then
			local spawner = self:getClosestSpawner()
			if spawner ~= nil and unit:within(spawner, f32(rules.dropZoneRadius + 120)) then
				move = false
			end
		end

		if move then
			self:pathfind(fieldCore)
		end
	end

	unit:controlWeapons(rotate, shoot)

	self:faceTarget()
end

function SuicideAI.target(self: any, x: number, y: number, range: number, air: boolean, ground: boolean): any?
	return Units.closestTarget(self.unit.team, x, y, range, function(u: any): boolean
		return u:checkTarget(air, ground)
	end, function(t: any): boolean
		-- do not target conveyors/conduits
		return ground and not (isA(t.block, Conveyor) or isA(t.block, Conduit))
	end)
end

return SuicideAI
