--!strict
-- Rodustry: original file (GPL-3.0).
-- UnitType at work (src/core/type/UnitType.luau), held to Java's bit for bit (tools/extract/VectorsUnits.java, types):
-- the units every type makes and spawns and what controls them, units in segments, stances and commands, requirements,
-- what logic senses, path costs, the payload queries, the entity mapping's errors, and init over types of random fields.
-- Init over the game's own types is held to the content dump.
-- The units are upstream's classes, assembled from the ported components (tests/unitclasses.luau).

local assert = require("../../assert")
local parity = require("../../../tools/content/parity")
local statshape = require("../../statshape")
local unitclasses = require("../../unitclasses")
local units = require("../../units")
local AssemblerAI = require("../../../src/core/ai/types/AssemblerAI")
local BuilderAI = require("../../../src/core/ai/types/BuilderAI")
local CargoAI = require("../../../src/core/ai/types/CargoAI")
local CommandAI = require("../../../src/core/ai/types/CommandAI")
local ControlPathfinder = require("../../../src/core/ai/ControlPathfinder")
local DefenderAI = require("../../../src/core/ai/types/DefenderAI")
local EntityProcess = require("../../../src/core/entities/EntityProcess")
local FlyingAI = require("../../../src/core/ai/types/FlyingAI")
local FlyingFollowAI = require("../../../src/core/ai/types/FlyingFollowAI")
local GroundAI = require("../../../src/core/ai/types/GroundAI")
local Groups = require("../../../src/core/gen/Groups")
local HugAI = require("../../../src/core/ai/types/HugAI")
local LAccess = require("../../../src/core/logic/LAccess")
local Mathf = require("../../../src/core/arc/math/Mathf")
local MissileAI = require("../../../src/core/ai/types/MissileAI")
local NoAI = require("../../../src/core/ai/types/NoAI")
local Rand = require("../../../src/core/arc/math/Rand")
local Rules = require("../../../src/core/game/Rules")
local SegmentComp = require("../../../src/core/entities/comp/SegmentComp")
local Senseable = require("../../../src/core/logic/Senseable")
local Seq = require("../../../src/core/arc/struct/Seq")
local Stats = require("../../../src/core/world/meta/Stats")
local StatusEffects = require("../../../src/core/content/StatusEffects")
local SuicideAI = require("../../../src/core/ai/types/SuicideAI")
local Team = require("../../../src/core/game/Team")
local Teams = require("../../../src/core/game/Teams")
local UnitCommand = require("../../../src/core/ai/UnitCommand")
local UnitComp = require("../../../src/core/entities/comp/UnitComp")
local UnitPayload = require("../../../src/core/world/blocks/payloads/UnitPayload")
local UnitType = require("../../../src/core/type/UnitType")
local UnitTypes = require("../../../src/core/content/UnitTypes")
local Vars = require("../../../src/core/Vars")
local World = require("../../../src/core/core/World")
local Vec2 = require("../../../src/core/arc/math/geom/Vec2")

local bits, row = units.bits, units.row
local is = EntityProcess.is
local mapping = unitclasses.mapping

-- What a row is: its first value.
local MOUNT, UNIT, DRAWS, SPAWN, EVENT = 4, 5, 9, 15, 16
local CONTROLLER, STANCE, REQUIRE, SENSE, PATH, QUERY, CHILD, TYPE = 21, 22, 23, 24, 25, 26, 27, 28

-- In the order a log numbers them.
local CONTROLLERS: { any } = {
	GroundAI,
	FlyingAI,
	CommandAI,
	SuicideAI,
	DefenderAI,
	BuilderAI,
	FlyingFollowAI,
	HugAI,
	CargoAI,
	AssemblerAI,
	NoAI,
	MissileAI,
}
local TEAMS = { 0, 1, 2, 5, 100 }

local vectors = units.read("types")

-- Runs a test on content whose types make units, then takes the units away again. The tests share one content: each
-- puts back what it changes, and none reads the types that init's adds.
local content: any = nil
local function withUnits(test: () -> ())
	unitclasses.install()
	Vars.init()
	if content == nil then
		Vars.content:createBaseContent()
		Vars.content:init()
		content = { content = Vars.content, logicVars = Vars.logicVars }
	end
	Vars.content, Vars.logicVars = content.content, content.logicVars
	local indexer, world = Vars.indexer, Vars.world
	-- adding a unit makes the physics' trees, over the world's bounds
	Vars.world = World.new()
	local ok, err = pcall(test)
	Vars.indexer, Vars.world = indexer, world
	unitclasses.uninstall()
	Groups.clear()
	Vars.init()
	if not ok then
		error(err, 0)
	end
end

local function hash(text: string): number
	local h = 0x811c9dc5
	for i = 1, #text do
		h = bit32.bxor(h, string.byte(text, i))
		h = bit32.band(
			bit32.band(h, 0xffff) * 0x01000193 + bit32.lshift(bit32.band(bit32.rshift(h, 16) * 0x0193, 0xffff), 16),
			0xffffffff
		)
	end
	return h
end

local function signed(n: number): number
	return if n >= 0x80000000 then n - 0x100000000 else n
end

local function pick(rand: any, list: any): any
	return list:get(rand:randomInt(list.size - 1))
end

local function someTeam(rand: any): any
	return Team.get(TEAMS[rand:randomInt(#TEAMS - 1) + 1])
end

-- The rest of the file mirrors VectorsUnits' methods of the same names, one draw for one.
local function typeRules(rand: any)
	Groups.clear()
	Vars.state.rules = Rules.new()
	Vars.state.teams = Teams.new()
	local rules = Vars.state.rules
	rules.unitCap = 1000
	rules.waves = rand:randomInt(2) ~= 0
	rules.attackMode = rand:randomInt(3) == 0
	rules.pvp = rand:randomInt(5) == 0
	rules.defaultTeam = someTeam(rand)
	for _, team in TEAMS do
		rules.teams:get(Team.get(team)).rtsAi = rand:randomInt(2) == 0
	end
end

local function controller(c: any, u: any)
	local kind = table.find(CONTROLLERS, getmetatable(c))
	assert.truthy(kind ~= nil, "a controller no list has")
	local command = if CommandAI.instanceOf(c) then c.commandField else nil
	row(CONTROLLER, kind :: number - 1, bits(c.unit == u), if command == nil then -1 else command.id)
	if BuilderAI.instanceOf(c) then
		row(CONTROLLER, bits(c.alwaysFlee), bits(c.fleeRange), bits(c.onlyAssist))
	end
end

local function madeUnit(u: any)
	row(
		UNIT,
		u:classId(),
		u.type.id,
		u.team.id,
		bits(u.x),
		bits(u.y),
		bits(u.rotation),
		bits(u.elevation),
		bits(u.health),
		bits(u.maxHealth),
		bits(u.armor),
		bits(u.drag),
		bits(u.hitSize),
		bits(if is(u, "TimedKillComp") then u.lifetime else -1),
		bits(u.shield),
		#u.mounts,
		bits(u:isAdded())
	)
	for _, a in u.abilities do
		row(MOUNT, bits(a.data))
	end
	controller(u.controller, u)
end

local function makeUnit(rand: any, type: any)
	local team = someTeam(rand)
	local x, y = rand:random(-500, 500), rand:random(-500, 500)
	local rotation = rand:random(-400, 400)
	local pos = Vec2.new(x, y)
	local function cons(u: any)
		row(SPAWN, u.type.id, bits(u.x), bits(u.y), bits(u.rotation), bits(u:isAdded()))
	end
	local way = rand:randomInt(8)
	-- a block's own unit can't join the game
	if way == 0 or type == UnitTypes.block then
		madeUnit(type:create(team))
	elseif way == 1 then
		madeUnit(type:spawn(team, x, y, rotation, cons))
	elseif way == 2 then
		madeUnit(type:spawn(team, x, y, rotation, nil))
	elseif way == 3 then
		madeUnit(type:spawn(team, x, y, rotation))
	elseif way == 4 then
		madeUnit(type:spawn(team, x, y))
	elseif way == 5 then
		madeUnit(type:spawn(x, y))
	elseif way == 6 then
		madeUnit(type:spawn(team, pos))
	elseif way == 7 then
		madeUnit(type:spawn(pos))
	else
		madeUnit(type:spawn(pos, team))
	end
end

-- Runs each case, and fails with the first few that part from Java.
local function each(cases: { any }, run: (case: any) -> ())
	local wrong: { string } = {}
	for _, case in cases do
		units.startLog(case.log)
		run(case)
		local bad = units.endLog(case.log)
		if bad ~= nil then
			table.insert(wrong, `{case.name}: {bad}`)
		end
	end
	assert.equal(#wrong, 0, table.concat(wrong, "\n", 1, math.min(#wrong, 5)))
end

local function named(name: string): any
	return Vars.content:unit(name)
end

-- made holds a case for each type, then the ones in segments, which name three.
local function madeCases(segments: boolean): { any }
	local out = {}
	for _, case in vectors.made do
		if (string.find(case.name, ",", 1, true) ~= nil) == segments then
			table.insert(out, case)
		end
	end
	return out
end

local Segment: any =
	EntityProcess.define({ name = "SegmentUnit", value = { UnitComp, SegmentComp }, classId = 3, serialize = false })
local segmentsMade = 0
function Segment.addChild(self: any, other: any)
	row(CHILD, self.index, if Segment.instanceOf(other) then other.index else -1)
end
local function newSegment(): any
	local u = Segment.new()
	u.index = segmentsMade
	segmentsMade += 1
	return u
end

return {
	["every type makes and spawns Java's units, with Java's controllers"] = function()
		withUnits(function()
			local commands = Vars.content:unitCommands()
			local cases = madeCases(false)
			assert.equal(#cases, 69)
			each(cases, function(case)
				local rand = Rand.new(case.seed)
				local type = named(case.name)
				local flying, playerControllable, usual = type.flying, type.playerControllable, type.defaultCommand
				Mathf.rand:setSeed(case.seed)
				for _ = 1, vectors.createRounds do
					typeRules(rand)
					if rand:randomInt(2) == 0 then
						type.flying = rand:randomInt(1) == 0
					end
					if rand:randomInt(2) == 0 then
						type.playerControllable = rand:randomInt(1) == 0
					end
					if rand:randomInt(2) == 0 then
						type.defaultCommand = if rand:randomInt(3) == 0 then nil else pick(rand, commands)
					end
					makeUnit(rand, type)
					local u = type:create(someTeam(rand))
					controller(type:createController(u), nil)
					type.flying, type.playerControllable, type.defaultCommand = flying, playerControllable, usual
				end
				row(DRAWS, Mathf.rand:nextInt())
			end)
		end)
	end,

	["init gives every type upstream's values"] = function()
		withUnits(function()
			-- the content check (tests/ContentParity.spec.luau), whose "unit" stays pending until the unit classes land
			local mismatches, compared = parity.mismatches({
				block = true,
				bullet = true,
				effect = true,
				item = true,
				liquid = true,
				planet = true,
				sector = true,
				status = true,
				techtree = true,
				unitCommand = true,
				unitStance = true,
				weather = true,
			})
			assert.equal(compared, 70)
			local wrong = {}
			for _, m in mismatches do
				table.insert(wrong, `{m.ref}: {m.why}`)
			end
			-- BuildTurret's own type is its block's to make (the defense lane)
			assert.equal(wrong, { "unit/turret-unit-build-tower: missing" })
		end)
	end,

	["a type in segments spawns them behind it and links them"] = function()
		withUnits(function()
			local all = {}
			for _, case in madeCases(false) do
				if case.name ~= "block" then
					table.insert(all, named(case.name))
				end
			end
			each(madeCases(true), function(case)
				local rand = Rand.new(case.seed)
				local head = all[rand:randomInt(#all - 1) + 1]
				local body = all[rand:randomInt(#all - 1) + 1]
				local tail = all[rand:randomInt(#all - 1) + 1]
				assert.equal(`{head.name},{body.name},{tail.name}`, case.name)
				local headConstructor, bodyConstructor = head.constructor, body.constructor
				local sample, spacing = head.sample, head.segmentSpacing
				typeRules(rand)
				Mathf.rand:setSeed(case.seed)
				segmentsMade = 0
				local segmented = rand:randomInt(4) ~= 0
				if rand:randomInt(4) ~= 0 then
					head.sample = newSegment()
				end
				if segmented then
					head.constructor = newSegment
					body.constructor = newSegment
				end
				head.segmentUnits = rand:randomInt(1, 5)
				head.segmentUnit = if rand:randomInt(1) == 0 then nil else body
				head.segmentEndUnit = if rand:randomInt(1) == 0 then nil else tail
				head.segmentSpacing = rand:random(1, 40)
				for _ = 1, 3 do
					makeUnit(rand, head)
				end
				row(DRAWS, Mathf.rand:nextInt())
				body.constructor = bodyConstructor
				head.constructor = headConstructor
				head.sample, head.segmentSpacing = sample, spacing
				head.segmentUnits, head.segmentUnit, head.segmentEndUnit = 1, nil, nil
			end)
		end)
	end,

	["a unit has Java's stances and commands"] = function()
		withUnits(function()
			local commands, stances = Vars.content:unitCommands(), Vars.content:unitStances()
			each(vectors.told, function(case)
				local rand = Rand.new(case.seed)
				local type = named(case.name)
				local tier, floor, walls = type.mineTier, type.mineFloor, type.mineWalls
				for _ = 1, vectors.stanceRounds do
					typeRules(rand)
					local floors, onWalls, present = {}, {}, Seq.new()
					for _, item in Vars.content:items() do
						if rand:randomInt(2) == 0 then
							floors[item] = true
						end
						if rand:randomInt(2) == 0 then
							onWalls[item] = true
						end
						if rand:randomInt(3) ~= 0 then
							present:add(item)
						end
					end
					Vars.indexer = {
						getAllPresentOres = function(_self: any): any
							return present
						end,
						hasOre = function(_self: any, item: any): boolean
							return floors[item] == true
						end,
						hasWallOre = function(_self: any, item: any): boolean
							return onWalls[item] == true
						end,
					}
					type.mineTier = rand:randomInt(-1, 5)
					type.mineFloor = rand:randomInt(2) ~= 0
					type.mineWalls = rand:randomInt(2) ~= 0
					local u = type:create(someTeam(rand))
					if rand:randomInt(5) ~= 0 then
						u:setController(CommandAI.new())
					end
					if CommandAI.instanceOf(u.controller) then
						local command = rand:randomInt(commands.size + 2)
						u.controller.commandField = if command < commands.size
							then commands:get(command)
							elseif command == commands.size then nil
							else UnitCommand.mineCommand
					end
					local out = Seq.new()
					type:getUnitStances(u, out)
					for _, stance in out do
						row(STANCE, stance.id)
					end
					for _, stance in stances do
						row(STANCE, stance.id, bits(type:allowStance(u, stance)))
					end
					for _, command in commands do
						row(STANCE, command.id, bits(type:allowCommand(u, command)))
					end
				end
				type.mineTier, type.mineFloor, type.mineWalls = tier, floor, walls
			end)
		end)
	end,

	["requirements, dependencies, bans, stats and what logic senses"] = function()
		withUnits(function()
			local function stacks(list: { any }?)
				if list == nil then
					row(REQUIRE, -1)
					return
				end
				for _, s in list do
					row(REQUIRE, s.item.id, s.amount)
				end
				row(REQUIRE, #list)
			end
			typeRules(Rand.new(vectors.seed))
			for _, case in vectors.data do
				local type = named(case.name)
				type:beforeParse()
				type.buildTime = -1
			end
			local scratch = buffer.create(8)
			each(vectors.data, function(case)
				local type = named(case.name)
				local requirements, prev, time = type:getRequirements()
				stacks(requirements)
				row(REQUIRE, if prev == nil then -1 else prev.id, bits(if time == nil then -1 else time))
				stacks((type:getRequirements()))
				stacks(type:getFirstRequirements())
				row(REQUIRE, bits(type:getBuildTime()))
				stacks(type:getTotalRequirements())
				row(REQUIRE, bits(type:getBuildTime()))
				stacks(type:researchRequirements())
				type:getDependencies(function(c: any)
					row(REQUIRE, c:getContentType().ordinal, c.id)
				end)
				for _, access in LAccess.all do
					buffer.writef64(scratch, 0, type:sense(access))
					local hi, lo = buffer.readi32(scratch, 4), buffer.readi32(scratch, 0)
					local value = type:sense(access)
					if value ~= value then
						-- Java's one NaN
						hi, lo = 0x7ff80000, 0
					end
					local object = type:senseObject(access)
					row(SENSE, access.ordinal, hi, lo, bits(object == Senseable.noSensed), bits(object == type.name))
				end
				row(TYPE, bits(type:isBanned()))
				Vars.state.rules.bannedUnits:add(type)
				row(TYPE, bits(type:isBanned()))
				Vars.state.rules.unitWhitelist = true
				row(TYPE, bits(type:isBanned()))
				typeRules(Rand.new(vectors.seed))
				type.stats = Stats.new()
				type:setStats()
				assert.equal(statshape.shape(type.stats), case.stats, `{case.name}'s stats`)
			end)
		end)
	end,

	["path types, payload queries and the entity mapping's checks"] = function()
		withUnits(function()
			local rand = Rand.new(vectors.seed)
			local walker = UnitTypes.dagger
			local function foreign(): number
				return 1
			end
			units.startLog(vectors.path)
			for _ = 1, vectors.paths do
				walker.naval = rand:randomInt(3) == 0
				walker.allowLegStep = rand:randomInt(3) == 0
				walker.flying = rand:randomInt(3) == 0
				walker.hovering = rand:randomInt(3) == 0
				walker.flowfieldPathType = if rand:randomInt(-1, 5) < 2 then -1 else rand:randomInt(5)
				local cost = rand:randomInt(8)
				walker.pathCost = if cost < 4
					then ControlPathfinder.costTypes:get(cost)
					elseif cost == 4 then foreign
					else nil
				walker.pathCostId = 77
				if rand:randomInt(3) == 0 then
					walker:afterPatch()
				else
					walker:initPathType()
				end
				row(
					PATH,
					walker.flowfieldPathType,
					if walker.pathCost == foreign then 9 else ControlPathfinder.costTypes:indexOf(walker.pathCost),
					walker.pathCostId
				)
			end
			assert.equal(units.endLog(vectors.path), nil)
			walker.naval, walker.allowLegStep, walker.flying, walker.hovering = false, false, false, false
			walker:afterPatch()

			units.startLog(vectors.query)
			for _ = 1, vectors.queries do
				local type = if rand:randomInt(1) == 0 then UnitTypes.mega else UnitTypes.dagger
				type.targetable = rand:randomInt(1) == 0
				type.hittable = rand:randomInt(1) == 0
				type.killable = rand:randomInt(1) == 0
				type.vulnerableWithPayloads = rand:randomInt(1) == 0
				local u = type:create(Team.sharded)
				if rand:randomInt(1) == 0 and is(u, "PayloadComp") then
					u:addPayload(UnitPayload.new(UnitTypes.flare:create(Team.sharded)))
				end
				row(QUERY, bits(type:isTargetable(u, Team.crux)), bits(type:isKillable(u)), bits(type:isHittable(u)))
				for _, t in { UnitTypes.mega, UnitTypes.dagger } do
					t.targetable, t.hittable, t.killable = true, true, true
					t.vulnerableWithPayloads = false
				end
			end
			assert.equal(units.endLog(vectors.query), nil)

			units.startLog(vectors.error)
			local constructor = walker.constructor
			local UnitEntity = unitclasses.byName.UnitEntity
			local function listedAs(name: string, id: number): any
				local class = EntityProcess.define({ name = name, value = { UnitComp }, classId = id })
				unitclasses.listed(201, UnitEntity.new)
				return class.new()
			end
			for i = 0, 3 do
				walker.constructor = if i == 0 then nil else constructor
				local example = if i == 1
					then listedAs("UnlistedUnit", 200)
					elseif i == 2 then listedAs("MislistedUnit", 201)
					else UnitEntity.new()
				local ok, err = pcall(walker.checkEntityMapping, walker, example)
				if ok then
					row(EVENT, 0)
				else
					local message = string.match(tostring(err), "IllegalArgumentException.*") or tostring(err)
					row(EVENT, #message, signed(hash(message)))
				end
			end
			unitclasses.listed(201, nil)
			walker.constructor = constructor
			assert.equal(units.endLog(vectors.error), nil)
		end)
	end,

	["init over types of random fields"] = function()
		withUnits(function()
			local all = {}
			for _, case in vectors.data do
				table.insert(all, named(case.name))
			end
			local commands, stances = Vars.content:unitCommands(), Vars.content:unitStances()
			each(vectors.init, function(case)
				local rand = Rand.new(case.seed)
				local function setting(usual: number, from: number, to: number): number
					return if rand:randomInt(1) == 0 then usual else rand:random(from, to)
				end
				local type = UnitType.new(case.name)
				row(TYPE, type.constructor():classId())
				local prov = mapping.map(case.unit)
				type.constructor = prov
				type.flying = rand:randomInt(1) == 0
				type.hovering = rand:randomInt(3) == 0
				type.allowLegStep = rand:randomInt(3) == 0
				type.naval = rand:randomInt(5) == 0
				type.canBoost = rand:randomInt(2) == 0
				type.lowAltitude = rand:randomInt(1) == 0
				type.allowedInPayloads = rand:randomInt(2) ~= 0
				type.forceMultiTarget = rand:randomInt(3) == 0
				type.buildSpeed = setting(-1, 0, 3)
				type.mineTier = rand:randomInt(-1, 3)
				type.shadowElevation = setting(-1, 0, 1)
				type.hitSize = rand:random(1, 60)
				type.lightRadius = setting(-1, 0, 200)
				type.flyingLayer = setting(-1, 0, 200)
				type.clipSize = setting(-1, 0, 300)
				type.itemCapacity = if rand:randomInt(1) == 0 then -1 else rand:randomInt(100)
				type.range = setting(-1, 0, 300)
				type.maxRange = setting(-1, 0, 300)
				type.mineRange = rand:random(300)
				type.fogRadius = setting(-1, 0, 90)
				type.mechStride = setting(-1, 0, 20)
				type.segmentSpacing = setting(-1, 0, 30)
				type.aimDst = setting(-1, 0, 30)
				type.stepShake = setting(-1, 0, 3)
				type.engineSize = setting(2.5, -1, 6)
				type.engineOffset = rand:random(20)
				type.mineBeamOffset = setting(-math.huge, 0, 9)
				type.databaseTag = if rand:randomInt(2) == 0 then "" else nil
				if rand:randomInt(2) == 0 then
					for _ = 1, rand:randomInt(1, 3) do
						type.commands:add(pick(rand, commands))
					end
				end
				if rand:randomInt(2) == 0 then
					type.defaultCommand = pick(rand, commands)
				end
				if rand:randomInt(2) == 0 then
					for _ = 1, rand:randomInt(1, 3) do
						type.stances:add(pick(rand, stances))
					end
				end
				for _ = 1, rand:randomInt(3) do
					local from = all[rand:randomInt(#all - 1) + 1]
					if from.weapons:isEmpty() then
						continue
					end
					local w = pick(rand, from.weapons):copy()
					w.mirror = rand:randomInt(1) == 0
					w.useAttackRange = rand:randomInt(3) ~= 0
					w.recoilTime = setting(-1, 1, 60)
					type.weapons:add(w)
				end

				type:init()
				type:postInit()

				row(
					TYPE,
					bits(type.naval),
					bits(type.allowLegStep),
					bits(type.canDrown),
					bits(type.emitWalkSound),
					bits(type.omniMovement),
					bits(type.canHeal),
					bits(type.canAttack),
					bits(type.singleTarget),
					bits(type.mechStepParticles)
				)
				row(
					TYPE,
					type.immunities.size,
					bits(type.immunities:contains(StatusEffects.wet)),
					type.flowfieldPathType,
					ControlPathfinder.costTypes:indexOf(type.pathCost),
					type.pathCostId,
					type.envEnabled,
					type.itemCapacity
				)
				row(
					TYPE,
					bits(type.shadowElevation),
					bits(type.lightRadius),
					bits(type.flyingLayer),
					bits(type.clipSize),
					bits(type.range),
					bits(type.maxRange),
					bits(type.fogRadius),
					bits(type.mechStride),
					bits(type.segmentSpacing),
					bits(type.aimDst),
					bits(type.stepShake),
					bits(type.mineBeamOffset),
					bits(type.dpsEstimate)
				)
				row(
					TYPE,
					type.engines.size,
					type.commands.size,
					type.stances.size,
					type.weapons.size,
					if type.defaultCommand == nil then -1 else type.defaultCommand.id
				)
				for _, c in type.commands do
					row(TYPE, c.id)
				end
				for _, s in type.stances do
					row(TYPE, s.id)
				end
				for _, w in type.weapons do
					row(TYPE, bits(w.reload), bits(w.recoilTime), w.otherSide, bits(w.x), bits(w.mirror))
				end
				row(
					TYPE,
					type.sample:classId(),
					bits(type.sample.type == UnitTypes.alpha),
					bits(mapping.map(case.name) == prov),
					if type.databaseTag == "unit-air" then 1 elseif type.databaseTag == "unit-naval" then 2 else 3,
					bits(type.treadEffect ~= nil)
				)
			end)
		end)
	end,
}
