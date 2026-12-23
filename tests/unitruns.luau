--!strict
-- Rodustry: original file (GPL-3.0).
-- Whole units at work: every unit type of the base game that can join it, on a map with ponds, walls, ore and both
-- teams' buildings, moved, hurt, healed, drowned, boosted, loaded, given ore to mine and plans to build, and killed at
-- random, held to Java's run bit for bit (tools/extract/VectorsEntities.java, units). Each tick logs the unit's state,
-- its legs and payloads; each death, pickup, drop and finished block is logged as it happens, and the map and the
-- random source at the end. The file mirrors the Java methods of the same names, one draw for one.

local assert = require("./assert")
local drawn = require("./drawn")
local entities = require("./entities")
local latest = require("./latest")
local units = require("./units")
local longhex = require("./longhex")
local AIController = require("../src/core/entities/units/AIController")
local Blocks = require("../src/core/content/Blocks")
local AssemblerAI = require("../src/core/ai/types/AssemblerAI")
local ByteArrayInputStream = require("../src/core/java/ByteArrayInputStream")
local ByteArrayOutputStream = require("../src/core/java/ByteArrayOutputStream")
local CommandAI = require("../src/core/ai/types/CommandAI")
local DataInputStream = require("../src/core/java/DataInputStream")
local DataOutputStream = require("../src/core/java/DataOutputStream")
local EntityMapping = require("../src/core/gen/EntityMapping")
local GroundAI = require("../src/core/ai/types/GroundAI")
local LogicAI = require("../src/core/ai/types/LogicAI")
local Obj = require("../src/core/java/Obj")
local Reads = require("../src/core/arc/util/io/Reads")
local TypeIO = require("../src/core/io/TypeIO")
local Writes = require("../src/core/arc/util/io/Writes")
local BuildPayload = require("../src/core/world/blocks/payloads/BuildPayload")
local BuildPlan = require("../src/core/entities/units/BuildPlan")
local Call = require("../src/core/gen/Call")
local ConstructBlock = require("../src/core/world/blocks/ConstructBlock")
local Color = require("../src/core/arc/graphics/Color")
local Core = require("../src/core/arc/Core")
local Build = require("../src/core/world/Build")
local Draw = require("../src/core/arc/graphics/g2d/Draw")
local Fonts = require("../src/core/ui/Fonts")
local gamefonts = require("./gamefonts")
local Icon = require("../src/core/gen/Icon")
local LegDestroyData = require("../src/core/entities/LegDestroyData")
local MockGraphics = require("../src/core/arc/mock/MockGraphics")
local Point2 = require("../src/core/arc/math/geom/Point2")
local Renderer = require("../src/core/core/Renderer")
local Scl = require("../src/core/arc/scene/ui/layout/Scl")
local Settings = require("../src/core/arc/Settings")
local Sounds = require("../src/core/gen/Sounds")
local TextureRegionDrawable = require("../src/core/arc/scene/style/TextureRegionDrawable")
local Decal = require("../src/core/entities/Decal")
local Effect = require("../src/core/entities/Effect")
local EmptyDataAbility = require("../src/core/entities/abilities/EmptyDataAbility")
local EntityGroup = require("../src/core/entities/EntityGroup")
local Env = require("../src/core/world/meta/Env")
local Events = require("../src/core/arc/Events")
local EventType = require("../src/core/game/EventType")
local Fire = require("../src/core/entities/Fire")
local GameState = require("../src/core/core/GameState")
local Groups = require("../src/core/gen/Groups")
local Items = require("../src/core/content/Items")
local ItemStack = require("../src/core/type/ItemStack")
local LaunchCore = require("../src/core/entities/LaunchCore")
local TextureRegion = require("../src/core/arc/graphics/g2d/TextureRegion")
local LAccess = require("../src/core/logic/LAccess")
local Mathf = require("../src/core/arc/math/Mathf")
local MockApplication = require("../src/core/arc/mock/MockApplication")
local NetConnection = require("../src/core/net/NetConnection")
local Num = require("../src/core/java/Num")
local Player = require("../src/core/entities/Player")
local Pools = require("../src/core/arc/util/pooling/Pools")
local Puddle = require("../src/core/entities/Puddle")
local Rand = require("../src/core/arc/math/Rand")
local Rules = require("../src/core/game/Rules")
local Seq = require("../src/core/arc/struct/Seq")
local SpawnGroup = require("../src/core/game/SpawnGroup")
local StatusEffects = require("../src/core/content/StatusEffects")
local Team = require("../src/core/game/Team")
local Time = require("../src/core/arc/util/Time")
local Tmp = require("../src/core/arc/util/Tmp")
local Units = require("../src/core/entities/Units")
local UnitPayload = require("../src/core/world/blocks/payloads/UnitPayload")
local UnitTypes = require("../src/core/content/UnitTypes")
local Vars = require("../src/core/Vars")
local Vec2 = require("../src/core/arc/math/geom/Vec2")
local WorldLabel = require("../src/core/entities/WorldLabel")

local row = units.row
local f32 = Num.f32

local SEED = 20261223
local MAP, TICKS = 50, 260
-- What a row is: its first value.
local OP, UNIT, COMP, LEG, EVENT, ASK, SENSE, TILE, END = 1, 2, 3, 4, 5, 6, 7, 8, 9

local SENSORS = {
	"totalItems",
	"itemCapacity",
	"rotation",
	"health",
	"shield",
	"maxHealth",
	"flying",
	"x",
	"y",
	"velocityX",
	"velocityY",
	"dead",
	"team",
	"shooting",
	"boosting",
	"range",
	"shootX",
	"shootY",
	"mining",
	"mineX",
	"mineY",
	"buildX",
	"buildY",
	"armor",
	"flag",
	"speed",
	"controlled",
	"payloadCount",
	"totalPayload",
	"payloadCapacity",
	"size",
	"selectedRotation",
	"cameraX",
	"ammo",
	"heat",
}

-- A float's bits: every NaN as Java's one.
local function bits(v: any): number
	return if v ~= v then 0x7fc00000 else units.bits(v)
end

local vectors: { any } = entities.vectors("units")

local function idOf(of: any): number
	return if of == nil then -1 else of.id
end

local function posOf(tile: any): number
	return if tile == nil then -1 else tile:pos()
end

local function makeMap(rand: any)
	Groups.clear()
	Vars.initWorld()
	Vars.state.rules = Rules.new()
	Time.clear()
	local B = Blocks :: any
	Vars.world:loadGenerator(MAP, MAP, function(tiles: any)
		tiles:fill()
		for _, tile in tiles do
			tile:setFloor(B.stone:asFloor())
		end
		local floors = {
			B.deepwater,
			B.deepwater,
			B.water,
			B.sandWater,
			B.tar,
			B.slag,
			B.ice,
			B.sand,
			B.deepTaintedWater,
		}
		local world = Vars.world
		for i = 0, 26 do
			local floor = floors[i % #floors + 1]
			local cx = rand:randomInt(MAP - 1)
			local cy = rand:randomInt(MAP - 1)
			local r = rand:randomInt(2, 5)
			for x = cx - r, cx + r do
				for y = cy - r, cy + r do
					local tile = world:tile(x, y)
					if tile ~= nil and (x - cx) * (x - cx) + (y - cy) * (y - cy) <= r * r then
						tile:setFloor(floor:asFloor())
					end
				end
			end
		end
		local function anywhere(): any
			local x = rand:randomInt(MAP - 1)
			return world:tile(x, rand:randomInt(MAP - 1))
		end
		local overlays = { B.oreCopper, B.oreLead, B.oreTitanium, B.oreCoal }
		for i = 0, 259 do
			local tile = anywhere()
			if not tile:floor().isLiquid then
				tile:setOverlay(overlays[i % #overlays + 1])
			end
		end
		world:tile(3, MAP - 4):setOverlay(B.spawn)
		local walls = { B.stoneWall, B.stoneWall, B.boulder, B.sandWall }
		for i = 0, 199 do
			anywhere():setBlock(walls[i % #walls + 1])
		end
		world:tile(12, 12):setBlock(B.coreShard, Team.sharded, 0)
		world:tile(37, 36):setBlock(B.coreShard, Team.crux, 0)
		local built = { B.titaniumWallLarge, B.copperWall, B.thoriumWall, B.copperWallLarge, B.titaniumWall }
		for i = 0, 89 do
			local tx = rand:randomInt(1, MAP - 3)
			local tile = world:tile(tx, rand:randomInt(1, MAP - 3))
			local block = built[i % 5 + 1]
			local team = Team.get(rand:randomInt(1, 2))
			local free = true
			for x = 0, block.size - 1 do
				for y = 0, block.size - 1 do
					free = free and tile:nearby(x, y).build == nil
				end
			end
			if free then
				tile:setBlock(block, team, 0)
			end
		end
	end)
	for _, team in { Team.sharded, Team.crux } do
		for _, item in Vars.content:items() do
			team:core().items:set(item, 500)
		end
	end
	Vars.state:set(GameState.State.playing)
end

-- An AI that leaves its unit to the run. Carriers take only units that have one.
local IdleAI: any = setmetatable({}, AIController)
IdleAI.__index = IdleAI
function IdleAI.updateUnit(_self: any) end

-- Takes a unit's AI away, and the weapons that shoot by themselves or at death: bullets have vectors of their own.
local function tame(u: any)
	if not AIController.isA(u.controller, IdleAI) then
		local ai: any = setmetatable({}, IdleAI)
		AIController.construct(ai)
		u:setController(ai)
	end
	local kept = {}
	for _, m in u.mounts do
		if m.weapon.controllable and not m.weapon.alwaysShooting and not m.weapon.shootOnDeath then
			table.insert(kept, m)
		end
	end
	if #kept ~= #u.mounts then
		u.mounts = kept
	end
end

local function make(type_: any, team: any, x: number, y: number, rand: any): any
	local u = type_:create(team)
	tame(u)
	u:set(x, y)
	u.rotation = rand:random(360)
	if u.components.BuildingTetherComp or u.components.TargetDummyComp then
		u.building = team:core()
	end
	u:add()
	return u
end

local function flags(...: any): ...number
	local out = { ... }
	for i, v in out do
		out[i] = if v then 1 else 0
	end
	return table.unpack(out)
end

local function logUnit(u: any)
	local b = bits
	row(
		UNIT,
		u.id,
		u.type.id,
		b(u.x),
		b(u.y),
		b(u.rotation),
		b(u.vel.x),
		b(u.vel.y),
		b(u.health),
		b(u.shield),
		b(u.elevation),
		b(u.drownTime),
		b(u.drag),
		b(u.hitTime),
		b(u.healTime),
		b(u.speedMultiplier),
		b(u.healthMultiplier),
		b(u.armor),
		u.stack.item.id,
		u.stack.amount,
		b(u.splashTimer),
		b(u.mineTimer),
		posOf(u.mineTile),
		u.plans.size,
		b(u.buildAlpha),
		b(u.dead),
		u:statusBits():length(),
		u.team.id,
		b(u.isShooting),
		b(u.deltaX),
		b(u.deltaY),
		b(u.shieldAlpha),
		b(u.disarmed)
	)
	local has = u.components
	if has.MechComp then
		row(COMP, 0, b(u.baseRotation), b(u.walkTime), b(u.walkExtension))
	end
	if has.LegsComp then
		row(
			COMP,
			1,
			b(u.baseRotation),
			b(u.totalLength),
			b(u.moveSpace),
			b(u.curMoveOffset.x),
			b(u.curMoveOffset.y),
			b(u.lastDeepFloor == nil)
		)
		for _, leg in u.legs do
			row(
				LEG,
				b(leg.joint.x),
				b(leg.joint.y),
				b(leg.base.x),
				b(leg.base.y),
				leg.group,
				b(leg.moving),
				b(leg.stage)
			)
		end
	end
	if has.TankComp then
		row(COMP, 2, b(u.treadTime), b(u.walked), b(u.lastDeepFloor == nil))
	end
	if has.CrawlComp then
		row(COMP, 3, b(u.segmentRot), b(u.crawlTime), b(u.lastCrawlSlowdown), b(u.lastDeepFloor == nil))
	end
	if has.TimedKillComp then
		row(COMP, 4, b(u.time), b(u.lifetime))
	end
	if has.PayloadComp then
		row(COMP, 5, u.payloads.size, b(u:payloadUsed()))
		for _, pay in u.payloads do
			local held = if UnitPayload.instanceOf(pay) then pay.unit else pay.build
			row(COMP, 6, b(pay:x()), b(pay:y()), b(pay:rotation()), b(pay:size()), b(held.health))
		end
	end
	if u.plans.size > 0 then
		local plan = u.plans:first()
		row(COMP, 7, plan.x, plan.y, b(plan.breaking), b(plan.progress), b(plan.stuck), b(plan.initialized))
	end
end

local function ask(u: any, rand: any)
	local b = bits
	local on = u:tileOn()
	local values = {
		b(u:speed()),
		b(u:floorSpeedMultiplier()),
		b(u:canDrown()),
		b(u:canShoot()),
		b(u:isFlying()),
		b(u:isGrounded()),
		b(u:physicSize()),
		b(if u:isBuilding() then -1 else u:clipSize()),
		b(u:prefRotation()),
		b(u:bounds()),
		u:collisionLayer(),
		b(u:solidity() == nil),
		b(u:canPassOn()),
		b(u:canLand()),
		b(u:range()),
	}
	for _, v in
		{
			flags(u:moving(), u:isAI(), u:isCommandable(), u:allowCommand()),
		}
	do
		table.insert(values, v)
	end
	table.insert(values, u:count())
	table.insert(values, u:cap())
	for _, v in
		{
			flags(
				u:isValid(),
				u:killable(),
				u:hittable(),
				u:targetable(Team.crux),
				u:playerControllable(),
				u:isMissile(),
				u:hasWeapons(),
				u:isEnemy()
			),
		}
	do
		table.insert(values, v)
	end
	table.insert(values, u:itemCapacity())
	for _, v in
		{
			flags(u:canMine(), u:offloadImmediately(), u:mining(), u:canBuild(), u:activelyBuilding(), u:isBuilding()),
		}
	do
		table.insert(values, v)
	end
	table.insert(values, u:floorOn().id)
	table.insert(values, posOf(on))
	table.insert(values, b(u:onSolid()))
	local px = rand:randomInt(MAP)
	table.insert(values, b(u:isPathImpassable(px, rand:randomInt(MAP))))
	table.insert(values, b(u:damaged()))
	table.insert(values, b(u:healthf()))
	table.insert(values, b(u:canMine((Items :: any).titanium)))
	table.insert(values, idOf(u:drownFloor()))
	table.insert(values, posOf(u:closestCore()))
	table.insert(values, posOf(u:closestEnemyCore()))
	table.insert(values, b(u:checkTarget(true, false)))
	table.insert(values, b(u:checkTarget(false, true)))
	table.insert(values, b(u:ammof()))
	row(ASK, table.unpack(values))

	for _ = 1, 4 do
		local sensor = (LAccess :: any)[SENSORS[rand:randomInt(#SENSORS - 1) + 1]]
		row(SENSE, sensor.ordinal, b(f32(u:sense(sensor))))
	end
	local item = Vars.content:item(rand:randomInt(6))
	row(
		SENSE,
		b(f32(u:senseContent(item))),
		b(f32(u:senseContent((StatusEffects :: any).wet))),
		b(f32(u:senseContent((UnitTypes :: any).dagger))),
		b(f32(u:senseContent((Blocks :: any).copperWall))),
		b(u:senseObject(LAccess.type) == u.type),
		b(u:senseObject(LAccess.firstItem) == nil),
		b(u:senseObject(LAccess.payloadType) == nil)
	)
end

local STATUSES =
	{ "wet", "burning", "freezing", "overdrive", "slow", "electrified", "boss", "tarred", "disarmed", "unmoving" }
local PLANS = { "copperWall", "titaniumWall", "copperWallLarge", "thoriumWall" }

local function someStatus(rand: any): any
	return (StatusEffects :: any)[STATUSES[rand:randomInt(#STATUSES - 1) + 1]]
end

local function spot(rand: any): number
	return rand:randomInt(MAP * 8)
end

-- What is done to a unit on each job, by act()'s numbers: any of them, building, mining and carrying.
local JOBS = {
	{},
	{ 13, 13, 13, 14, 15, 16, 0 },
	{ 11, 11, 31, 31, 10, 0 },
	{ 17, 17, 18, 18, 19, 19, 20, 0, 23 },
}

-- What act() does, by the number it draws.
local acts: { [number]: (u: any, rand: any) -> () } = {}
acts[0] = function(u, rand)
	local x = rand:range(400)
	u:impulse(x, rand:range(400))
end
acts[1] = function(u, rand)
	u:damage(rand:random(f32(u.maxHealth * f32(0.4))))
end
acts[2] = function(u, rand)
	u:damagePierce(rand:random(f32(u.maxHealth * f32(0.2))))
end
acts[3] = function(u, rand)
	u:heal(rand:random(f32(u.maxHealth * 0.5)))
end
acts[4] = function(u, rand)
	u:healFract(rand:random(f32(0.3)))
end
acts[5] = function(u, rand)
	u:damageContinuous(rand:random(20))
end
acts[6] = function(u, rand)
	local status = someStatus(rand)
	u:apply(status, rand:random(200))
end
acts[7] = acts[6]
acts[8] = function(u, rand)
	u:unapply(someStatus(rand))
end
acts[9] = function(u, rand)
	local item = Vars.content:item(rand:randomInt(3))
	if u:acceptsItem(item) then
		u:addItem(item, math.min(rand:randomInt(1, 20), u:maxAccepted(item)))
	end
end
acts[10] = function(u)
	u:clearItem()
end
acts[11] = function(u, rand)
	local tx, ty = u:tileX(), u:tileY()
	local best: any = nil
	for _ = 1, 40 do
		if best ~= nil then
			break
		end
		local x = tx + rand:randomInt(-7, 7)
		local tile = Vars.world:tile(x, ty + rand:randomInt(-7, 7))
		if tile ~= nil and u:validMine(tile) then
			best = tile
		end
	end
	u.mineTile = best
	row(TILE, posOf(best))
end
acts[12] = acts[11]
acts[13] = function(u, rand)
	local bx = u:tileX() + rand:randomInt(-6, 6)
	local by = u:tileY() + rand:randomInt(-6, 6)
	local tile = Vars.world:tile(bx, by)
	local plan: any
	if rand:randomInt(2) == 0 and tile ~= nil and tile.build ~= nil then
		plan = BuildPlan.new(tile.build:tileX(), tile.build:tileY())
	else
		local rotation = rand:randomInt(3)
		plan = BuildPlan.new(bx, by, rotation, (Blocks :: any)[PLANS[rand:randomInt(3) + 1]])
	end
	u:addBuild(plan, rand:randomInt(1) == 0)
	row(TILE, plan.x, plan.y, bits(plan.breaking))
end
acts[14], acts[15] = acts[13], acts[13]
acts[16] = function(u, rand)
	if rand:randomInt(3) == 0 then
		u:clearBuilding()
	else
		u.updateBuilding = not u.updateBuilding
	end
end
acts[17] = function(u)
	if u.components.PayloadComp then
		local target = Units.closest(u.team, u.x, u.y, 60, function(o: any): boolean
			return o ~= u and u:canPickup(o)
		end)
		row(TILE, idOf(target))
		if target ~= nil then
			Call.pickedUnitPayload(u, target)
		end
	end
end
acts[18] = function(u, rand)
	if u.components.PayloadComp then
		local near: any = nil
		for _ = 1, 40 do
			if near ~= nil then
				break
			end
			local x = u:tileX() + rand:randomInt(-5, 5)
			local build = Vars.world:build(x, u:tileY() + rand:randomInt(-5, 5))
			if build ~= nil and u:canPickup(build) then
				near = build
			end
		end
		row(TILE, posOf(near))
		if near ~= nil then
			Call.pickedBuildPayload(u, near, true)
		end
	end
end
acts[19] = function(u, rand)
	if u.components.PayloadComp then
		row(TILE, bits(u:canDropPayload()))
		if rand:randomInt(1) == 0 then
			row(TILE, bits(u:dropLastPayload()))
		else
			local x = f32(u.x + rand:range(20))
			Call.payloadDropped(u, x, f32(u.y + rand:range(20)))
		end
	end
end
acts[20] = acts[19]
acts[21] = function(u, rand)
	local x = spot(rand)
	u:set(x, spot(rand))
end
acts[22] = acts[21]
acts[23] = function(u, rand)
	u.elevation = rand:random(1)
end
acts[24] = function(u, rand)
	u.shield = rand:random(60)
end
acts[25] = function(u, rand)
	u:setProp(LAccess.health, rand:random(u.maxHealth) + 0.3)
end
acts[26] = function(u, rand)
	u:setProp(LAccess.velocityX, rand:range(20))
	u:setProp(LAccess.speed, rand:random(2))
	u:setProp(LAccess.armor, rand:random(9))
end
acts[27] = function(u, rand)
	u:setPropContent((Items :: any).lead, rand:random(30))
	u:setPropContent((StatusEffects :: any).wet, rand:random(3))
	u:setProp(LAccess.flag, 1.5)
end
acts[28] = function(u, rand)
	if rand:randomInt(2) == 0 then
		u:kill()
	end
end
acts[29] = function(u, rand)
	local x = if rand:randomInt(1) == 0 then -rand:random(400) else f32(MAP * 8 + rand:random(400))
	u:set(x, spot(rand))
end
acts[31] = function(u, rand)
	local item = u:getMineResult(u.mineTile)
	if item ~= nil and u:acceptsItem(item) then
		u:addItem(item, rand:randomInt(1, u:maxAccepted(item)))
	end
end
acts[30] = function(u)
	local other = if u.team == Team.sharded then Team.crux else Team.sharded
	u:setProp(LAccess.team, other.id)
	if u.components.BuildingTetherComp or u.components.TargetDummyComp then
		u.building = other:core()
	end
end

local function steer(u: any, mode: number, vec: any, angle: number)
	if mode == 0 then
		u:moveAt(vec)
	elseif mode == 1 or mode == 2 then
		u:movePref(vec)
	elseif mode == 3 then
		u:approach(vec)
	elseif mode == 4 then
		u:rotateMove(vec)
		u:updateBoosting(true)
	elseif mode == 5 then
		u:movePref(vec)
		u:lookAt(angle)
		u:updateBoosting(false)
	elseif mode == 6 then
		u:moveAt(vec, f32(0.2))
		u:lookAt(f32(vec.x * 1000), f32(vec.y * 1000))
	end
end

-- The next ID is 5000: past the greatest one the counter starts over.
local function startIds()
	EntityGroup.checkNextId(2147483647 - 3)
	EntityGroup.nextId()
	EntityGroup.checkNextId(4999)
end

local function unitCase(case: any): string?
	local type_ = Vars.content:unit(case.unit)
	local delta, job = units.float(case.delta), case.job
	local rand = Rand.new(case.seed)
	units.startLog(case.log)
	Mathf.rand:setSeed(case.seed)
	Time.clear()
	Time.time = 0
	-- PayloadComp.canDropPayload reads what this was last used for
	Tmp.v1:setZero()
	Time.setDeltaProvider(function(): number
		return delta
	end)
	Groups.unit:each(function(u: any)
		u:remove()
	end)
	Groups.unit:clear()
	startIds()
	local rules = Rules.new()
	Vars.state.rules = rules
	rules.unitCap = 1000
	rules.waves = rand:randomInt(1) == 0
	rules.infiniteResources = rand:randomInt(4) == 0
	rules.unitPayloadsExplode = rand:randomInt(2) == 0
	rules.unitCrashDamageMultiplier = rand:random(1)
	rules.teams:get(Team.sharded).unitDamageMultiplier = 1.5
	rules.dragMultiplier = if rand:randomInt(3) == 0 then 0.5 else 1
	rules.dropZoneRadius = 80
	rules.enemyCoreBuildRadius = 60
	if rand:randomInt(4) == 0 then
		rules.limitMapArea = true
		rules.limitX, rules.limitY, rules.limitWidth, rules.limitHeight = 3, 4, 40, 38
	end

	local u: any = nil
	local mode, left = 0, 0
	local vec = Vec2.new()
	local angle = 0
	for at = 0, TICKS - 1 do
		Time.update()
		for _, o in Groups.unit do
			tame(o)
		end
		if u == nil or not u:isAdded() then
			if at > TICKS - 40 then
				break
			end
			local team = Team.get(rand:randomInt(1, 2))
			if job == 0 then
				local x = spot(rand)
				u = make(type_, team, x, spot(rand), rand)
			else
				local core = team:core()
				local x = f32(core.x + rand:range(60))
				u = make(type_, team, x, f32(core.y + rand:range(60)), rand)
			end
			for _ = 1, if job == 3 then 7 else 3 do
				local kind = if rand:randomInt(1) == 0 then "dagger" else "flare"
				local side = if rand:randomInt(3) == 0 then Team.crux else team
				local nx = f32(u.x + rand:range(40))
				logUnit(make((UnitTypes :: any)[kind], side, nx, f32(u.y + rand:range(40)), rand))
			end
			ask(u, rand)
			left = 0
		end
		left -= 1
		if left < 0 then
			if job == 0 then
				mode = rand:randomInt(7)
			else
				mode = if rand:randomInt(1) == 0 then 7 else rand:randomInt(3)
			end
			left = rand:randomInt(5, 40)
			local towards = rand:random(360)
			vec:trns(towards, if rand:randomInt(1) == 0 then u:speed() else rand:random(4))
			angle = rand:random(360)
			row(OP, 100 + mode)
		end
		if not u.dead then
			steer(u, mode, vec, angle)
		end
		if rand:randomInt(if job == 0 then 5 else 12) == 0 and not u.dead then
			local op = if job == 0 then rand:randomInt(30) else JOBS[job + 1][rand:randomInt(#JOBS[job + 1] - 1) + 1]
			row(OP, op)
			acts[op](u, rand)
		end
		Groups.unit:updatePhysics()
		Vars.state.teams:updateTeamStats()
		Vars.asyncCore:begin()
		Groups.unit:update()
		Vars.asyncCore:end_()
		if at % 16 == 0 then
			ask(u, rand)
		end
		logUnit(u)
		if at % 20 == 0 then
			for _, o in Groups.unit do
				if o ~= u then
					logUnit(o)
				end
			end
		end
	end
	for _, tile in Vars.world.tiles do
		local build = tile.build
		if build ~= nil and tile:isCenter() then
			row(TILE, tile:pos(), tile:block().id, build.team.id, bits(build.health), build.rotation)
		end
	end
	for _, team in { Team.sharded, Team.crux } do
		for _, item in Vars.content:items() do
			row(TILE, team:core().items:get(item))
		end
	end
	local _, low0 = Mathf.rand:getState(0)
	local _, low1 = Mathf.rand:getState(1)
	row(END, Groups.unit:size(), Groups.all:size(), Num.int32(low0), Num.int32(low1))
	return units.endLog(case.log)
end

-- Runs the cases from..to of one map: maps change as the cases go, so a map's ten cases go together.
-- Runs a test as a headless server with its own game, whose events are logged, and puts back what it changed.
local content: any = nil
local function play(test: () -> ())
	-- A reused entity takes its ID as it is freed, so what earlier specs freed would shift the IDs.
	Pools.get(Fire, Fire.new):clear()
	Pools.get(Puddle, Puddle.new):clear()
	local headless, app, player = Vars.headless, Core.app, Vars.player
	Vars.headless = true
	local played = ConstructBlock.lastPlayed
	ConstructBlock.lastPlayed = math.huge -- no build sound is due
	Vars.init()
	if content == nil or not latest(content.content) then
		Vars.content:createBaseContent()
		Vars.content:init()
		content = { content = Vars.content, logicVars = Vars.logicVars }
	end
	Vars.content, Vars.logicVars = content.content, content.logicVars
	local E = EventType :: any
	local drop = Events.collect(function()
		Events.on(E.UnitDestroyEvent, function(e: any)
			row(EVENT, 0, e.unit.id)
		end)
		Events.on(E.UnitDrownEvent, function(e: any)
			row(EVENT, 1, e.unit.id)
		end)
		Events.on(E.PickupEvent, function(e: any)
			row(EVENT, 2, e.carrier.id, idOf(e.unit), if e.build == nil then -1 else e.build.block.id)
		end)
		Events.on(E.PayloadDropEvent, function(e: any)
			row(EVENT, 3, e.carrier.id, idOf(e.unit), posOf(e.build))
		end)
		Events.on(E.BlockBuildEndEvent, function(e: any)
			row(EVENT, 4, e.tile:pos(), bits(e.breaking), e.tile:block().id)
		end)
		Events.on(E.UnitChangeEvent, function(e: any)
			row(EVENT, 6, e.player.id, idOf(e.unit))
		end)
		Events.on(E.BuildSelectEvent, function(e: any)
			row(EVENT, 5, e.tile:pos(), bits(e.breaking))
		end)
	end)
	local ok, err = pcall(test)
	drop()
	Time.setDeltaProvider(function(): number
		return 1
	end)
	Time.clear()
	Time.delta = 1
	Groups.clear()
	Vars.init()
	Vars.headless, Core.app, Vars.player = headless, app, player
	ConstructBlock.lastPlayed = played
	if not ok then
		error(err, 0)
	end
end

local function runMap(map: number)
	play(function()
		makeMap(Rand.new(SEED + 1000 + map))
		for i = map * 10 + 1, math.min(map * 10 + 10, #vectors) do
			local case = vectors[i]
			local fine, bad = pcall(unitCase, case)
			if not fine or bad ~= nil then
				error(`{case.unit} ({case.class}), job {case.job}: {bad}`, 0)
			end
		end
	end)
end

local unitruns = {}

-- What wave groups make, under caps and in environments that kill it, as VectorsEntities.waves does.
function unitruns.waves()
	local want = entities.vectors("waves")
	play(function()
		makeMap(Rand.new(SEED + 6000))
		local rand = Rand.new(SEED + 6001)
		Mathf.rand:setSeed(SEED + 6002)
		units.startLog(want)
		local posted: { () -> () } = {}
		local app: any = MockApplication.new()
		function app.post(_: any, runnable: () -> ())
			table.insert(posted, runnable)
		end
		Core.app = app
		local types, carriers = {}, {}
		for _, type_ in Vars.content:units() do
			local has = type_.constructor().components
			if not (has.BlockUnitComp or has.BuildingTetherComp or has.TargetDummyComp) then
				table.insert(types, type_)
			end
			if has.PayloadComp and not has.BuildingTetherComp then
				table.insert(carriers, type_)
			end
		end
		local function some(of: { any }): any
			return of[rand:randomInt(#of - 1) + 1]
		end
		local function logTeams()
			row(
				SENSE,
				#posted,
				Groups.unit:size(),
				(Team.sharded:data() :: any).unitCount,
				(Team.crux:data() :: any).unitCount
			)
		end
		local envs = { 1 + 8 + 32 + 64 + 128, 1 + 16, 2, 4 + 8 }
		Time.clear()
		Time.time = 0
		Time.setDeltaProvider(function(): number
			return 1
		end)
		for _ = 1, 40 do
			Groups.unit:each(function(u: any)
				u:remove()
			end)
			Groups.unit:clear()
			startIds()
			Tmp.v1:setZero()
			local rules = Rules.new()
			Vars.state.rules = rules
			rules.unitCap = rand:randomInt(0, 3)
			rules.unitCapVariable = false
			rules.enemyCoreBuildRadius = 60
			rules.env = envs[if rand:randomInt(5) < 4 then 1 else rand:randomInt(1, 3) + 1]
			for _ = 1, 3 do
				local carries = rand:randomInt(2) == 0
				local group = SpawnGroup.new(some(if carries then carriers else types))
				group.shields = rand:randomInt(3) * 10
				group.shieldScaling = rand:random(5)
				if rand:randomInt(2) == 0 then
					group.effect = someStatus(rand)
				end
				if rand:randomInt(2) == 0 then
					local item = Vars.content:item(rand:randomInt(5))
					group.items = ItemStack.new(item, rand:randomInt(1, 40))
				end
				if rand:randomInt(1) == 0 then
					local payloads = Seq.new()
					payloads:add(some(types))
					payloads:add(nil)
					payloads:add((UnitTypes :: any).dagger)
					group.payloads = payloads
				end
				local team = Team.get(rand:randomInt(1, 2))
				rules.waveTeam = Team.get(rand:randomInt(1, 2))
				local wave = rand:randomInt(30)
				for _ = 1, rand:randomInt(1, 3) do
					local x = rand:random(20, 300)
					local y = rand:random(20, 300)
					local rotation = rand:random(360)
					row(OP, wave, team.id)
					if rand:randomInt(4) == 0 then
						logUnit(group:createUnit(team, wave))
					else
						logUnit(group:createUnitAt(team, x, y, rotation, wave, function(u: any)
							row(ASK, u.id, bits(u:isAdded()))
						end))
					end
				end
			end
			for _ = 1, 8 do
				Time.update()
				for _, o in Groups.unit do
					tame(o)
				end
				Groups.unit:updatePhysics()
				Vars.state.teams:updateTeamStats()
				Groups.unit:update()
				logTeams()
				for _, o in Groups.unit do
					logUnit(o)
				end
				local run = posted
				posted = {}
				for _, runnable in run do
					runnable()
				end
				logTeams()
			end
		end
		local _, low0 = Mathf.rand:getState(0)
		local _, low1 = Mathf.rand:getState(1)
		row(END, Num.int32(low0), Num.int32(low1))
		local bad = units.endLog(want)
		if bad ~= nil then
			error(bad, 0)
		end
	end)
end

-- Puts a block where none stands, in up to 30 tries.
local function put(block: any, team: any, rotation: number, rand: any): any
	for _ = 1, 30 do
		local x = rand:randomInt(4, MAP - 5)
		local y = rand:randomInt(4, MAP - 5)
		local free = true
		for dx = -3, 3 do
			for dy = -3, 3 do
				free = free and Vars.world:tile(x + dx, y + dy).build == nil
			end
		end
		if free then
			Vars.world:tile(x, y):setBlock(block, team, rotation)
			return Vars.world:tile(x, y).build
		end
	end
	return nil
end

-- What a carrier can take and put down, what a builder skips when items are short, how a mech strides and what a miner
-- may mine, as VectorsEntities.moments does.
function unitruns.moments()
	local want = entities.vectors("moments")
	local b = bits
	play(function()
		local rand = Rand.new(SEED + 7000)
		makeMap(rand)
		Mathf.rand:setSeed(SEED + 7001)
		units.startLog(want)
		Time.clear()
		Time.time = 0
		Time.setDeltaProvider(function(): number
			return 1
		end)
		local B, U = Blocks :: any, UnitTypes :: any
		local carriers, builders, mechs, miners = {}, {}, {}, {}
		for _, type_ in Vars.content:units() do
			local has = type_.constructor().components
			if has.BlockUnitComp or has.BuildingTetherComp then
				continue
			end
			if has.PayloadComp then
				table.insert(carriers, type_)
			end
			if type_.buildSpeed > 0 then
				table.insert(builders, type_)
			end
			if has.MechComp then
				table.insert(mechs, type_)
			end
			if type_.mineTier >= 0 then
				table.insert(miners, type_)
			end
		end
		local function some(of: { any }): any
			return of[rand:randomInt(#of - 1) + 1]
		end
		local function clear()
			Groups.unit:each(function(u: any)
				u:remove()
			end)
			Groups.unit:clear()
		end
		local takers = { B.payloadConveyor, B.payloadVoid, B.payloadRouter, B.additiveReconstructor, B.payloadVoid }
		local stands = {}
		for i = 0, 14 do
			local team = Team.get(rand:randomInt(1, 2))
			table.insert(stands, put(takers[i % #takers + 1], team, rand:randomInt(3), rand))
		end
		local loads = {
			B.copperWall,
			B.titaniumWallLarge,
			B.thoriumWall,
			B.coreShard,
			B.air,
			U.dagger,
			U.fortress,
			U.flare,
			U.nova,
			U.scepter,
			U.crawler,
			U.risso,
		}
		local crowd = { U.dagger, U.fortress, U.scepter, U.flare, U.fortress }
		local I = Items :: any
		local costs = { I.copper, I.lead, I.titanium, I.thorium }
		local plans = { B.copperWall, B.titaniumWall, B.copperWallLarge, B.thoriumWall, B.conveyor, B.titaniumConveyor }
		for i = 0, 199 do
			row(OP, i)
			Time.clear()
			clear()
			startIds()
			Tmp.v1:setZero()
			local rules = Rules.new()
			Vars.state.rules = rules
			rules.unitCap = 1000
			rules.enemyCoreBuildRadius = 60
			local team = Team.get(rand:randomInt(1, 2))
			local taker = some(stands)
			local carrier = some(carriers)
			local cx = f32(taker.x + rand:range(14))
			local u = make(carrier, team, cx, f32(taker.y + rand:range(14)), rand)
			if taker.block == B.payloadVoid then
				taker.payload = nil
			end
			for _ = 1, rand:randomInt(1, 6) do
				u:setPropObject(LAccess.payloadType, some(loads))
				row(COMP, u.payloads.size, b(u:payloadUsed()), b(u:hasPayload()))
			end
			for _ = 1, rand:randomInt(4) do
				local type_ = some(crowd)
				local x = f32(u.x + rand:range(8))
				make(type_, team, x, f32(u.y + rand:range(8)), rand)
			end
			Groups.unit:updatePhysics()
			local kind = Vars.content:unit(rand:randomInt(30))
			local other = make(kind, Team.get(rand:randomInt(1, 2)), 20, 20, rand)
			row(
				ASK,
				b(u:canPickup(other)),
				b(u:canPickupPayload(UnitPayload.new(other))),
				b(u:canTarget(other)),
				b(other:canTarget(u)),
				b(u:canTarget(nil))
			)
			for _ = 1, 6 do
				local x = rand:randomInt(MAP - 1)
				local build = Vars.world:build(x, rand:randomInt(MAP - 1))
				if build ~= nil then
					row(ASK, build:pos(), b(u:canPickup(build)), b(u:canPickupPayload(BuildPayload.new(build))))
				end
			end
			for _ = 1, 2 do
				local can, dropped = u:canDropPayload(), u:dropLastPayload()
				row(ASK, b(can), b(dropped), u.payloads.size, b(taker:getPayload() ~= nil), Groups.unit:size())
			end
			u:setPropObject(LAccess.payloadType, nil)
			u:setPropObject(LAccess.team, if rand:randomInt(1) == 0 then Team.get(rand:randomInt(1, 2)) else I.copper)
			logUnit(u)

			local mech = make(some(mechs), team, 200, 200, rand)
			for _ = 1, 4 do
				mech.walkTime = rand:random(400)
				row(ASK, b(mech:walkExtend(true)), b(mech:walkExtend(false)))
			end

			local mines = some(miners)
			local mx = rand:random(400)
			local miner = make(mines, team, mx, rand:random(400), rand)
			rules.unitMineSpeedMultiplier = rand:randomInt(2)
			row(
				ASK,
				b(miner:canMine()),
				b(miner:canMine(I.copper)),
				b(miner:canMine(I.titanium)),
				b(miner:canMine(I.coal))
			)
			for _ = 1, 8 do
				local x = rand:randomInt(-1, MAP)
				local tile = Vars.world:tile(x, rand:randomInt(-1, MAP))
				local result = miner:getMineResult(tile)
				row(
					TILE,
					posOf(tile),
					idOf(result),
					b(miner:validMine(tile, false)),
					b(miner:validMine(tile, true)),
					b(miner:validMine(tile))
				)
			end

			-- the drop zone pushes the other team out, and fog hides what no one sees
			rules.waves = rand:randomInt(4) ~= 0
			rules.spawns = Seq.with(SpawnGroup.new(U.dagger))
			rules.dropZoneRadius = 80
			local some30 = Vars.content:unit(rand:randomInt(30))
			local side = Team.get(rand:randomInt(1, 2))
			local px = f32(3 * 8 + rand:range(90))
			local pushed = make(some30, side, px, f32((MAP - 4) * 8 + rand:range(30)), rand)
			for _ = 1, 3 do
				pushed:update()
			end
			logUnit(pushed)
			rules.waves = false
			rules.fog = rand:randomInt(3) ~= 0
			local sharded, crux = Team.sharded, Team.crux
			row(ASK, b(pushed:inFogTo(sharded)), b(pushed:inFogTo(crux)), b(u:inFogTo(sharded)), b(u:inFogTo(crux)))
			rules.fog = false

			-- a unit takes another type, and a dummy goes with its building
			local before = Vars.content:unit(rand:randomInt(30))
			local swapped = make(before, team, 100, 100, rand)
			swapped:setType(Vars.content:unit(rand:randomInt(30)))
			row(
				ASK,
				swapped.type.id,
				#swapped.mounts,
				#swapped.abilities,
				b(swapped.maxHealth),
				b(swapped.armor),
				b(swapped.hitSize),
				b(swapped.drag),
				b(swapped.health)
			)
			local dummy = make(U.dummy, team, 100, 100, rand)
			local which = rand:randomInt(3)
			dummy.building = if which == 0
				then nil
				elseif which == 1 then taker
				else BuildPayload.new(B.copperWall, team).build
			if which == 3 then
				local gone = put(B.copperWall, team, 0, rand)
				if gone ~= nil then
					gone.tile:remove()
				end
				dummy.building = gone
			end
			dummy:update()
			row(ASK, which, b(dummy:isAdded()), b(dummy:canLand()))

			if i % 3 ~= 0 then
				continue
			end
			clear()
			local core = team:core()
			for _, item in costs do
				core.items:set(item, if rand:randomInt(1) == 0 then rand:randomInt(30) else 200)
			end
			rules.buildCostMultiplier = if rand:randomInt(4) == 0 then 0 else 1
			rules.infiniteResources = rand:randomInt(9) == 0
			local builds = some(builders)
			local bx = f32(core.x + rand:range(50))
			local builder = make(builds, team, bx, f32(core.y + rand:range(50)), rand)
			for j = 0, 4 do
				local x = math.clamp(builder:tileX() + Num.idiv(rand:randomInt(-30, 30), j % 2 + 1), 0, MAP - 1)
				local y = math.clamp(builder:tileY() + rand:randomInt(-8, 8), 0, MAP - 1)
				local plan: any
				if rand:randomInt(5) == 0 then
					plan = BuildPlan.new(x, y)
				else
					local rotation = rand:randomInt(3)
					plan = BuildPlan.new(x, y, rotation, some(plans))
				end
				builder:addBuild(plan, rand:randomInt(1) == 0)
			end
			local cut = builder.plans:get(rand:randomInt(builder.plans.size - 1))
			builder:removeBuild(cut.x, cut.y + rand:randomInt(1), cut.breaking)
			row(TILE, builder.plans.size)
			for _ = 1, 40 do
				Time.update()
				for _, o in Groups.unit do
					tame(o)
				end
				Groups.unit:updatePhysics()
				Vars.state.teams:updateTeamStats()
				Groups.unit:update()
				local plan = builder:buildPlan()
				row(
					TILE,
					builder.plans.size,
					if plan == nil then -1 else plan.x,
					if plan == nil then -1 else plan.y,
					b(plan ~= nil and plan.stuck),
					b(plan ~= nil and plan.initialized),
					b(if plan == nil then -1.0 else plan.progress),
					b(builder:activelyBuilding())
				)
			end
			row(
				COMP,
				core.items:get(I.copper),
				core.items:get(I.lead),
				core.items:get(I.titanium),
				core.items:get(I.thorium)
			)
		end
		local _, low0 = Mathf.rand:getState(0)
		local _, low1 = Mathf.rand:getState(1)
		row(END, Num.int32(low0), Num.int32(low1))
		local bad = units.endLog(want)
		if bad ~= nil then
			error(bad, 0)
		end
	end)
end

-- A list as a function draws from it.
local function anyOf(rand: any, list: { any }): any
	return list[rand:randomInt(#list - 1) + 1]
end

local BYTES = 10

local function bytesOf(write: (any) -> ()): buffer
	local stream = ByteArrayOutputStream.new()
	write(Writes.new(DataOutputStream.new(stream)))
	return stream:toByteArray()
end

local function readsOf(bytes: buffer): any
	return Reads.new(DataInputStream.new(ByteArrayInputStream.new(bytes)))
end

-- Bytes, four to a value.
local function logBytes(bytes: buffer)
	local length = buffer.len(bytes)
	local values = { BYTES, length }
	for i = 0, length - 1, 4 do
		local value = 0
		for j = 0, 3 do
			value = value * 256 + (if i + j < length then buffer.readu8(bytes, i + j) else 0)
		end
		table.insert(values, Num.int32(value))
	end
	row(table.unpack(values))
end

local function saved(of: any, method: string): buffer
	return bytesOf(function(write)
		of[method](of, write)
	end)
end

local function anyTile(rand: any): any
	local x = rand:randomInt(MAP - 1)
	return Vars.world:tile(x, rand:randomInt(MAP - 1))
end

local function anyPlan(rand: any): any
	local x = rand:randomInt(MAP - 1)
	local y = rand:randomInt(MAP - 1)
	if rand:randomInt(3) == 0 then
		return BuildPlan.new(x, y)
	end
	local B = Blocks :: any
	local block = anyOf(rand, { B.copperWall, B.conveyor, B.sorter, B.thoriumWall })
	local config = if block == B.sorter then (Items :: any).lead else nil
	return BuildPlan.new(x, y, rand:randomInt(3), block, config)
end

-- Gives a unit a controller with orders.
local function order(u: any, rand: any)
	local kind = rand:randomInt(6)
	local crux: any = Team.crux
	if kind == 0 then
		local ai: any = LogicAI.new()
		u:setController(ai)
		if rand:randomInt(2) ~= 0 then
			ai.controller = crux:core()
		end
	elseif kind == 1 then
		u:setController(AssemblerAI.new())
	elseif kind == 2 then
		u:setController(GroundAI.new())
	elseif kind > 3 then
		local ai: any = CommandAI.new()
		u:setController(ai)
		if rand:randomInt(1) == 0 then
			local x = rand:random(400)
			ai.targetPos = Vec2.new(x, rand:random(400))
		end
		local target = rand:randomInt(2)
		if target > 0 then
			ai.attackTarget = if target == 1 then crux:core() else u
		end
		if rand:randomInt(3) ~= 0 then
			ai.commandField = Vars.content:unitCommand(rand:randomInt(Vars.content:unitCommands().size - 1))
		end
		for _ = 1, rand:randomInt(3) do
			local what = rand:randomInt(2)
			if what == 2 then
				local x = rand:random(400)
				ai.commandQueueField:add(Vec2.new(x, rand:random(400)))
			else
				ai.commandQueueField:add(if what == 0 then crux:core() else u)
			end
		end
		for _ = 1, rand:randomInt(2) do
			local stances = Vars.content:unitStances()
			ai:setStance(stances:get(rand:randomInt(stances.size - 1)))
		end
	end
end

local function logController(ai: any)
	local kind = if CommandAI.instanceOf(ai)
		then 1
		elseif LogicAI.instanceOf(ai) then 2
		elseif AssemblerAI.instanceOf(ai) then 3
		elseif GroundAI.instanceOf(ai) then 4
		elseif AIController.instanceOf(ai) then 5
		else 0
	row(ASK, kind)
	if kind == 1 then
		row(
			ASK,
			ai.commandQueueField.size,
			bits(ai.attackTarget == nil),
			bits(ai.targetPos == nil),
			idOf(ai.commandField),
			ai.readAttackTarget
		)
	elseif kind == 2 then
		row(ASK, bits(ai.controlTimer), if ai.controller == nil then -1 else ai.controller:pos())
	end
end

-- What a synced entity moves between.
local function logSynced(of: any)
	for _, name in { "x", "y", "rotation", "baseRotation" } do
		local has = of.components
		if (name ~= "baseRotation" or has.MechComp) and (name ~= "rotation" or has.RotComp) then
			row(COMP, 8, bits(of[`{name}_LAST_`]), bits(of[`{name}_TARGET_`]))
		end
	end
end

-- A controller in any form one was ever written in.
local function anyController(write: any, rand: any): number
	local type = rand:randomInt(9)
	local function float()
		write:f(rand:random(400))
	end
	local crux: any = Team.crux
	write:b(type)
	if type == 0 or type == 1 then
		write:i(rand:randomInt(100000, 200000))
	elseif type == 3 then
		write:i(if rand:randomInt(1) == 0 then (Team.sharded :: any):core():pos() else 0)
	end
	if type ~= 4 and type < 6 then
		return type
	end
	local attack = rand:randomInt(1) == 0
	local pos = rand:randomInt(1) == 0
	write:bool(attack)
	write:bool(pos)
	if pos then
		float()
		float()
	end
	if attack then
		local build = rand:randomInt(1) == 0
		write:b(if build then 1 else 0)
		write:i(if build then crux:core():pos() else rand:randomInt(5000, 5030))
	end
	if type >= 6 then
		write:b(rand:randomInt(-1, Vars.content:unitCommands().size - 1))
	end
	if type >= 7 then
		local count = rand:randomInt(4)
		write:b(count)
		for _ = 1, count do
			local kind = rand:randomInt(3)
			write:b(kind)
			if kind == 0 then
				write:i(if rand:randomInt(1) == 0 then crux:core():pos() else anyTile(rand):pos())
			elseif kind == 1 then
				write:i(rand:randomInt(5000, 5030))
			elseif kind == 2 then
				float()
				float()
			end
		end
	end
	if type >= 8 then
		local count = if type == 8 then 1 else rand:randomInt(3)
		if type == 9 then
			write:b(count)
		end
		for _ = 1, count do
			write:b(if rand:randomInt(5) == 0 then 255 else rand:randomInt(Vars.content:unitStances().size - 1))
		end
	end
	return type
end

-- One unit, written and read as a save and as a snapshot have it.
local function savedUnit(type_: any, rand: any)
	row(OP, type_.id)
	Tmp.v1:setZero()
	local team = Team.get(rand:randomInt(1, 2))
	local x = rand:random(400)
	local u = make(type_, team, x, rand:random(400), rand)
	for _ = 1, 6 do
		local op = rand:randomInt(30)
		row(OP, op)
		acts[op](u, rand)
	end
	if u.components.PayloadComp then
		for _ = 1, rand:randomInt(2) do
			u:addPayload(
				if rand:randomInt(1) == 0
					then BuildPayload.new((Blocks :: any).copperWall, u.team)
					else UnitPayload.new((UnitTypes :: any).flare:create(u.team))
			)
		end
	end
	u.flag = rand:random(100)
	u.mineTile = if rand:randomInt(1) == 0 then nil else anyTile(rand)
	u.isShooting = rand:randomInt(1) == 0
	u.spawnedByCore = rand:randomInt(1) == 0
	u.updateBuilding = rand:randomInt(1) == 0
	u.aimX = rand:random(400)
	u.aimY = rand:random(400)
	local vx = rand:range(4)
	u.vel:set(vx, rand:range(4))
	-- Java can't read past a plan that is off the map: it leaves the rest of the plan in the stream
	u.plans:clear()
	for _ = 1, rand:randomInt(3) do
		u.plans:addLast(anyPlan(rand))
	end
	for _, m in u.mounts do
		m.shoot = rand:randomInt(1) == 0
		m.rotate = rand:randomInt(1) == 0
		m.aimX = rand:random(400)
		m.aimY = rand:random(400)
	end
	for _, a in u.abilities do
		a.data = rand:random(100)
	end
	order(u, rand)

	local bytes = saved(u, "write")
	logBytes(bytes)
	local class = EntityMapping.mapInt(u:classId()) :: () -> any
	local back = class()
	back:read(readsOf(bytes))
	back:afterReadAll()
	logUnit(back)
	logController(back.controller)
	logBytes(saved(back, "write"))

	u:beforeWrite()
	local synced = saved(u, "writeSync")
	logBytes(synced)
	local seen = class()
	seen.x = 10
	seen.rotation = 20
	seen:readSync(readsOf(synced))
	logSynced(seen)
	logController(seen.controller)
	row(ASK, bits(seen.aimX), bits(seen.aimY), #seen.mounts, #seen.abilities)
	seen:snapSync()
	logUnit(seen)
	logSynced(seen)
	logBytes(saved(seen, "writeSync"))

	-- a snapshot of a unit that is there
	local sent = bytesOf(function(write)
		TypeIO.writeUnitContainer(write, { unit = u })
	end)
	logBytes(sent)
	if Groups.unit:getByID(u.id) == u then
		u:set(5, 6)
		TypeIO.readUnitContainer(readsOf(sent))
		logSynced(u)
		logUnit(u)
	end
	if rand:randomInt(1) == 0 then
		u:remove()
	end
end

-- Units written and read, every form of a controller, and every revision of every entity's saves, as
-- VectorsEntities.io does. The bytes of the old saves are Java's.
function unitruns.saves()
	local vector = entities.vectors("io")
	local want = vector.log
	play(function()
		local rand = Rand.new(SEED + 8000)
		makeMap(rand)
		Mathf.rand:setSeed(SEED + 8001)
		units.startLog(want)
		Time.clear()
		Time.time = 0
		Time.setDeltaProvider(function(): number
			return 1
		end)
		Groups.unit:each(function(u: any)
			u:remove()
		end)
		Groups.unit:clear()
		startIds()
		local rules = Rules.new()
		Vars.state.rules = rules
		rules.unitCap = 1000
		for _ = 1, 3 do
			for _, type_ in Vars.content:units() do
				if not type_.constructor().components.BlockUnitComp then
					savedUnit(type_, rand)
				end
			end
		end

		for _ = 1, 400 do
			local first = 0
			local made = bytesOf(function(write)
				first = anyController(write, rand)
			end)
			local kind = rand:randomInt(4)
			local prev: any = if kind == 0
				then LogicAI.new()
				elseif kind == 1 then CommandAI.new()
				elseif kind == 2 then GroundAI.new()
				elseif kind == 3 then AssemblerAI.new()
				else nil
			row(OP, first, kind)
			local out = TypeIO.readController(readsOf(made), prev)
			row(ASK, bits(rawequal(out, prev)))
			logController(out)
			logBytes(bytesOf(function(write)
				TypeIO.writeController(write, out)
			end))
		end

		for _, case in vector.saves do
			local id, version = case[1], case[2]
			row(OP, id, version)
			startIds()
			Mathf.rand:setSeed(SEED + version)
			local entity = (EntityMapping.mapInt(id) :: () -> any)()
			local input = ByteArrayInputStream.new(longhex.hexToBytes(case[3]))
			local ok, err = pcall(entity.read, entity, Reads.new(DataInputStream.new(input)))
			if not ok then
				local message = string.match(tostring(err), "^IllegalArgumentException: (.*)$")
				if message == nil then
					error(`entity {id}, revision {version}: {err}`, 0)
				end
				row(ASK, 0, Obj.hashCode(message))
				continue
			end
			row(ASK, 1, input:available())
			if entity.components.UnitComp then
				logUnit(entity)
				logController(entity.controller)
			end
			logBytes(saved(entity, "write"))
		end
		local _, low0 = Mathf.rand:getState(0)
		local _, low1 = Mathf.rand:getState(1)
		row(END, Num.int32(low0), Num.int32(low1))
		local bad = units.endLog(want)
		if bad ~= nil then
			error(bad, 0)
		end
	end)
end

-- What a list of values is as VectorsEntities.row writes them.
local function values(...: any): { number }
	local out = { ... }
	for i, v in out do
		out[i] = bits(v)
	end
	return out
end

-- Runs a test as a game with a view, on the map draws() makes: the batch, camera and atlas are VectorsView's.
local function viewed(test: (list: any) -> ())
	play(function()
		makeMap(Rand.new(SEED + 10000))
		Mathf.rand:setSeed(SEED + 10001)
		Time.clear()
		Time.setInternalTime(0)
		Time.setDeltaProvider(function(): number
			return 1
		end)
		Time.update()
		startIds()
		local batch, camera, atlas = Core.batch, Core.camera, Core.atlas
		local ok, err = pcall(test, drawn.setup())
		Core.batch, Core.camera, Core.atlas = batch, camera, atlas
		if not ok then
			error(err, 0)
		end
	end)
end

-- Marks on the ground, cores on their way up and what each draws, as VectorsEntities.draws does.
function unitruns.draws()
	local want = entities.vectors("draws")
	local names = { "plain", "wide", "half" }
	local float = units.float
	viewed(function(list)
		for i, case in want.decals do
			local v = case["in"]
			local d = Decal.create()
			d:set(float(v[2]), float(v[3]))
			d.rotation, d.lifetime, d.time = float(v[4]), float(v[5]), float(v[6])
			d.color:set(float(v[7]), float(v[8]), float(v[9]), float(v[10]))
			d.region = Core.atlas:find(names[v[1] + 1])
			d:draw()
			assert.equal(drawn.difference(list, case.draws), nil, `decal {i}`)
			assert.equal(bits(f32(d:clipSize())), case.clip, `decal {i}: clipSize`)
			list:begin()
		end
		local B = Blocks :: any
		local blocks = { B.coreShard, B.coreFoundation, B.coreNucleus }
		for i, case in want.cores do
			local v = case["in"]
			local c = LaunchCore.create()
			assert.equal(c.id, v[1])
			c:set(float(v[4]), float(v[5]))
			c.lifetime, c.time = float(v[6]), float(v[7])
			local block = blocks[v[2] + 1]
			local icon = block.fullIcon
			c.block = block
			block.fullIcon = Core.atlas:find(names[v[3] + 1])
			c:draw()
			block.fullIcon = icon
			assert.equal(drawn.difference(list, case.draws), nil, `core {i}`)
			list:begin()
			for _ = 1, 12 do
				Time.update()
				c:update()
			end
			local _, low = Mathf.rand:getState(0)
			assert.equal({ bits(c.time), Num.int32(low) }, case.after, `core {i}: after`)
		end
	end)
end

-- Where a mark is left, and by whom: Effect.decal's, then the pieces of a wreck.
function unitruns.marks()
	local want = entities.vectors("draws").made
	viewed(function()
		local names = { "plain", "wide", "half" }
		local renderer = Vars.renderer
		Vars.renderer = { shake = function() end, lights = { add = function() end } }
		Vars.headless = false
		local found = 0
		for i, case in want do
			Groups.draw:clear()
			-- a blank region is found: isFound refuses only the atlas's error region
			local of = if case[1] == 3 then TextureRegion.new() else Core.atlas:find(names[case[1] + 1])
			local float = units.float
			local x, y = float(case[2]), float(case[3])
			if #case == 4 then
				-- on water, or off the map
				Effect.decal(of, x, y, float(case[4]))
				assert.equal(Groups.draw:size(), 0, `mark {i}: none`)
				continue
			end
			found += 1
			if float(case[5]) == 3600 then
				Effect.decal(of, x, y, float(case[4]))
			else
				Effect.decal(of, x, y, float(case[4]), 77, Color.scarlet)
			end
			local d: any = Groups.draw:index(0)
			local got = values(d.x, d.y, d.rotation, d.lifetime, d.color.r, d.color.g, d.color.b, d.color.a)
			table.insert(got, bits(rawequal(d.region, of)))
			assert.equal(got, { table.unpack(case, 2, 10) }, `mark {i}`)
		end
		assert.truthy(found > 20 and #want - found > 5, `{found} marks of {#want}`)
		-- a region the atlas doesn't have, and a place off the map, leave none
		Groups.draw:clear()
		Effect.decal(Core.atlas:find("no-such-region"), 100, 100, 0)
		Effect.decal(Core.atlas:find("plain"), -5000, 100, 0)
		assert.equal(Groups.draw:size(), 0)
		Vars.headless = true

		-- a wreck's pieces (its events go to a log that nothing is compared with)
		units.startLog({ kept = {} })
		Vars.state.rules.unitCap = 1000
		local type_ = (UnitTypes :: any).dagger
		local wrecks = type_.wreckRegions
		type_.wreckRegions = { Core.atlas:find("plain"), Core.atlas:find("no-such-region"), Core.atlas:find("half") }
		local u = type_:create(Team.sharded)
		u:set(204, 204)
		u.rotation = 30
		Vars.world:tile(25, 25):setFloor((Blocks :: any).stone)
		for dx = -2, 2 do
			for dy = -2, 2 do
				Vars.world:tile(25 + dx, 25 + dy):setFloor((Blocks :: any).stone)
			end
		end
		Groups.draw:clear() -- which removes what is in it, units too
		u:add()
		assert.truthy(u:isAdded())
		local listener = Effect.listener
		local marks = {}
		Effect.listener = {
			decal = function(name: string, x: number, y: number, rotation: number, lifetime: number)
				table.insert(marks, { name, rotation, lifetime })
				assert.truthy(math.abs(x - 204) <= type_.hitSize / 4 and math.abs(y - 204) <= type_.hitSize / 4)
			end,
		}
		Vars.headless = false
		local ok, err = pcall(u.destroy, u)
		Vars.headless = true
		Vars.renderer, type_.wreckRegions, Effect.listener = renderer, wrecks, listener
		assert.truthy(ok, err)
		local pieces = {}
		for _, mark in marks do
			if string.find(mark[1], "scorch", 1, true) == nil and mark[1] ~= "error" then
				table.insert(pieces, mark)
			end
		end
		assert.equal(pieces, { { "plain", -60, 3600 }, { "half", -60, 3600 } } :: { any })
	end)
end

local PLAYER, PLAYER_TICKS = 11, 1500

-- A connection that sends nothing.
local function connection(address: string): any
	local con: any = setmetatable({}, NetConnection)
	NetConnection.construct(con, address)
	function con.send() end
	function con.close() end
	return con
end

local function logPlayer(p: any)
	local b = bits
	row(
		PLAYER,
		p.id,
		idOf(p.unit),
		p.team.id,
		b(p.x),
		b(p.y),
		b(p.deathTimer),
		b(p.textFadeTime),
		b(p:dead()),
		idOf(p.lastCommand),
		idOf(p.justSwitchFrom),
		idOf(p.justSwitchTo),
		idOf(p.lastReadUnit),
		p.wrongReadUnits,
		b(p:isAdded()),
		b(p.typing),
		b(p.shooting),
		b(p.boosting),
		idOf(p.selectedBlock),
		p.selectedRotation,
		b(p.mouseX),
		b(p.mouseY),
		b(p.admin),
		b(p:isValidController())
	)
end

local function askPlayer(p: any)
	local b, hash = bits, Obj.hashCode
	row(
		ASK,
		b(p:isBuilder()),
		b(p:displayAmmo()),
		b(p:isPinging()),
		b(p:isLogicControllable()),
		b(p:clipSize()),
		b(p:isLocal()),
		b(p:isRemote()),
		posOf(p:closestCore()),
		posOf(p:core()),
		posOf(p:bestCore()),
		hash(p:ip()),
		hash(p:uuid()),
		hash(p:usid()),
		hash(p:coloredName()),
		hash(p:plainName())
	)
	local u = p.unit
	if u == nil then
		return
	end
	local name = u:getControllerName()
	row(
		SENSE,
		b(u:isPlayer()),
		b(u:isLocal()),
		b(u:isRemote()),
		b(u:isAI()),
		idOf(u:getPlayer()),
		b(f32(u:sense(LAccess.controlled))),
		b(f32(u:sense(LAccess.pingX))),
		b(f32(u:sense(LAccess.pingY))),
		b(rawequal(u:senseObject(LAccess.controller), p)),
		b(u:offloadImmediately()),
		if name == nil then 0 else hash(name),
		b(u:isCommandable()),
		b(u:clipSize()),
		if #u.mounts == 0 then 0 else b(u.mounts[1].reload)
	)
	local owner = u.controller
	if not owner.components or owner.con ~= nil then
		row(
			SENSE,
			b(f32(u:sense(LAccess.cameraX))),
			b(f32(u:sense(LAccess.cameraY))),
			b(f32(u:sense(LAccess.cameraWidth))),
			b(f32(u:sense(LAccess.cameraHeight)))
		)
	end
end

local function anyUnit(rand: any): any
	local size = Groups.unit:size()
	return if size == 0 then nil else Groups.unit:index(rand:randomInt(size - 1))
end

local playerActs: { [number]: (p: any, has: any, all: { any }, rand: any) -> () } = {}
playerActs[0] = function(p)
	p:clearUnit()
end
for op = 1, 4 do
	playerActs[op] = function(p, has, _, rand)
		local u = anyUnit(rand)
		if u ~= nil and u.type.playerControllable then
			if rand:randomInt(1) == 0 and not u:isPlayer() then
				u:resetController()
				local commands = u.type.commands
				if CommandAI.instanceOf(u.controller) and commands.size > 0 then
					u.controller:command(commands:get(rand:randomInt(commands.size - 1)))
				end
			end
			p:setUnit(u)
			if has ~= nil then
				logController(has.controller)
			end
		end
	end
end
playerActs[5] = function(p, _, _, rand)
	p:setTeam(Team.get(rand:randomInt(1, 2)))
end
playerActs[6] = function(_, has, _, rand)
	if has ~= nil and rand:randomInt(1) == 0 then
		has:kill()
	end
end
playerActs[7] = function(p)
	p.boosting = not p.boosting
end
playerActs[8] = function(p, _, _, rand)
	p.shooting = not p.shooting
	p.typing = rand:randomInt(1) == 0
	p.selectedBlock = if rand:randomInt(1) == 0 then nil else (Blocks :: any).copperWall
	p.selectedRotation = rand:randomInt(3)
	p.mouseX = rand:random(400)
	p.mouseY = rand:random(400)
	p.admin = rand:randomInt(1) == 0
end
playerActs[9] = function(p, has, _, rand)
	local to = anyUnit(rand)
	if to ~= nil and to ~= has then
		local before = saved(p, "writeSync")
		p:setUnit(to)
		p.justSwitchFrom = has
		p.justSwitchTo = to
		if rand:randomInt(1) == 0 then
			p:setUnit(has)
		end
		-- snapshots from before the server knew
		for _ = 1, rand:randomInt(4) do
			p:readSync(readsOf(before))
			logPlayer(p)
		end
	end
end
playerActs[24] = function(p: any, _: any, _: any, rand: any)
	-- its player's update gives it the player's team back
	local to = Team.get(rand:randomInt(1, 2))
	if not p:dead() then
		p.unit:setTeam(to)
	end
end
for op = 21, 23 do
	playerActs[op] = playerActs[9]
end
for op = 10, 12 do
	playerActs[op] = function(p, _, all, rand)
		-- a snapshot, of this player as they were or of another
		local sent = saved(all[rand:randomInt(#all - 1) + 1], "writeSync")
		logBytes(sent)
		p:readSync(readsOf(sent))
		logSynced(p)
	end
end
playerActs[13] = function(p, _, _, rand)
	if rand:randomInt(1) == 0 then
		p:checkSpawn()
	end
end
playerActs[14] = function(p, has)
	if has ~= nil and p:bestCore() ~= nil then
		p:bestCore():onControlSelect(has)
	end
end
playerActs[15] = function(p, _, _, rand)
	if rand:randomInt(3) == 0 then
		p:reset()
	end
end
playerActs[16] = function(p)
	if p:isAdded() then
		p:remove()
	else
		p:add()
	end
end
playerActs[17] = function(p, _, _, rand)
	p.pingX = rand:random(400)
	p.pingY = rand:random(400)
	p.pingTime = if rand:randomInt(1) == 0 then 0 else rand:random(1)
	if p.con ~= nil then
		p.con.viewX = rand:random(400)
		p.con.viewY = rand:random(400)
		p.con.viewWidth = rand:random(400)
		p.con.viewHeight = rand:random(400)
	end
end
for op = 18, 19 do
	playerActs[op] = function(p, has, _, rand)
		local core = p:core()
		if has ~= nil and core ~= nil and has:canMine() then
			local x = f32(core.x + rand:range(50))
			has:set(x, f32(core.y + rand:range(50)))
			local best: any = nil
			for _ = 1, 80 do
				if best ~= nil then
					break
				end
				local tx = has:tileX() + rand:randomInt(-7, 7)
				local tile = Vars.world:tile(tx, has:tileY() + rand:randomInt(-7, 7))
				if tile ~= nil and has:validMine(tile) then
					best = tile
				end
			end
			has.mineTile = best
			row(TILE, posOf(best))
		end
	end
end
playerActs[20] = function(p, has, _, rand)
	p.textFadeTime = rand:random(1)
	if has ~= nil then
		has:damage(rand:random(f32(has.maxHealth * f32(0.6))))
	end
end

-- Players who take units and leave them, die, spawn at cores, change sides and are sent snapshots; their plans to show;
-- and labels, as VectorsEntities.players does.
function unitruns.players()
	local want = entities.vectors("players").log
	local b = bits
	play(function()
		local rand = Rand.new(SEED + 9000)
		makeMap(rand)
		Mathf.rand:setSeed(SEED + 9001)
		units.startLog(want)
		Time.clear()
		Time.time = 0
		Time.setInternalTime(0)
		Time.setDeltaProvider(function(): number
			return 1
		end)
		Tmp.v1:setZero()
		Groups.unit:each(function(u: any)
			u:remove()
		end)
		Groups.unit:clear()
		startIds()
		local rules = Rules.new()
		Vars.state.rules = rules
		rules.unitCap = 1000
		local B, U = Blocks :: any, UnitTypes :: any
		local second = put(B.coreFoundation, Team.sharded, 0, rand)
		-- its unit can live where the others' can't
		local third = put(B.coreBastion, Team.sharded, 0, rand)
		row(TILE, posOf(second), posOf(third))
		local types = { U.dagger, U.nova, U.pulsar, U.mono, U.poly, U.mega, U.flare, U.atrax, U.quasar }
		local all = {}
		for i = 0, 3 do
			local p = Player.create()
			all[i + 1] = p
			p.name = "[red]p" .. i
			local red, green = rand:random(1), rand:random(1)
			p.color:set(red, green, rand:random(1), 1)
			p:setTeam(Team.get(1 + i % 2))
			if i > 0 then
				p.con = connection("1.2.3." .. i)
			end
			p:add()
		end
		Vars.player = all[1]
		local posted: { () -> () } = {}
		local app: any = MockApplication.new()
		function app.post(_: any, runnable: () -> ())
			table.insert(posted, runnable)
		end
		Core.app = app
		for at = 0, PLAYER_TICKS - 1 do
			Time.update()
			rules.env = if at // 300 % 3 == 1 then bit32.bor(Env.terrestrial, Env.scorching) else Env.terrestrial
			if at % 25 == 0 and Groups.unit:size() < 14 then
				local type_ = anyOf(rand, types)
				local team = Team.get(rand:randomInt(1, 2))
				local x = spot(rand)
				logUnit(make(type_, team, x, spot(rand), rand))
			end
			for _, p in all do
				if rand:randomInt(15) == 0 then
					local op = rand:randomInt(24)
					row(OP, 200 + op, p.id)
					playerActs[op](p, p.unit, all, rand)
					logPlayer(p)
					askPlayer(p)
				end
			end
			for _, p in all do
				if p:isAdded() then
					p:update()
				end
			end
			for _, o in Groups.unit do
				if not o:isPlayer() then
					tame(o)
				end
			end
			Groups.unit:updatePhysics()
			Vars.state.teams:updateTeamStats()
			Vars.asyncCore:begin()
			Groups.unit:update()
			Vars.asyncCore:end_()
			local run = posted
			posted = {}
			for _, runnable in run do
				runnable()
			end
			for _, p in all do
				logPlayer(p)
			end
			if at % 10 == 0 then
				for _, p in all do
					askPlayer(p)
				end
			end
			if at % 12 == 0 then
				for _, o in Groups.unit do
					logUnit(o)
				end
			end
		end
		for _, p in all do
			p:remove()
		end
		Vars.player = nil
		for _, team in { Team.sharded, Team.crux } do
			for _, item in Vars.content:items() do
				row(TILE, team:core().items:get(item))
			end
		end

		-- the plans another player shows
		local shows = Player.create()
		for i = 0, 119 do
			local group = rand:randomInt(i // 8, i // 8 + 1)
			local count = if rand:randomInt(3) == 0 then 600 else rand:randomInt(4)
			local plans = Seq.new()
			for j = 0, count - 1 do
				plans:add(BuildPlan.new(j, i, 0, B.copperWall))
			end
			shows:handlePreviewPlans(group, if rand:randomInt(9) == 0 then nil else plans)
			shows.lastPreviewPlanTimestamp = Time.millis() + (if rand:randomInt(3) == 0 then -5000 else 500000)
			local now = shows:getPreviewPlans()
			row(
				ASK,
				group,
				now.size,
				if now:isEmpty() then -1 else now:first().y,
				if now:isEmpty() then -1 else now:peek().x,
				shows.previewPlansAssembling.size,
				shows.lastPreviewPlanGroup,
				b(shows.receivingNewPlanGroup),
				b(shows.previewPlansDirty)
			)
			if i % 40 == 39 then
				shows:reset()
			end
		end

		local reader = Player.create()
		reader.con = connection("5.6.7.8")
		for _ = 1, 40 do
			local label = WorldLabel.create()
			local x = rand:random(400)
			label:set(x, rand:random(400))
			label.text = if rand:randomInt(5) == 0 then nil else "label é " .. rand:randomInt(1000)
			label.fontSize = rand:random(3)
			label.z = rand:random(100)
			label.flags = rand:randomInt(31)
			label.duration = if rand:randomInt(2) == 0 then -1 else rand:random(1)
			if rand:randomInt(2) == 0 then
				local ux = spot(rand)
				label.parent = make(U.flare, Team.sharded, ux, spot(rand), rand)
			end
			label.expired = if rand:randomInt(3) == 0
				then nil
				else function()
					row(EVENT, 7, label.id)
				end
			row(ASK, label.id, b(label:clipSize()))
			local sent = saved(label, "writeSync")
			logBytes(sent)
			local seen = WorldLabel.create()
			seen:readSync(readsOf(sent))
			logSynced(seen)
			row(
				ASK,
				seen.id,
				b(seen:clipSize()),
				b(seen.fontSize),
				b(seen.z),
				seen.flags,
				idOf(seen.parent),
				if seen.text == nil then 0 else Obj.hashCode(seen.text)
			)
			if rand:randomInt(2) == 0 then
				local to = if rand:randomInt(1) == 0 then reader else shows
				label:show(to)
				row(ASK, b(label:isAdded()), reader.con.localEntities.size)
				if rand:randomInt(1) == 0 then
					label:show(to)
				end
				if rand:randomInt(1) == 0 then
					label:hide(to)
				end
				row(ASK, b(label:isAdded()), reader.con.localEntities.size)
			else
				label:add()
				for _ = 1, 70 do
					if not label:isAdded() then
						break
					end
					Time.update()
					label:update()
					row(ASK, b(label:isAdded()), b(label.duration))
				end
				if label:isAdded() then
					label:hide()
				end
			end
			row(ASK, Groups.sync:size(), Groups.all:size())
		end
		local _, low0 = Mathf.rand:getState(0)
		local _, low1 = Mathf.rand:getState(1)
		row(END, Num.int32(low0), Num.int32(low1))
		local bad = units.endLog(want)
		if bad ~= nil then
			error(bad, 0)
		end
	end)
end

-- The unit a block lends its controller, as VectorsEntities.blockUnit does.
function unitruns.blockUnit()
	local want = entities.vectors("blockunit")
	local b = bits
	local walls = { "thoriumWall", "copperWallLarge", "titaniumWall" }
	play(function()
		makeMap(Rand.new(SEED + 5000))
		Vars.state.rules = Rules.new()
		Mathf.rand:setSeed(SEED)
		local rand = Rand.new(SEED + 5001)
		units.startLog(want)
		for i = 0, 39 do
			local u = (UnitTypes :: any).block:create(Team.derelict)
			row(ASK, b(u:isDead()), b(u:isValid()), b(u:isAdded()), b(u.x), b(u.y))
			local x = rand:randomInt(1, MAP - 3)
			local tile = Vars.world:tile(x, rand:randomInt(1, MAP - 3))
			tile:setBlock((Blocks :: any)[walls[i % 3 + 1]], Team.crux, 0)
			local build = tile.build
			build.health = rand:random(1, build.maxHealth)
			u:setTile(build)
			row(
				UNIT,
				b(u.x),
				b(u.y),
				b(u.health),
				b(u.maxHealth),
				b(u.hitSize),
				u.team.id,
				b(u:isDead()),
				b(u:isValid()),
				b(u:isAdded()),
				b(u.tile == build)
			)
			for _ = 1, 6 do
				local op = rand:randomInt(5)
				row(OP, op)
				if op == 0 then
					local amount = rand:random(30)
					u:damage(amount, rand:randomInt(1) == 0)
				elseif op == 1 then
					u:setTeam(Team.get(rand:randomInt(1, 2)))
				elseif op == 2 then
					u:update()
				elseif op == 3 then
					u.ammo = rand:random(9)
					u.rotation = rand:random(360)
				elseif op == 4 then
					if rand:randomInt(3) == 0 then
						u:killed()
					end
				else
					build:damage(rand:random(50))
				end
				row(
					UNIT,
					b(u.x),
					b(u.y),
					b(u.rotation),
					b(u.health),
					u.team.id,
					b(u:isDead()),
					b(u.dead),
					b(u:isValid()),
					b(u:isAdded()),
					b(u:ammof()),
					b(build.health),
					build.team.id,
					b(build.dead)
				)
			end
		end
		local _, low0 = Mathf.rand:getState(0)
		local _, low1 = Mathf.rand:getState(1)
		row(END, Num.int32(low0), Num.int32(low1))
		local bad = units.endLog(want)
		if bad ~= nil then
			error(bad, 0)
		end
	end)
end

local WORK = { "move, fight and die", "build", "mine", "carry" }

-- The tests of the maps from..to, from 0: a map and its ten units are one test. Three specs share the maps out, so that
-- they run at once.
function unitruns.maps(from: number, to: number): { [string]: () -> () }
	local tests: { [string]: () -> () } = {}
	for map = from, math.min(to, (#vectors - 1) // 10) do
		local first, last = vectors[map * 10 + 1], vectors[math.min(map * 10 + 10, #vectors)]
		local what = if first.job == last.job
			then WORK[first.job + 1]
			else `{WORK[first.job + 1]} or {WORK[last.job + 1]}`
		tests[`map {map + 1}: the units {first.unit} to {last.unit} {what} as Java's do`] = function()
			runMap(map)
		end
	end
	return tests
end

-- A square of bare stone in the middle of the map.
local function clearing()
	local B = Blocks :: any
	for x = 17, 33 do
		for y = 17, 33 do
			local tile = Vars.world:tile(x, y)
			if tile.build ~= nil or tile:block() ~= B.air then
				tile:setBlock(B.air)
			end
			tile:setFloor(B.stone)
			tile:setOverlay(B.air)
		end
	end
end

local function logClearing()
	for x = 17, 33 do
		for y = 17, 33 do
			local build = Vars.world:build(x, y)
			if build ~= nil and build.tile.x == x and build.tile.y == y then
				row(TILE, build:pos(), build.block.id, build.team.id, bits(build.health))
			end
		end
	end
end

local function logBullets()
	local b = bits
	row(COMP, 20, Groups.bullet:size())
	for _, bullet in Groups.bullet do
		local x, y, rotation, vel = b(bullet.x), b(bullet.y), b(bullet:rotation()), bullet.vel
		local damage, lifetime = b(bullet.damage), b(bullet.lifetime)
		row(COMP, 21, bullet.type.id, x, y, rotation, b(vel.x), b(vel.y), damage, lifetime, bullet.team.id)
	end
end

-- Has a unit of any state its owner sends.
local function anyState(u: any, rand: any)
	local x = rand:random(400)
	u:set(x, rand:random(400))
	u.rotation = rand:random(360)
	local vx = rand:range(3)
	u.vel:set(vx, rand:range(3))
	u.elevation = rand:random(1)
	u.health = rand:random(1, u.maxHealth)
	u.shield = rand:random(50)
	if u.components.MechComp then
		u.baseRotation = rand:random(360)
	end
	u.updateBuilding = rand:randomInt(1) == 0
	u.plans:clear()
	for _ = 1, rand:randomInt(2) do
		local px = rand:randomInt(MAP - 1)
		local py = rand:randomInt(MAP - 1)
		u.plans:addLast(BuildPlan.new(px, py, rand:randomInt(3), (Blocks :: any).copperWall))
	end
	u.mineTile = if rand:randomInt(1) == 0 then nil else anyTile(rand)
	for _, m in u.mounts do
		m.shoot = rand:randomInt(1) == 0
		m.rotate = rand:randomInt(1) == 0
		m.aimX = rand:random(400)
		m.aimY = rand:random(400)
	end
end

local function logState(u: any)
	local b = bits
	logUnit(u)
	logSynced(u)
	row(ASK, b(u.updateBuilding), #u.mounts, b(u:isLocal()), b(u.controller.components ~= nil))
	for _, m in u.mounts do
		row(ASK, b(m.shoot), b(m.rotate), b(m.aimX), b(m.aimY))
	end
	for _, plan in u.plans do
		row(ASK, plan.x, plan.y, plan.rotation)
	end
end

type Gap = { rand: any, team: any, other: any, rules: any, of: { [string]: { any } } }

local function one(rand: any, of: { any }): any
	return of[rand:randomInt(#of - 1) + 1]
end

local gapCases: { [number]: (g: Gap) -> () } = {}

-- a tank over what it breaks
gapCases[0] = function(g)
	local rand = g.rand
	local type_ = one(rand, g.of.tanks)
	local x = f32(200 + rand:range(6))
	local u = make(type_, g.team, x, f32(200 + rand:range(6)), rand)
	for _ = 1, 24 do
		local tx = rand:randomInt(21, 29)
		local tile = Vars.world:tile(tx, rand:randomInt(21, 29))
		local block = if rand:randomInt(4) == 0 then one(rand, g.of.walls) else one(rand, g.of.fragile)
		local team = if rand:randomInt(3) == 0 then g.team else g.other
		if tile.build == nil then
			tile:setBlock(block, team, 0)
		end
	end
	if rand:randomInt(4) == 0 then
		u:apply((StatusEffects :: any).disarmed, 600)
	end
	local angle = rand:random(360)
	local vec = Vec2.new():trns(angle, rand:random(2))
	for _ = 1, 6 do
		Time.update()
		u:moveAt(vec)
		u:update()
		logUnit(u)
	end
	logClearing()
end

-- how far a legged unit's end reaches, and what others do as they die
local function ends(g: Gap, of: { any }, most: number)
	local rand, b = g.rand, bits
	local u = one(rand, of):create(g.team)
	local ai: any = setmetatable({}, IdleAI)
	AIController.construct(ai)
	u:setController(ai)
	u:set(200, 200)
	u.rotation = rand:random(360)
	u:add()
	local I = Items :: any
	local item = if rand:randomInt(1) == 0 then I.blastCompound else I.pyratite
	u.stack:set(item, rand:randomInt(most))
	g.rules.damageExplosions = rand:randomInt(4) ~= 0
	for _ = 1, 8 do
		local type_ = one(rand, g.of.crowd)
		local team = if rand:randomInt(3) == 0 then g.team else g.other
		local x = f32(200 + rand:range(70))
		make(type_, team, x, f32(200 + rand:range(70)), rand)
	end
	for _ = 1, 12 do
		local tx = rand:randomInt(18, 32)
		local tile = Vars.world:tile(tx, rand:randomInt(18, 32))
		local side = if rand:randomInt(3) == 0 then g.team else g.other
		if tile.build == nil then
			tile:setBlock(one(rand, g.of.walls), side, 0)
		end
	end
	Groups.unit:updatePhysics()
	for _, m in u.mounts do
		m.totalShots = rand:randomInt(2)
		row(ASK, b(m.weapon.shootOnDeath), m.totalShots, b(m.weapon.bullet.killShooter))
	end
	u.hasTarget = rand:randomInt(1) == 0
	u:destroy()
	row(ASK, b(u:isAdded()), Groups.unit:size())
	logBullets()
	for _ = 1, 3 do
		Time.update()
		Groups.bullet:update()
	end
	logBullets()
	for _, o in Groups.unit do
		logUnit(o)
	end
	logClearing()
end
gapCases[1] = function(g)
	ends(g, g.of.legged, 60)
end
gapCases[3] = function(g)
	ends(g, g.of.deadly, 5)
end

-- a unit put down between walls
gapCases[2] = function(g)
	local rand, b = g.rand, bits
	local type_ = one(rand, g.of.carriers)
	local x = f32(200 + rand:range(8))
	local u = make(type_, g.team, x, f32(200 + rand:range(8)), rand)
	for _ = 1, rand:randomInt(1, 3) do
		u:addPayload(UnitPayload.new(one(rand, g.of.ground):create(g.team)))
	end
	local full = rand:randomInt(1, 4)
	for tx = 22, 28 do
		for ty = 22, 28 do
			if rand:randomInt(4) < full then
				local wall = one(rand, g.of.walls)
				Vars.world:tile(tx, ty):setBlock(wall, if rand:randomInt(1) == 0 then g.team else g.other, 0)
			end
		end
	end
	Groups.unit:updatePhysics()
	for _ = 1, 8 do
		local can, dropped = u:canDropPayload(), u:dropLastPayload()
		row(ASK, b(can), b(dropped), u.payloads.size, Groups.unit:size())
		Groups.unit:updatePhysics()
	end
	for _, o in Groups.unit do
		logUnit(o)
	end
end

-- how much a carrier takes
gapCases[4] = function(g)
	local rand, b = g.rand, bits
	local u = make(one(rand, g.of.carriers), g.team, 200, 200, rand)
	for _ = 1, 10 do
		local load: any, took: boolean
		if rand:randomInt(2) == 0 then
			load = UnitPayload.new(one(rand, g.of.ground):create(g.team))
			took = u:canPickup(load.unit)
		else
			local block = one(rand, g.of.sizes)
			load = BuildPayload.new(block, if rand:randomInt(3) == 0 then g.other else g.team)
			took = u:canPickup(load.build)
		end
		local can = u:canPickupPayload(load)
		row(ASK, b(f32(load:size())), b(u:payloadUsed()), b(can), b(took))
		if can and rand:randomInt(1) == 0 then
			u:addPayload(load)
		end
	end
end

-- a snapshot of a player's own unit, and of someone else's
gapCases[5] = function(g)
	local rand = g.rand
	local p = Player.create()
	p:setTeam(g.team)
	p:add()
	local u = make(one(rand, g.of.owned), g.team, 200, 200, rand)
	p:setUnit(u)
	anyState(u, rand)
	local sent = saved(u, "writeSync")
	logBytes(sent)
	anyState(u, rand)
	if rand:randomInt(2) ~= 0 then
		Vars.player = p
	end
	for _ = 1, 2 do
		u:readSync(readsOf(sent))
		logState(u)
		if rand:randomInt(1) == 0 then
			u:snapInterpolation()
		else
			u:snapSync()
		end
		logState(u)
		anyState(u, rand)
	end
	Vars.player = nil
	p:remove()
end

-- a dummy's hits are its block's, and a read unit's abilities are made again with their data
gapCases[6] = function(g)
	local rand, b = g.rand, bits
	local B, U = Blocks :: any, UnitTypes :: any
	Vars.world:tile(25, 25):setBlock(B.targetDummy, g.team, 0)
	local build = Vars.world:build(25, 25)
	local dummy = make(U.dummy, g.team, 200, 200, rand)
	dummy.building = if rand:randomInt(3) == 0 then g.team:core() else build
	for _ = 1, 4 do
		dummy.armor = rand:random(6)
		dummy:damage(rand:random(40))
		local total, reset = b(build.total), b(build.reset)
		row(ASK, b(dummy.health), total, build.hits, reset, b(build.time), b(dummy.hitTime))
	end
	local u = make(Vars.content:unit(rand:randomInt(30)), g.team, 100, 100, rand)
	local empty = rand:randomInt(3) ~= 0
	local of = {}
	for j = 1, if empty then u.type.abilities.size else #u.abilities do
		of[j] = if empty then EmptyDataAbility.new() else u.abilities[j]
		of[j].data = rand:random(50)
	end
	u.abilities = of
	u:setType(if rand:randomInt(1) == 0 then u.type else Vars.content:unit(rand:randomInt(30)))
	row(ASK, u.type.id, #u.abilities, #u.mounts)
	for _, a in u.abilities do
		row(ASK, b(a.data), b(getmetatable(a) == EmptyDataAbility))
	end
end

-- What the other runs were shown not to reach, by faults put in the port on purpose: one kind of case after another.
function unitruns.gaps()
	local want = entities.vectors("gaps")
	play(function()
		local rand = Rand.new(SEED + 11000)
		makeMap(rand)
		Mathf.rand:setSeed(SEED + 11001)
		units.startLog(want)
		Time.clear()
		Time.time = 0
		Time.setInternalTime(0)
		Time.setDeltaProvider(function(): number
			return 1
		end)
		local B, U = Blocks :: any, UnitTypes :: any
		local of: { [string]: { any } } = {
			tanks = {},
			legged = {},
			carriers = {},
			ground = {},
			deadly = {},
			owned = {},
			fragile = {},
			crowd = { U.dagger, U.fortress, U.flare, U.nova },
			walls = { B.titaniumWall, B.copperWall, B.thoriumWall },
			sizes = {
				B.copperWall,
				B.copperWallLarge,
				B.vault,
				B.coreFoundation,
				B.coreNucleus,
				B.container,
				B.router,
			},
		}
		for _, type_ in Vars.content:units() do
			local has = type_.constructor().components
			if has.BlockUnitComp or has.BuildingTetherComp then
				continue
			end
			local deadly = false
			for _, w in type_.weapons do
				deadly = deadly or w.shootOnDeath
			end
			for name, holds in
				{
					tanks = has.TankComp ~= nil,
					legged = has.LegsComp ~= nil,
					carriers = has.PayloadComp ~= nil,
					ground = not type_.flying and type_.allowedInPayloads,
					deadly = deadly,
					owned = type_.playerControllable,
				}
			do
				if holds then
					table.insert(of[name], type_)
				end
			end
		end
		for _, block in Vars.content:blocks() do
			if block.crushFragile and block.size == 1 then
				table.insert(of.fragile, block)
			end
		end
		row(END, #of.tanks, #of.legged, #of.carriers, #of.ground, #of.deadly, #of.owned, #of.fragile)
		for i = 0, 419 do
			row(OP, i)
			Time.clear()
			Groups.unit:each(function(u: any)
				u:remove()
			end)
			Groups.unit:clear()
			Groups.bullet:each(function(bullet: any)
				bullet:remove()
			end)
			local burning = {}
			for _, e in Groups.all do
				if e.components.FireComp or e.components.PuddleComp then
					table.insert(burning, e)
				end
			end
			for _, e in burning do
				e:remove()
			end
			startIds()
			Tmp.v1:setZero()
			local rules = Rules.new()
			Vars.state.rules = rules
			rules.unitCap = 1000
			clearing()
			local team = Team.get(rand:randomInt(1, 2))
			local other = if team == Team.sharded then Team.crux else Team.sharded
			gapCases[i % 7]({ rand = rand, team = team, other = other, rules = rules, of = of })
		end
		clearing()
		local _, low = Mathf.rand:getState(0)
		row(END, Num.int32(low))
		local bad = units.endLog(want)
		if bad ~= nil then
			error(bad, 0)
		end
	end)
end

-- What only a client sees, as VectorsEntities.looks has it.

local SEEN, HEARD, SHAKE, LOOP = 12, 13, 14, 15

local function heard(id: number): any
	return {
		id = id,
		at = function(_self: any, x: number, y: number, pitch: number, volume: number)
			row(HEARD, id, bits(x), bits(y), bits(pitch), bits(volume))
		end,
	}
end

-- Logs the effects there are, and ends them.
local function logEffects(type_: any)
	local found = {}
	for _, d in Groups.draw do
		if d.components.EffectStateComp then
			table.insert(found, d)
		end
	end
	for _, e in found do
		local c = e.color
		local id = if e.effect == type_.treadEffect then -1 else e.effect.id
		row(SEEN, id, table.unpack(values(e.x, e.y, e.rotation, e.lifetime, c.r, c.g, c.b, c.a)))
		local d = e.data
		if LegDestroyData.instanceOf(d) then
			local leg, base = bits(d.region == type_.legRegion), bits(d.region == type_.legBaseRegion)
			row(SEEN, bits(d.a.x), bits(d.a.y), bits(d.b.x), bits(d.b.y), leg, base)
		end
		e:remove()
	end
end

local function nothing() end

local STEPPERS = {
	"dagger",
	"fortress",
	"scepter",
	"reign",
	"vela",
	"atrax",
	"spiroct",
	"arkyid",
	"toxopid",
	"merui",
	"anthicus",
	"tecta",
	"stell",
	"precept",
	"conquer",
	"risso",
	"sei",
	"aegires",
}
local BUILDERS = { "poly", "alpha", "nova", "mega" }
local TEXTS = {
	"Hello, world!",
	"two\nlines",
	"a [red]marked[] word and enough others to be wrapped at a hundred",
	"x",
	"",
}

-- Steps, treads, wakes, and the end of legs.
local function runSteps(rand: any, want: any, list: any, types: { any })
	local rules = Vars.state.rules
	local wakes = 0
	for i = 0, #types * 6 - 1 do
		local type_ = types[i % #types + 1]
		clearing()
		rules.fog = i % 5 == 0
		local team = if rand:randomInt(2) == 0 then Team.sharded else Team.crux
		local px = rand:random(60, 340)
		local u = make(type_, team, px, rand:random(60, 340), rand)
		local way = Vec2.new():trns(rand:random(360), type_.speed)
		row(OP, i, type_.id, u.id, team.id, bits(u.x), bits(u.y))
		logEffects(type_)
		for j = 0, 89 do
			if not u:isAdded() then
				break
			end
			if j % 30 == 29 then
				way:setAngle(rand:random(360))
			end
			if rand:randomInt(5) > 0 then
				u:moveAt(way)
			end
			if u.components.WaterMoveComp then
				-- one that flies leaves no wake, and one that is added again starts a new one
				if i // #types % 3 == 1 and j >= 30 and j < 60 then
					u.elevation = 1
				end
				if i // #types % 3 == 2 and j == 40 then
					u:remove()
					u:add()
				end
			end
			Time.update()
			u:update()
			if u:isAdded() and j % 2 == 0 then
				u:move(way.x, way.y)
			end
			logEffects(type_)
			local _, state = Mathf.rand:getState(0)
			row(TILE, j, Num.int32(state))
			if u.components.WaterMoveComp and j % 15 == 14 then
				-- in fog the type draws nothing, and the wake is there still
				local fog, x, was = rules.fog, u.x, u.team
				rules.fog, u.team, u.x = true, Team.crux, if j % 30 == 29 then -100 else 100
				list:begin()
				Draw.reset()
				Draw.z(5)
				u:draw()
				wakes += 1
				local case = want.wakes[wakes]
				assert.equal({ i, j, bits(Draw.z()) }, case.at, `wake {wakes}`)
				assert.equal(drawn.difference(list, case.draws), nil, `wake {wakes}`)
				rules.fog, u.team, u.x = fog, was, x
			end
		end
		local _, low = Mathf.rand:getState(0)
		row(OP, bits(u:isAdded()), bits(u.x), bits(u.y), bits(u.health), Num.int32(low))
		rules.damageExplosions = rand:randomInt(1) == 0
		if u:isAdded() then
			u:destroy()
		end
		logEffects(type_)
		_, low = Mathf.rand:getState(0)
		row(OP, bits(u:isAdded()), Groups.all:size(), Num.int32(low))
	end
	assert.equal(wakes, #want.wakes)
	rules.fog, rules.damageExplosions = false, true
end

-- What a builder draws.
local function runBeams(rand: any, want: any, list: any, builders: { any }, own: any, hand: any)
	local B = Blocks :: any
	local rules = Vars.state.rules
	local blocks = { B.copperWall, B.titaniumWallLarge, B.itemBridge, B.copperWallLarge, B.thoriumWall }
	-- the cores went with the units' ends
	Vars.world:tile(12, 12):setBlock(B.coreShard, Team.sharded, 0)
	Vars.world:tile(37, 36):setBlock(B.coreShard, Team.crux, 0)
	for i = 0, 159 do
		clearing()
		local team = if rand:randomInt(3) == 0 then Team.crux else Team.sharded
		local px = rand:random(100, 300)
		local u = make(builders[i % #builders + 1], team, px, rand:random(100, 300), rand)
		if rand:randomInt(3) == 0 then
			u:setController(own)
		end
		rules.infiniteResources = rand:randomInt(4) == 0
		Vars.state:set(if rand:randomInt(6) == 0 then GameState.State.paused else GameState.State.playing)
		hand.matches = rand:randomInt(2) == 0
		Time.time = rand:random(1000)
		Time.globalTime = rand:random(1000)
		for _ = 1, rand:randomInt(3) do
			local block = blocks[rand:randomInt(#blocks - 1) + 1]
			local x = u:tileX() + rand:randomInt(-6, 6)
			local y = u:tileY() + rand:randomInt(-6, 6)
			local plan: any = if rand:randomInt(3) == 0
				then BuildPlan.new(x, y)
				else BuildPlan.new(x, y, rand:randomInt(3), block)
			local away = rand:randomInt(12)
			if away == 0 then
				plan.x += 60
			elseif away <= 2 then
				-- on the map, and mostly too far
				plan.x = if u:tileX() < 25 then 48 else 1
				plan.y = if u:tileY() < 25 then 48 else 1
			end
			u.plans:addLast(plan)
			if plan.block == B.itemBridge then
				local other = BuildPlan.new(x + 2, y, 0, B.itemBridge)
				plan.config = Point2.new(2, 0)
				u.plans:addLast(other)
			end
		end
		-- a site that is being built, under the first plan or the last one worked on
		local first = if u.plans.size == 0 then nil else u.plans:first()
		local site = first ~= nil
			and not first.breaking
			and rand:randomInt(2) == 0
			and Build.validPlace(first.block, u.team, first.x, first.y, first.rotation)
		if site then
			Build.beginPlace(u, first.block, u.team, first.x, first.y, first.rotation, nil)
		end
		u.updateBuilding = rand:randomInt(3) > 0
		u.buildAlpha = rand:random(1)
		local done: any = nil
		if rand:randomInt(2) ~= 0 then
			if rand:randomInt(1) == 0 and first ~= nil then
				done = first
			else
				local x = u:tileX() + rand:randomInt(-3, 3)
				done = BuildPlan.new(x, u:tileY() + rand:randomInt(-3, 3), 0, B.copperWall)
			end
		end
		if done ~= nil and done ~= first and rand:randomInt(2) == 0 then
			done.breaking = true
		end
		u.lastActive = done
		u.lastSize = rand:randomInt(1, 4)
		row(OP, i, u.id, u.plans.size, bits(site), bits(u:activelyBuilding()), bits(done == nil))
		list:begin()
		Draw.reset()
		Draw.z(5)
		u:drawBuilding()
		local case = want.beams[i + 1]
		local _, low = Mathf.rand:getState(0)
		assert.equal({ i, bits(Draw.z()), Num.int32(low) }, case.at, `beam {i}`)
		assert.equal(drawn.difference(list, case.draws), nil, `beam {i}`)
	end
	rules.infiniteResources = false
	Vars.state:set(GameState.State.playing)
	clearing()
end

-- Names, chat and pings.
local function runNames(rand: any, want: any, list: any, builders: { any }, own: any)
	local rules = Vars.state.rules
	local font: any = (Fonts :: any).outline
	local function text(): string
		return TEXTS[rand:randomInt(#TEXTS - 1) + 1]
	end
	for i = 0, 119 do
		clearing()
		local p: any = Player.create()
		p:setTeam(if rand:randomInt(2) == 0 then Team.crux else Team.sharded)
		p.name = if i % 20 == 19 then nil else text()
		local red, green = rand:random(1), rand:random(1)
		p.color:set(red, green, rand:random(1), 1)
		p.admin = rand:randomInt(1) == 0
		local px = rand:random(0, 400)
		local u = make(builders[i % #builders + 1], p.team, px, rand:random(0, 400), rand)
		if rand:randomInt(9) > 0 then
			p:setUnit(u)
		end
		p:set(f32(u.x + (if rand:randomInt(9) == 0 then 1000 else rand:random(5))), u.y)
		p.lastText = if rand:randomInt(3) == 0 then nil else text()
		p.textFadeTime = if rand:randomInt(2) == 0 then 0 else rand:random(1)
		p.typing = rand:randomInt(1) == 0
		p.pingTime = if rand:randomInt(2) > 0
			then 0
			elseif rand:randomInt(1) == 0 then rand:random(1)
			else rand:random(f32(0.95), 1)
		p.pingX = rand:random(400)
		p.pingY = rand:random(400)
		p.pingText = if rand:randomInt(1) == 0 then nil else text()
		Vars.player = if rand:randomInt(4) == 0 then p else own
		rules.fog = rand:randomInt(3) == 0
		rules.showOtherTeamPings = rand:randomInt(1) == 0
		Core.settings:put("playerchat", rand:randomInt(3) > 0)
		font:setUseIntegerPositions(rand:randomInt(1) == 0)
		Scl.setProduct(if rand:randomInt(1) == 0 then 1 else 1.5)
		Time.time = rand:random(1000)
		list:begin()
		Draw.reset()
		Draw.z(5)
		p:draw()
		local case = want.names[i + 1]
		local after = values(Draw.z(), p.pingTime, font:usesIntegerPositions(), font:getData().scaleX)
		local _, low = Mathf.rand:getState(0)
		table.insert(after, Num.int32(low))
		assert.equal({ i, table.unpack(after) }, case.at, `name {i}`)
		assert.equal(drawn.difference(list, case.draws), nil, `name {i}`)
		Vars.player = own
	end
	rules.fog, rules.showOtherTeamPings = false, false
	clearing()
end

-- A group that draws what the camera shows, and one that updates at its own rate.
local function runGroups(rand: any)
	local marks: any = EntityGroup.new(false, false)
	for _ = 1, 60 do
		local d: any = Decal.create()
		d.region = Core.atlas:find("wide")
		local x = rand:random(-300, 700)
		d:set(x, rand:random(-300, 700))
		marks:add(d)
	end
	for i = 0, 19 do
		local a = rand:random(400)
		Core.camera.position:set(a, rand:random(400))
		a = rand:random(500)
		Core.camera:resize(a, rand:random(500))
		row(OP, i)
		marks:draw(function(d: any)
			row(ASK, d.id)
		end)
	end
	local graphics: any = MockGraphics.new()
	graphics.frameId = 3
	Core.graphics = graphics
	Time.setInternalTime(0)
	Time.update()
	local fired = 0
	local ticking: any = EntityGroup.new(false, false)
	ticking:add({
		id = EntityGroup.nextId(),
		update = function()
			row(ASK, bits(Time.delta), bits(Time.time), fired)
			if fired % 3 == 0 then
				Time.run(4, function()
					row(EVENT, 9, bits(Time.time))
				end)
			end
			fired += 1
		end,
	})
	Time.setDeltaProvider(function(): number
		return 1.25
	end)
	for i = 0, 79 do
		graphics.deltaTime = if rand:randomInt(6) == 0 then rand:random(0.5) else rand:random(f32(0.04))
		if rand:randomInt(5) > 0 then
			graphics.frameId += 1
		end
		Time.update()
		if rand:randomInt(4) == 0 then
			Time.run(3, function()
				row(EVENT, 10, bits(Time.time))
			end)
		end
		if i % 4 < 3 then
			ticking:fixedUpdate(if i < 40 then 60 else 25)
		else
			ticking:fixedUpdate(100, 3)
		end
		row(OP, i, bits(Time.delta), bits(Time.time))
	end
end

function unitruns.looks()
	local want = entities.vectors("looks")
	local undo: { () -> () } = {}
	-- sets a field until the run is over
	local function set(on: any, name: string, value: any)
		local old = on[name]
		table.insert(undo, function()
			on[name] = old
		end)
		on[name] = value
	end
	local function run()
		-- an effect takes its next ID as it goes into a pool
		Pools.clear()
		local rand = Rand.new(SEED + 13000)
		makeMap(rand)
		Mathf.rand:setSeed(SEED + 13001)
		units.startLog(want.log)
		Time.clear()
		Time.time = 0
		Time.setInternalTime(0)
		Time.setDeltaProvider(function(): number
			return 1
		end)
		Time.update()
		set(Time, "globalTime", 0)
		local list = drawn.setup()
		Core.camera.position:set(200, 200)
		Core.camera:resize(700, 700)
		startIds()
		local atlas = Core.atlas
		local plain, wide, half = atlas:find("plain"), atlas:find("wide"), atlas:find("half")
		local floors = { recacheTile = nothing }
		local blocks = setmetatable({ floor = floors }, {
			__index = function(): any
				return nothing
			end,
		})
		set(Vars, "renderer", {
			enableEffects = true,
			showPings = true,
			blocks = blocks,
			minimap = { update = nothing },
			shake = function(_self: any, intensity: number, duration: number)
				row(SHAKE, bits(intensity), bits(duration))
			end,
			getDisplayScale = function(): number
				return 2.5
			end,
		})
		local hand: any = {
			matches = false,
			allPlans = function(): any
				return Seq.new()
			end,
			planMatches = function(self: any): boolean
				return self.matches
			end,
			drawBreaking = function(_self: any, plan: any)
				row(EVENT, 8, plan.x, plan.y, bits(plan.animScale))
			end,
		}
		set(Vars, "control", {
			input = hand,
			sound = {
				loop = function(_self: any, sound: any, pos: any, volume: number, pitch: number?)
					local id = if rawget(sound, "id") == nil then -1 else sound.id
					row(LOOP, id, bits(pos:getX()), bits(pos:getY()), bits(volume), bits(pitch or 1))
				end,
			},
		})
		set(Vars.fogControl, "fogField", {})
		set(Core, "settings", Settings.new())
		set(ConstructBlock, "lastPlayed", math.huge) -- no build sound is due
		Vars.headless = false
		local rules = Rules.new()
		Vars.state.rules = rules
		rules.unitCap = 1000
		local own: any = Player.create()
		own:setTeam(Team.sharded)
		Vars.player = own

		local sounds = 0
		local function nextSound(): any
			sounds += 1
			return heard(sounds)
		end
		local B = Blocks :: any
		for _, block in Vars.content:blocks() do
			if block:isFloor() and block.walkSound ~= Sounds.none then
				set(block, "walkSound", nextSound())
			end
			-- a floor's colour comes from its sprite: one in four has none here, and gives water's
			if block:isFloor() and block ~= B.air and (block == B.water or block.id % 4 ~= 0) then
				local id = block.id
				local red, green, blue = f32(id * 37 % 100 / 100), f32(id * 53 % 100 / 100), f32(id * 71 % 100 / 100)
				set(block, "mapColor", Color.new(red, green, blue))
			end
			-- the port draws the look of rubble and scorches from a source of its own
			if block.createRubble then
				set(block, "createRubble", false)
			end
		end
		local U = UnitTypes :: any
		local types, builders = {}, {}
		for i, name in STEPPERS do
			local type_ = U[name]
			types[i] = type_
			set(type_, "stepSound", nextSound())
			set(type_, "tankMoveSound", nextSound())
			set(type_, "legRegion", plain)
			set(type_, "legBaseRegion", wide)
			set(type_, "createScorch", false)
		end
		for i, name in BUILDERS do
			builders[i] = U[name]
		end
		runSteps(rand, want, list, types)

		set(Renderer, "bridgeOpacity", 0.75)
		for _, block in { B.copperWall, B.titaniumWallLarge, B.itemBridge, B.copperWallLarge, B.thoriumWall } do
			set(block, "fullIcon", half)
		end
		set(B.itemBridge, "bridgeRegion", plain)
		set(B.itemBridge, "arrowRegion", wide)
		runBeams(rand, want, list, builders, own, hand)

		set(Fonts, "outline", gamefonts.font("outline", want.font))
		set(Icon, "adminSmall", TextureRegionDrawable.new(half))
		runNames(rand, want, list, builders, own)
		runGroups(rand)
		local _, low = Mathf.rand:getState(0)
		row(END, Num.int32(low))
		local bad = units.endLog(want.log)
		if bad ~= nil then
			error(bad, 0)
		end
	end
	local batch, camera, atlas, graphics = Core.batch, Core.camera, Core.atlas, Core.graphics
	local scale = Scl.scl(1)
	play(function()
		local ok, err = pcall(run)
		for i = #undo, 1, -1 do
			undo[i]()
		end
		Scl.setProduct(scale)
		Draw.reset()
		Draw.z(0)
		Core.batch, Core.camera, Core.atlas, Core.graphics = batch, camera, atlas, graphics
		if not ok then
			error(err, 0)
		end
	end)
end

return unitruns
