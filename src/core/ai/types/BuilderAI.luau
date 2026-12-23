--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/ai/types/BuilderAI.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: partial: whole, but for calls to Units, not yet ported.

-- A unit that builds: it helps whoever is building near it, rebuilds what its team has lost, and keeps away from
-- enemies while there is nothing to build. BuilderAI.new(alwaysFlee, fleeRange) and BuilderAI.new() are upstream's.
local AIController = require("../../entities/units/AIController")
local Build = require("../../world/Build")
local BuildPlan = require("../../entities/units/BuildPlan")
local CommandAI = require("./CommandAI")
local ConstructBlock = require("../../world/blocks/ConstructBlock")
local FlyingAI = require("./FlyingAI")
local GroundAI = require("./GroundAI")
local Groups = require("../../gen/Groups")
local Num = require("../../java/Num")
local Pending = require("../Pending")
local PrebuildAI = require("./PrebuildAI")
local Time = require("../../arc/util/Time")
local UnitStance = require("../UnitStance")
local Vars = require("../../Vars")

local Units = Pending.module("Units")

local f32 = Num.f32
local timerTarget2, timerTarget3, timerTarget4 =
	AIController.timerTarget2, AIController.timerTarget3, AIController.timerTarget4
local tilesize = Vars.tilesize

local BuilderAI = setmetatable({}, AIController)
BuilderAI.__index = BuilderAI

BuilderAI.buildRadius = 1500
BuilderAI.retreatDst = 110
BuilderAI.retreatDelay = Time.toSeconds * 2
BuilderAI.defaultRebuildPeriod = 60 * 2

function BuilderAI.construct(self: any, alwaysFlee: boolean?, fleeRange: number?)
	AIController.construct(self)
	self.assistFollowing = nil
	self.following = nil
	self.enemy = nil
	self.lastPlan = nil

	self.fleeRange = if fleeRange == nil then 370 else fleeRange
	self.rebuildPeriod = BuilderAI.defaultRebuildPeriod
	self.alwaysFlee = alwaysFlee == true
	self.onlyAssist = false

	self.found = false
	self.retreatTimer = 0
end

function BuilderAI.new(alwaysFlee: boolean?, fleeRange: number?): any
	local self = setmetatable({}, BuilderAI)
	BuilderAI.construct(self, alwaysFlee, fleeRange)
	return self
end

function BuilderAI.instanceOf(x: any): boolean
	return AIController.isA(x, BuilderAI)
end

function BuilderAI.init(self: any)
	-- rebuild much faster with buildAI; there are usually few builder units so this is fine
	if self.rebuildPeriod == BuilderAI.defaultRebuildPeriod and self.unit.team:rules().buildAi then
		self.rebuildPeriod = 10
	end
end

function BuilderAI.updateMovement(self: any)
	local unit, target = self.unit, self.targetField
	local rules = Vars.state.rules

	if target ~= nil and self:shouldShoot() then
		unit:lookAt(target)
	elseif not unit.type.flying then
		unit:lookAt(unit:prefRotation())
	end

	unit.updateBuilding = true

	if self.assistFollowing ~= nil and not self.assistFollowing:isValid() then
		self.assistFollowing = nil
	end
	if self.following ~= nil and not self.following:isValid() then
		self.following = nil
	end

	if self.assistFollowing ~= nil and self.assistFollowing:activelyBuilding() then
		self.following = self.assistFollowing
	end

	local moving = false
	local hold = self:hasStance(UnitStance.holdPosition)

	local following = self.following
	if following ~= nil then
		self.retreatTimer = 0
		-- try to follow and mimic someone

		-- validate follower
		if not following:isValid() or not following:activelyBuilding() then
			self.following = nil
			unit.plans:clear()
			return
		end

		-- set to follower's first build plan, whatever that is
		unit.plans:clear()
		unit.plans:addFirst(following:buildPlan())
		self.lastPlan = nil
	elseif (unit:buildPlan() == nil or self.alwaysFlee) and not hold then
		-- not following anyone or building
		if self.timer:get(timerTarget4, 40) then
			self.enemy = self:target(unit.x, unit.y, self.fleeRange, true, true)
		end

		-- fly away from enemy when not doing anything, but only after a delay
		self.retreatTimer = f32(self.retreatTimer + Time.delta)
		if self.retreatTimer >= BuilderAI.retreatDelay or self.alwaysFlee then
			if self.enemy ~= nil then
				unit:clearBuilding()
				local core = unit:closestCore()
				if core ~= nil and not unit:within(core, BuilderAI.retreatDst) then
					self:moveTo(core, BuilderAI.retreatDst)
					moving = true
				end
			end
		end
	end

	if unit:buildPlan() ~= nil then
		if not self.alwaysFlee then
			self.retreatTimer = 0
		end
		-- approach plan if building
		local req = unit:buildPlan()

		-- clear break plan if another player is breaking something
		if not req.breaking and self.timer:get(timerTarget2, 40) then
			for _, player in Groups.player do
				if
					player:isBuilder()
					and player:unit():activelyBuilding()
					and player:unit():buildPlan():samePos(req)
					and player:unit():buildPlan().breaking
				then
					unit.plans:removeFirst()
					-- remove from list of plans
					unit.team:data().plans:removeBoolf(function(p: any): boolean
						return p.x == req.x and p.y == req.y
					end)
					return
				end
			end
		end

		local lastPlan = self.lastPlan
		local valid = not (lastPlan ~= nil and lastPlan.removed)
			and (
				(
					req:tile() ~= nil
					and AIController.isBuild(req:tile().build, ConstructBlock, "ConstructBuild")
					and req:tile().build.current == req.block
				)
				or if req.breaking
					then Build.validBreak(unit.team, req.x, req.y)
					else Build.validPlace(req.block, unit.team, req.x, req.y, req.rotation)
			)

		if valid then
			if not hold then
				local range = Num.min(f32(unit.type.buildRange - unit.type.hitSize * 2), BuilderAI.buildRadius)
				-- move toward the plan
				self:moveTo(req:tile(), range, 20)
				moving = not unit:within(req:tile(), range)
			elseif not unit:within(req, f32(unit.type.buildRange - tilesize)) and not rules.infiniteResources then
				-- discard the plan, it's too far away to reach while holding position. try the next one
				unit.plans:removeFirst()
				self.lastPlan = nil
			end
		else
			-- discard invalid plan
			unit.plans:removeFirst()
			self.lastPlan = nil
		end
	else
		local assist = self.assistFollowing
		if assist ~= nil and not hold then
			local reach = f32(assist.type.hitSize + unit.type.hitSize / 2)
			self:moveTo(assist, f32(reach + 60))
			moving = not unit:within(assist, f32(reach + 65))
		end

		-- follow someone and help them build
		if self.timer:get(timerTarget2, 20) then
			self.found = false

			Units.nearby(unit.team, unit.x, unit.y, BuilderAI.buildRadius, function(u: any)
				if self.found then
					return
				end

				if u:canBuild() and u ~= unit and u:activelyBuilding() then
					local plan = u:buildPlan()

					local build = Vars.world:build(plan.x, plan.y)
					if AIController.isBuild(build, ConstructBlock, "ConstructBuild") then
						local dist = Num.min(f32(build:dst(unit) - unit.type.buildRange), 0)

						-- make sure you can reach the plan in time
						if f32(dist / unit:speed()) < f32(build.buildCost * f32(0.9)) then
							self.following = u
							self.found = true
						end
					end
				end
			end)

			if self.onlyAssist then
				local minDst = 3.4028234663852886e38 -- Float.MAX_VALUE
				local closest: any = nil
				for _, player in Groups.player do
					if not player:dead() and player:isBuilder() and player.team == unit.team then
						local dst = player:dst2(unit)
						if dst < minDst then
							closest = player
							minDst = dst
						end
					end
				end

				self.assistFollowing = if closest == nil then nil else closest:unit()
			end
		end

		-- find new plan
		if
			not self.onlyAssist
			and not unit.team:data().plans:isEmpty()
			and self.following == nil
			and self.timer:get(timerTarget3, self.rebuildPeriod)
		then
			local blocks = unit.team:data().plans

			if hold then
				-- essentially build turret behavior (find first plan in range)
				for i = 0, blocks.size - 1 do
					local block = blocks:get(i)
					if
						rules.infiniteResources
						or unit:within(block.x * tilesize, block.y * tilesize, unit.type.buildRange)
					then
						if Build.validPlace(block.block, unit.team, block.x, block.y, block.rotation) then
							unit:addBuild(BuildPlan.new(block.x, block.y, block.rotation, block.block, block.config))
							-- shift build plan to tail so next unit builds something else
							blocks:addLast(blocks:removeIndex(i))
							self.lastPlan = block
							break
						end
					end
				end
			else
				local block = blocks:first()

				-- check if it's already been placed
				local tile = Vars.world:tile(block.x, block.y)
				if tile ~= nil and tile:block() == block.block then
					blocks:removeFirst()
				elseif
					Build.validPlace(block.block, unit.team, block.x, block.y, block.rotation)
					and (not self.alwaysFlee or not self:nearEnemy(block.x, block.y))
				then -- check if it's valid
					self.lastPlan = block
					-- add build plan
					unit:addBuild(BuildPlan.new(block.x, block.y, block.rotation, block.block, block.config))
					-- shift build plan to tail so next unit builds something else
					blocks:addLast(blocks:removeFirst())
				else
					-- shift head of queue to tail, try something else next time
					blocks:addLast(blocks:removeFirst())
				end
			end
		end
	end

	if not unit.type.flying then
		unit:updateBoosting(
			unit.type.boostWhenBuilding
				or moving
				or unit:floorOn().isDuct
				or unit:floorOn().damageTaken > 0
				or unit:floorOn():isDeep()
		)
	end
end

function BuilderAI.nearEnemy(self: any, x: number, y: number): boolean
	local fleeRange = self.fleeRange
	return Units.nearEnemy(
		self.unit.team,
		f32(x * tilesize - fleeRange / 2),
		f32(y * tilesize - fleeRange / 2),
		fleeRange,
		fleeRange
	)
end

function BuilderAI.fallback(self: any): any?
	local unit = self.unit
	if unit.team:isAI() and unit.team:rules().prebuildAi then
		return PrebuildAI.new()
	end
	return if unit.type.flying then FlyingAI.new() else GroundAI.new()
end

function BuilderAI.useFallback(self: any): boolean
	local unit = self.unit
	if unit.team:isAI() and unit.team:rules().prebuildAi then
		return true
	end
	local rules = Vars.state.rules
	return rules.waves and unit.team == rules.waveTeam and not unit.team:rules().rtsAi
end

function BuilderAI.shouldFire(self: any): boolean
	local ai = self.unit:controller()
	return not CommandAI.instanceOf(ai) or ai:shouldFire()
end

function BuilderAI.shouldShoot(self: any): boolean
	return not self.unit:isBuilding() and self.unit.type.canAttack
end

return BuilderAI
