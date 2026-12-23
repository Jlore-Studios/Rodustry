--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/comp/BuilderComp.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: partial: no drawing.

-- An entity that builds: a queue of plans, and the work on the first one it can reach.
--
--   - addBuild(plan) and addBuild(plan, tail) are one method.
--   - Vars.control's sound loop and buildAlpha's fade are a client's: a server (Vars.headless) skips them, as Java's.
--   - Partial (port/status.json): drawPlan, drawPlanTop, drawBuilding and drawBuildingBeam are not yet ported.
local Build = require("../../world/Build")
local BuildPlan = require("../units/BuildPlan")
local Building = require("../Building")
local Call = require("../../gen/Call")
local EventType = require("../../game/EventType")
local Events = require("../../arc/Events")
local Mathf = require("../../arc/math/Mathf")
local Num = require("../../java/Num")
local PosComp = require("./PosComp")
local Queue = require("../../arc/struct/Queue")
local RotComp = require("./RotComp")
local Rules = require("../../game/Rules")
local Sounds = require("../../gen/Sounds")
local StatusComp = require("./StatusComp")
local Team = require("../../game/Team")
local TeamComp = require("./TeamComp")
local Time = require("../../arc/util/Time")
local lazy = require("../../java/lazy")

local constructBlock = lazy(function(): any
	return (require :: any)("../../world/blocks/ConstructBlock")
end)
local blocks = lazy(function(): any
	return (require :: any)("../../content/Blocks")
end)

local f32 = Num.f32
local MAX_VALUE = 3.4028234663852886e38

local BuilderComp = {}

export type Fields = {
	plans: Queue.Queue,
	updateBuilding: boolean,
	buildCounter: number,
	lastActive: any,
	lastSize: number,
	buildAlpha: number,
}

BuilderComp.fields = {
	updateBuilding = true,
	buildCounter = 0,
	lastSize = 0,
	buildAlpha = 0,
}

BuilderComp.component = {
	name = "BuilderComp",
	syncLocal = { plans = true, updateBuilding = true },
	depends = { PosComp, StatusComp, TeamComp, RotComp } :: { any },
	fresh = {
		{
			name = "plans",
			make = function(): any
				return Queue.new(1)
			end,
		},
	},
	nulls = { "lastActive" },
}

local function notPorted(what: string): never
	error(`BuilderComp: not yet ported ({what})`, 3)
end

local vars = lazy(function(): any
	return (require :: any)("../../Vars")
end)

-- Java's `build instanceof ConstructBuild`.
local function isConstructBuild(build: any): boolean
	if build == nil then
		return false
	end
	return Building.instanceOf(build, constructBlock().ConstructBuild)
end

-- Whether the core has less than needed(stack) of an item the block takes. nil needs nothing.
local function lacks(core: any, requirements: { any }, needed: (stack: any) -> number?): boolean
	for _, stack in requirements do
		local amount = needed(stack)
		if amount ~= nil and not core.items:has(stack.item, amount) then
			return true
		end
	end
	return false
end

function BuilderComp.canBuild(entity: any): boolean
	return entity.type.buildSpeed > 0 and entity.buildSpeedMultiplier > 0
end

function BuilderComp.update(entity: any)
	entity:updateBuildLogic()
end

function BuilderComp.afterRead(entity: any)
	--why would this happen?
	if entity.plans == nil then
		entity.plans = Queue.new(1)
	end
end

function BuilderComp.validatePlans(entity: any)
	local plans = entity.plans
	if plans.size > 0 then
		local world = vars().world
		local air = blocks().air
		local it = plans:iterator()
		while it:hasNext() do
			local plan = it:next()
			local tile = world:tile(plan.x, plan.y)
			local block = plan.block
			local build = if tile ~= nil then tile.build else nil
			local isSameDerelict = build ~= nil
				and tile:block() == block
				and build:tileX() == plan.x
				and build:tileY() == plan.y
				and tile:team() == Team.derelict
			if
				tile == nil
				or (plan.breaking and tile:block() == air)
				or (
					not plan.breaking
					and ((build ~= nil and build.rotation == plan.rotation and not isSameDerelict) or not block.rotate)
					--the block must be the same, but not derelict and the same
					and (
						(tile:block() == block and not isSameDerelict)
						--same floor or overlay
						or (
							block ~= nil
							and (
								(block:isOverlay() and block == tile:overlay())
								or (block:isFloor() and block == tile:floor())
							)
						)
					)
				)
			then
				it:remove()
			end
		end
	end
end

function BuilderComp.updateBuildLogic(entity: any)
	local type = entity.type
	if type.buildSpeed <= 0 then
		return
	end

	local Vars = vars()
	local state = Vars.state
	local rules, team, plans = state.rules, entity.team, entity.plans

	if not Vars.headless then
		--visual activity update
		if entity.lastActive ~= nil and entity.buildAlpha <= f32(0.01) then
			entity.lastActive = nil
		end

		entity.buildAlpha = Mathf.lerpDelta(entity.buildAlpha, if entity:activelyBuilding() then 1 else 0, f32(0.15))
	end

	entity:validatePlans()

	if not entity.updateBuilding or not entity:canBuild() then
		return
	end

	local finalPlaceDst = if rules.infiniteResources then MAX_VALUE else type.buildRange
	local infinite = rules.infiniteResources or team:rules().infiniteResources

	local counter = f32(entity.buildCounter + Time.delta)
	if counter ~= counter or math.abs(counter) == math.huge then
		counter = 0
	end
	entity.buildCounter = Num.min(counter, 10)

	local instant = rules.instantBuild and rules.infiniteResources

	--random attempt to fix a freeze that only occurs on Android
	local maxPerFrame = if instant then plans.size else 10
	local count = 0

	local core = entity:core()

	if core == nil and not infinite then
		return
	end

	-- Java's while condition: `count++ < maxPerFrame` counts only when the first part holds.
	local function another(): boolean
		if not (entity.buildCounter >= 1 or instant) then
			return false
		end
		count += 1
		return count <= maxPerFrame and plans.size > 0
	end

	while another() do
		entity.buildCounter = f32(entity.buildCounter - 1)

		--find the next build plan
		if plans.size > 1 then
			local total = 0
			local size = plans.size
			local bestDst = MAX_VALUE
			local foundAny = false
			local bestIndex = -1
			while total < size do
				local plan = entity:buildPlan()

				local dst = plan:dst2(entity)
				local within = dst <= f32(finalPlaceDst * finalPlaceDst)
				--if it's a valid plan within range, break out of the loop
				if within and not entity:shouldSkip(plan, core) then
					foundAny = true
					break
				elseif within and dst < bestDst then --it's still bad, but at least it's within build radius
					bestIndex = total
					bestDst = dst
				end

				plans:removeFirst()
				plans:addLast(plan)
				total += 1
			end

			--all the plans were useless, and the current one can't be reached. skip to the closest one, if applicable
			if not foundAny and bestIndex > 0 and not entity:within(entity:buildPlan(), finalPlaceDst) then
				--this is slow, but should be rare in practice
				for _ = 1, bestIndex do
					plans:addLast(plans:removeFirst())
				end
			end
		end

		local current = entity:buildPlan()
		local tile = current:tile()
		local block = current.block

		entity.lastActive = current
		entity.buildAlpha = 1
		if current.breaking then
			entity.lastSize = tile:block().size
		end

		if not entity:within(tile, finalPlaceDst) then
			continue
		end

		if not Vars.headless and Vars.control ~= nil then
			Vars.control.sound:loop(Sounds.loopBuild, tile, f32(1.3))
		end

		local allowBuildCurrent = block ~= nil
			and (
				state:isEditor()
				or (rules.waves and team == rules.waveTeam and block:isVisible())
				or (block:unlockedNowHost() and block:environmentBuildable() and block:isPlaceable())
			)

		local cb = tile.build
		if not isConstructBuild(cb) then
			if
				not current.initialized
				and not current.breaking
				and Build.validPlaceIgnoreUnits(block, team, current.x, current.y, current.rotation, true, true)
				and allowBuildCurrent
			then
				if Build.checkNoUnitOverlap(block, current.x, current.y) then
					local hasAll = infinite
						or current:isRotation(team)
						--derelict repair
						or (tile:team() == Team.derelict and tile:block() == block and tile.build ~= nil and tile:block().allowDerelictRepair and rules.derelictRepair)
						--make sure there's at least 1 item of each type first
						or not lacks(core, block.requirements, function(stack: any): number
							return math.min(Mathf.round(f32(stack.amount * rules.buildCostMultiplier)), 1)
						end)

					if hasAll then
						Call.beginPlace(
							entity,
							block,
							team,
							current.x,
							current.y,
							current.rotation,
							if block.instantBuild then current.config else nil
						)

						if not Vars.net:client() and block.instantBuild then
							if plans.size > 0 then
								plans:removeFirst()
							end
							continue
						end
					else
						current.stuck = true
					end
				else
					--there's a unit blocking the plan, skip it
					plans:removeFirst()
					plans:addLast(current)
					continue
				end
			elseif not current.initialized and current.breaking and Build.validBreak(team, current.x, current.y) then
				Call.beginBreak(entity, team, current.x, current.y)
			else
				plans:removeFirst()
				continue
			end
		elseif
			(tile:team() ~= team and tile:team() ~= Team.derelict)
			or (not current.breaking and (cb.current ~= block or cb.tile ~= current:tile()))
		then
			plans:removeFirst()
			continue
		end

		if not current.initialized and isConstructBuild(tile.build) then
			Events.fire(EventType.BuildSelectEvent.new(tile, team, entity, current.breaking))
			current.initialized = true
		end

		--if there is no core to build with or no build entity, stop building!
		if not isConstructBuild(tile.build) then
			continue
		end
		local construct = tile.build

		local bs = f32(1 / construct.buildCost)
		bs = f32(f32(f32(bs * type.buildSpeed) * entity.buildSpeedMultiplier) * Rules.buildSpeed(rules, team))

		--otherwise, update it.
		if current.breaking then
			construct:deconstruct(entity, core, bs)
		elseif allowBuildCurrent then --only allow building unlocked blocks
			construct:constructUnit(entity, core, bs, current.config)
		end

		current.stuck = Mathf.equal(current.progress, construct.progressField)
		current.progress = construct.progressField
	end
end

function BuilderComp.drawPlan(_entity: any, _plan: any, _alpha: number)
	notPorted("drawing")
end

function BuilderComp.drawPlanTop(_entity: any, _plan: any, _alpha: number)
	notPorted("drawing")
end

-- Whether this plan should be skipped, in favor of the next one.
function BuilderComp.shouldSkip(entity: any, plan: any, core: any?): boolean
	local rules = vars().state.rules
	if
		rules.infiniteResources
		or entity.team:rules().infiniteResources
		or plan.breaking
		or core == nil
		or plan:isRotation(entity.team)
		or plan:isDerelictRepair()
	then
		return false
	end

	local requirements = plan.block.requirements
	return (plan.stuck and not core.items:has(requirements))
		or lacks(core, requirements, function(stack: any): number?
			if Mathf.round(f32(stack.amount * rules.buildCostMultiplier)) > 0 then
				return math.min(stack.amount, 15)
			end
			return nil
		end)
end

function BuilderComp.removeBuild(entity: any, x: number, y: number, breaking: boolean)
	--remove matching plan
	local idx = entity.plans:indexOfBoolf(function(req: any): boolean
		return req.breaking == breaking and req.x == x and req.y == y
	end)
	if idx ~= -1 then
		entity.plans:removeIndex(idx)
	end
end

-- Whether this builder's place queue contains items.
function BuilderComp.isBuilding(entity: any): boolean
	return entity.plans.size ~= 0
end

-- Clears the placement queue.
function BuilderComp.clearBuilding(entity: any)
	entity.plans:clear()
end

-- Adds a build plan to the queue (its tail, unless told otherwise), in place of one at the same spot.
function BuilderComp.addBuild(entity: any, place: any, tail: boolean?)
	if not entity:canBuild() then
		return
	end

	local plans = entity.plans
	local replace: any = nil
	for i = 0, plans.size - 1 do
		local plan = plans:get(i)
		if plan.x == place.x and plan.y == place.y then
			replace = plan
			break
		end
	end
	if replace ~= nil then
		plans:remove(replace)
	end
	local tile = vars().world:tile(place.x, place.y)
	if tile ~= nil and isConstructBuild(tile.build) then
		place.progress = tile.build.progressField
	end
	if tail ~= false then
		plans:addLast(place)
	else
		plans:addFirst(place)
	end
end

function BuilderComp.activelyBuilding(entity: any): boolean
	--not actively building when not near the build plan
	if entity:isBuilding() then
		local state = vars().state
		local plan = entity:buildPlan()
		if
			not state:isEditor()
			and plan ~= nil
			and not entity:within(plan, if state.rules.infiniteResources then MAX_VALUE else entity.type.buildRange)
		then
			return false
		end
	end
	return entity:isBuilding() and entity.updateBuilding
end

-- The build plan currently active, or the one at the top of the queue.
function BuilderComp.buildPlan(entity: any): BuildPlan.BuildPlan?
	return if entity.plans.size == 0 then nil else entity.plans:first()
end

function BuilderComp.drawBuilding(_entity: any)
	notPorted("drawing")
end

function BuilderComp.drawBuildingBeam(_entity: any, _px: number, _py: number)
	notPorted("drawing")
end

return BuilderComp
