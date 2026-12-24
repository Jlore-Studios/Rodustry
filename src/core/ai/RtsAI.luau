--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/ai/RtsAI.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the debug drawing is left out.

-- Commands an AI team's units: every two seconds it groups the idle ones into squads, sends each to defend what was
-- damaged or to attack the target its strength is best against, and makes core units where the team has too few.
--
-- The translation:
--   - Upstream's debug mode (the mindustry.debug system property) draws target weights and labels. It is off here.
--   - Its listener is made with this module, as Java's is with the class: Events.clear() takes both away.
--   - What was damaged is an OrderedSet, where Java has an ObjectSet. Of two buildings that ask for the same defense, the
--     first one asked wins, and Java's order is that of identity hashes: the same game could go another way.
local BlockFlag = require("../world/meta/BlockFlag")
local CoreBlock = require("../world/blocks/storage/CoreBlock")
local EntityProcess = require("../entities/EntityProcess")
local Events = require("../arc/Events")
local EventType = require("../game/EventType")
local Fx = require("../content/Fx")
local Intersector = require("../arc/math/geom/Intersector")
local IntSet = require("../arc/struct/IntSet")
local Interval = require("../arc/util/Interval")
local Mathf = require("../arc/math/Mathf")
local Num = require("../java/Num")
local ObjectFloatMap = require("../arc/struct/ObjectFloatMap")
local OrderedSet = require("../arc/struct/OrderedSet")
local Seq = require("../arc/struct/Seq")
local Structs = require("../arc/util/Structs")
local Tmp = require("../arc/util/Tmp")
local Turret = require("../world/blocks/defense/turrets/Turret")
local BaseTurret = require("../world/blocks/defense/turrets/BaseTurret")
local AIController = require("../entities/units/AIController")
local CommandAI = require("./types/CommandAI")
local Vars = require("../Vars")
local Vec2 = require("../arc/math/geom/Vec2")
local World = require("../core/World")

local Units = require("../entities/Units")

local f32 = Num.f32
local isBuild = AIController.isBuild

local targets = Seq.new()
local squad, stack = Seq.new(false), Seq.new()
local used = IntSet.new()
local assignedTargets, invalidTarget = IntSet.new(), IntSet.new()
local squadRadius = 60
local timeUpdate, timerSpawn, maxTargetsChecked = 0, 1, 15

-- in order of priority??
local flags = { BlockFlag.generator, BlockFlag.factory, BlockFlag.core, BlockFlag.battery, BlockFlag.drill }
local weights = ObjectFloatMap.new()

local RtsAI = {}
RtsAI.__index = RtsAI

export type RtsAI = any

-- must be static, as this class can get instantiated many times; event listeners are hard to clean up
Events.onStatic(EventType.BuildDamageEvent, function(e: any)
	if e.build.team:rules().rtsAi then
		local ai = e.build.team:data().rtsAi
		if ai ~= nil then
			ai.damagedSet:add(e.build)
		end
	end
end)

function RtsAI.construct(self: RtsAI, data: any)
	self.timer = Interval.new(10)
	self.damagedSet = OrderedSet.new()
	self.damaged = Seq.new(false)
	self.data = data
	self.timer:reset(0, Mathf.random(60 * 2))
end

function RtsAI.new(data: any): RtsAI
	local self = setmetatable({}, RtsAI)
	RtsAI.construct(self, data)
	return self
end

function RtsAI.update(self: RtsAI)
	if self.timer:get(timeUpdate, 60 * 2) then
		self:assignSquads()
		self:checkBuilding()
	end
end

function RtsAI.checkBuilding(self: RtsAI)
	local data = self.data
	if data.team:rules().aiCoreSpawn and self.timer:get(timerSpawn, 60 * 7) and data:hasCore() then
		local block = data:core().block
		local coreUnits = data:countType(block.unitType)

		-- create AI core unit(s) at random cores
		if coreUnits < data.cores.size then
			local unit = block.unitType:create(data.team)
			unit:set(data.cores:random())
			unit:add()
			Fx.spawn:at(unit)
		end
	end
end

function RtsAI.assignSquads(self: RtsAI)
	local data = self.data
	assignedTargets:clear()
	used:clear()
	self.damaged:addAll(self.damagedSet)
	self.damagedSet:clear()

	local didDefend = false

	for _, unit in data.units do
		if not used:add(unit.id) then
			continue
		end
		local cai = unit.controller
		if CommandAI.instanceOf(cai) and not cai:hasCommand() and not cai:isAttacking() then
			squad:clear()
			squad:add(unit)

			stack:clear()
			stack:add(unit)

			local rad = f32(squadRadius + f32(unit.hitSize * 1.5))

			while stack.size > 0 do
				local next = stack:pop()

				data:tree():intersect(f32(next.x - rad / 2), f32(next.y - rad / 2), rad, rad, function(u: any)
					local ai = u.controller
					if
						CommandAI.instanceOf(ai)
						and not ai:hasCommand()
						and ((u.flag == 0) == (unit.flag == 0))
						and used:add(u.id)
					then
						squad:add(u)
						stack:add(u)
					end
				end)
			end

			if self:handleSquad(squad, not didDefend) then
				didDefend = true
			end
		end
	end

	self.damaged:clear()
end

function RtsAI.handleSquad(self: RtsAI, units: any, _noDefenders: boolean): boolean
	if units:isEmpty() then
		return false
	end
	local data = self.data

	local naval = EntityProcess.is(units:first(), "WaterMoveComp")

	local health, dps = 0, 0
	local ax, ay = 0, 0
	local targetAir, targetGround = true, true

	for _, unit in units do
		if not unit.type.targetAir then
			targetAir = false
		end
		if not unit.type.targetGround then
			targetGround = false
		end

		ax = f32(ax + unit.x)
		ay = f32(ay + unit.y)
		health = f32(health + unit.health)
		dps = f32(dps + unit.type.dpsEstimate)
	end
	ax = f32(ax / units.size)
	ay = f32(ay / units.size)

	local defend: any = nil
	local defendingCore = false

	-- there is something to defend, see if it's worth the time
	if self.damaged.size > 0 and not naval then
		local best = self.damaged:minFloatf(function(b: any): number
			-- rush to core IMMEDIATELY
			if isBuild(b, CoreBlock, "CoreBuild") then
				return -999999
			end

			return b:dst(ax, ay)
		end)

		-- defend when close, or this is the only squad defending
		if
			best ~= nil
			and (
				isBuild(best, CoreBlock, "CoreBuild")
				or units.size >= data.team:rules().rtsMinSquad
				or (units.size > 0 and units:first().flag ~= 0)
				or best:within(ax, ay, 1000)
			)
		then
			defend = best

			if isBuild(best, CoreBlock, "CoreBuild") then
				defendingCore = true
			end
		end
	end

	-- find aggressor, or else, the thing being attacked
	local defendPos: any = nil
	local defendTarget: any = nil
	if defend ~= nil then
		local checkRange = 350

		local aggressor = Units.closestEnemy(data.team, defend.x, defend.y, checkRange, function(u: any): boolean
			return u:checkTarget(targetAir, targetGround)
		end)
		if aggressor ~= nil then
			-- do not target it directly - target the position?
			defendPos = Vec2.new(aggressor.x, aggressor.y)
			defendTarget = aggressor
		else
			local mindst = 3.4028234663852886e38 -- Float.MAX_VALUE
			local build = nil

			-- find closest turret to attack.
			for _, turret in Vars.indexer:getEnemy(data.team, BlockFlag.turret) do
				if turret:within(defend, turret:range()) then
					local dst = turret:dst2(defend)
					if dst < mindst then
						mindst = dst
						build = turret
					end
				end
			end

			if build ~= nil then
				defendTarget = build
			end
		end
	end

	local anyDefend = defendPos ~= nil or defendTarget ~= nil

	invalidTarget:clear()

	for _, unit in squad do
		local ai = unit.controller
		if CommandAI.instanceOf(ai) then
			invalidTarget:addAll(ai.unreachableBuildings)
		end
	end

	local build = if anyDefend
		then nil
		else self:findTarget(
			ax,
			ay,
			units.size,
			dps,
			health,
			units:first().flag == 0,
			units:first():isFlying(),
			naval
		)

	if build ~= nil or anyDefend then
		for _, unit in units do
			if unit:isCommandable() and not unit:command():hasCommand() then
				if
					defendPos ~= nil
					and not unit:isPathImpassable(World.toTile(defendPos.x), World.toTile(defendPos.y))
				then
					unit:command():commandPosition(defendPos, true)
				else
					unit:command()
						:commandTarget(if defendTarget == nil then build else defendTarget, defendTarget ~= nil)
				end

				-- assign a flag, so it will be "mobilized" more easily later
				if not defendingCore then
					unit.flag = 1
				end
			end
		end
	end

	return anyDefend
end

function RtsAI.findTarget(
	self: RtsAI,
	x: number,
	y: number,
	total: number,
	dps: number,
	health: number,
	checkWeight: boolean,
	air: boolean,
	naval: boolean
): any?
	local team = self.data.team
	if total < team:rules().rtsMinSquad then
		return nil
	end

	-- flag priority?
	-- 1. generator
	-- 2. factory
	-- 3. core
	targets:clear()
	if naval then
		-- naval units can only target enemy cores, because those are assumed to always be reachable. other blocks may
		-- not be!
		targets:addAll(Vars.indexer:getEnemy(team, BlockFlag.core))
	else
		for _, flag in flags do
			targets:addAll(Vars.indexer:getEnemy(team, flag))
		end
	end
	targets:removeAll(function(b: any): boolean
		return assignedTargets:contains(b.id) or invalidTarget:contains(b:pos())
	end)

	if targets.size == 0 then
		return nil
	end

	weights:clear()

	-- only check a maximum number of targets to prevent hammering the CPU with estimateStats calls
	targets:shuffle()
	targets:truncate(maxTargetsChecked)

	for _, target in targets do
		weights:put(target, self:estimateStats(x, y, target.x, target.y, dps, health, air))
	end

	local result = targets:min(Structs.comps(
		-- weight is most important?
		Structs.comparingFloat(function(b: any): number
			return f32(f32(1 - weights:get(b, 0)) + f32(b:dst(x, y) / 10000))
		end),
		-- then distance
		Structs.comparingFloat(function(b: any): number
			return b:dst2(x, y)
		end)
	))

	local weight = weights:get(result, 0)
	local rules = team:rules()
	if checkWeight and (weight < rules.rtsMinWeight and total < rules.rtsMaxSquad) and total < Units.getCap(team) then
		return nil
	end

	assignedTargets:add(result.id)
	return result
end

function RtsAI.estimateStats(
	self: RtsAI,
	fromX: number,
	fromY: number,
	x: number,
	y: number,
	selfDps: number,
	selfHealth: number,
	air: boolean
): number
	local team = self.data.team
	local hp, dp = 0, 0
	local extraRadius = 50

	for _, t in Vars.indexer:getEnemy(team, BlockFlag.turret) do
		local block = t.block
		if
			isBuild(t, BaseTurret, "BaseTurretBuild")
			and AIController.isA(block, Turret)
			and ((block.targetAir and air) or (block.targetGround and not air))
			and Intersector.distanceSegmentPoint(fromX, fromY, x, y, t.x, t.y) <= f32(t:range() + extraRadius)
		then
			hp = f32(hp + t.health)
			dp = f32(dp + t:estimateDps())
		end
	end

	Tmp.r1:set(fromX, fromY, f32(x - fromX), f32(y - fromY)):normalize():grow(140 * 2)

	-- add on extra radius, assume unit range is below that...?
	Units.nearbyEnemies(team, Tmp.r1, function(other: any)
		if
			Intersector.distanceSegmentPoint(fromX, fromY, x, y, other.x, other.y)
			<= f32(other:range() + extraRadius)
		then
			hp = f32(hp + other.health)
			dp = f32(dp + other.type.dpsEstimate)
		end
	end)

	local timeDestroyOther = if Mathf.zero(selfDps, f32(0.001)) then math.huge else f32(hp / selfDps)
	local timeDestroySelf = if Mathf.zero(dp) then math.huge else f32(selfHealth / dp)

	-- other can never be destroyed | other destroys self instantly
	if math.abs(timeDestroyOther) == math.huge or Mathf.zero(timeDestroySelf) then
		return 0
	end
	-- self can never be destroyed | self destroys other instantly
	if math.abs(timeDestroySelf) == math.huge or Mathf.zero(timeDestroyOther) then
		return 100000
	end

	-- examples:
	--  self 10 sec / other 10 sec -> can destroy target with 100 % losses -> returns 1
	--  self 5 sec / other 10 sec -> can destroy about half of other -> returns 0.5 (needs to be 2x stronger to defeat)
	return f32(timeDestroySelf / timeDestroyOther)
end

return RtsAI
