--!strict
-- Rodustry: original file (GPL-3.0).
-- The AI controllers at work (src/core/entities/units/AIController.luau, src/core/ai/types/, src/core/ai/RtsAI.luau):
-- every type, on unit types and rules drawn at random, runs for a while on a small map whose buildings and units change
-- each tick. What it calls on its unit and every field it has are held to Java's, bit for bit
-- (tools/extract/VectorsAi.java, which draws the same case from the same seed).
--
-- A case's log is rows of ints, a float as its bits. Java's file has a hash over every row, and some rows in full, each
-- with the hash up to it, so a failure says where the two part.
--
-- The units and buildings are probes: what isn't ported yet (UnitComp) or stands apart (the indexer, the pathfinders) logs
-- its calls or answers from the draw, by the rules Java's file has.
local assert = require("../../assert")
local fs = require("@lune/fs")
local json = require("../../../tools/json")
local AIController = require("../../../src/core/entities/units/AIController")
local Angles = require("../../../src/core/arc/math/Angles")
local AssemblerAI = require("../../../src/core/ai/types/AssemblerAI")
local BaseTurret = require("../../../src/core/world/blocks/defense/turrets/BaseTurret")
local Block = require("../../../src/core/world/Block")
local BlockFlag = require("../../../src/core/world/meta/BlockFlag")
local BlockStatus = require("../../../src/core/world/meta/BlockStatus")
local Blocks = require("../../../src/core/content/Blocks")
local BoostAI = require("../../../src/core/ai/types/BoostAI")
local BuildPlan = require("../../../src/core/entities/units/BuildPlan")
local Build = require("../../../src/core/world/Build")
local BuilderAI = require("../../../src/core/ai/types/BuilderAI")
local Building = require("../../../src/core/entities/Building")
local CargoAI = require("../../../src/core/ai/types/CargoAI")
local CommandAI = require("../../../src/core/ai/types/CommandAI")
local ConstructBlock = require("../../../src/core/world/blocks/ConstructBlock")
local ControlPathfinder = require("../../../src/core/ai/ControlPathfinder")
local CoreBlock = require("../../../src/core/world/blocks/storage/CoreBlock")
local DefenderAI = require("../../../src/core/ai/types/DefenderAI")
local EventType = require("../../../src/core/game/EventType")
local Events = require("../../../src/core/arc/Events")
local FlyingAI = require("../../../src/core/ai/types/FlyingAI")
local FlyingFollowAI = require("../../../src/core/ai/types/FlyingFollowAI")
local EntityGroup = require("../../../src/core/entities/EntityGroup")
local Geometry = require("../../../src/core/arc/math/geom/Geometry")
local GroundAI = require("../../../src/core/ai/types/GroundAI")
local Groups = require("../../../src/core/gen/Groups")
local HitboxComp = require("../../../src/core/entities/comp/HitboxComp")
local HugAI = require("../../../src/core/ai/types/HugAI")
local Item = require("../../../src/core/type/Item")
local ItemModule = require("../../../src/core/world/modules/ItemModule")
local ItemStack = require("../../../src/core/type/ItemStack")
local ItemsComp = require("../../../src/core/entities/comp/ItemsComp")
local JavaEnum = require("../../../src/core/java/JavaEnum")
local LUnitControl = require("../../../src/core/logic/LUnitControl")
local LogicAI = require("../../../src/core/ai/types/LogicAI")
local Mathf = require("../../../src/core/arc/math/Mathf")
local MinerAI = require("../../../src/core/ai/types/MinerAI")
local MissileAI = require("../../../src/core/ai/types/MissileAI")
local Num = require("../../../src/core/java/Num")
local Pathfinder = require("../../../src/core/ai/Pathfinder")
local PosComp = require("../../../src/core/entities/comp/PosComp")
local Position = require("../../../src/core/arc/math/geom/Position")
local PrebuildAI = require("../../../src/core/ai/types/PrebuildAI")
local QuadTree = require("../../../src/core/arc/math/geom/QuadTree")
local Queue = require("../../../src/core/arc/struct/Queue")
local Rand = require("../../../src/core/arc/math/Rand")
local Rect = require("../../../src/core/arc/math/geom/Rect")
local RepairAI = require("../../../src/core/ai/types/RepairAI")
local RtsAI = require("../../../src/core/ai/RtsAI")
local Rules = require("../../../src/core/game/Rules")
local Seq = require("../../../src/core/arc/struct/Seq")
local SuicideAI = require("../../../src/core/ai/types/SuicideAI")
local Team = require("../../../src/core/game/Team")
local Teams = require("../../../src/core/game/Teams")
local Tile = require("../../../src/core/world/Tile")
local Time = require("../../../src/core/arc/util/Time")
local UnitCommand = require("../../../src/core/ai/UnitCommand")
local BuildPayload = require("../../../src/core/world/blocks/payloads/BuildPayload")
local UnitPayload = require("../../../src/core/world/blocks/payloads/UnitPayload")
local UnitStance = require("../../../src/core/ai/UnitStance")
local Units = require("../../../src/core/entities/Units")
local Vars = require("../../../src/core/Vars")
local Vec2 = require("../../../src/core/arc/math/geom/Vec2")
local World = require("../../../src/core/core/World")

local Call = require("../../../src/core/gen/Call")
local Camera = require("../../../src/core/arc/graphics/Camera")
local Core = require("../../../src/core/arc/Core")
local GameState = require("../../../src/core/core/GameState")
local InputHandler = require("../../../src/core/input/InputHandler")
local IntSeq = require("../../../src/core/arc/struct/IntSeq")
local Items = require("../../../src/core/content/Items")
local JavaString = require("../../../src/core/java/JavaString")
local LiquidModule = require("../../../src/core/world/modules/LiquidModule")
local LiquidStack = require("../../../src/core/type/LiquidStack")
local Liquids = require("../../../src/core/content/Liquids")
local Point2 = require("../../../src/core/arc/math/geom/Point2")
local Administration = require("../../../src/core/net/Administration")
local ValidateException = require("../../../src/core/net/ValidateException")
local Net = require("../../../src/core/net/Net")
local Obj = require("../../../src/core/java/Obj")
local Settings = require("../../../src/core/arc/Settings")
local Pools = require("../../../src/core/arc/util/pooling/Pools")
local f32 = Num.f32
local scratch = buffer.create(4)

-- A float's bits, with one NaN, as Float.floatToIntBits gives them; a boolean is 0 or 1.
local function bits(v: any): number
	if type(v) == "boolean" then
		return if v then 1 else 0
	elseif v ~= v then
		return 0x7fc00000
	end
	buffer.writef32(scratch, 0, v)
	return buffer.readi32(scratch, 0)
end

-- What a row is: its first value.
local MOVE, MOVEAT, LOOK, CALL, UNIT, MOUNT, FIELDS, OTHER, DRAWS = 1, 2, 3, 4, 5, 6, 7, 8, 9
local EVENT, EFFECT, REMOTE, STATE, HOST = 10, 11, 12, 13, 14

type Log = { hash: number, rows: number, kept: { [number]: { any } }, bad: string? }

local log: Log = nil :: any

local function mul32(a: number, b: number): number
	local low = bit32.band(a, 0xffff) * b
	local high = bit32.band(bit32.rshift(a, 16) * b, 0xffff)
	return bit32.band(low + high * 65536, 0xffffffff)
end

-- Each value is an int already: floats and booleans go through bits first.
local function rowOf(values: { number })
	local hash = log.hash
	for _, value in values do
		buffer.writei32(scratch, 0, value)
		for b = 0, 3 do
			hash = mul32(bit32.bxor(hash, buffer.readu8(scratch, b)), 0x01000193)
		end
	end
	log.hash = hash
	local want = log.kept[log.rows]
	if want ~= nil and log.bad == nil then
		if table.concat(want[3], ",") ~= table.concat(values, ",") then
			log.bad = `row {log.rows}: expected {table.concat(want[3], ",")}\n      got {table.concat(values, ",")}`
		elseif bit32.band(want[2], 0xffffffff) ~= hash then
			log.bad = `a row before row {log.rows}, after the last one kept`
		end
	end
	log.rows += 1
end

local function row(...: number)
	rowOf({ ... })
end

local function startLog(want: any)
	log = { hash = 0x811c9dc5, rows = 0, kept = {}, bad = nil }
	for _, kept in want.kept do
		log.kept[kept[1]] = kept
	end
end

local function endLog(want: any): string?
	if log.bad == nil and (log.rows ~= want.rows or log.hash ~= bit32.band(want.hash, 0xffffffff)) then
		return `{log.rows} rows of {want.rows}, and the hash differs after the last one kept`
	end
	return log.bad
end

-- The case at hand.
local pass = 0
local units: { any } = {}
local builds: { any } = {}
local players: { any } = {}
local size = 40

local function code(v: any): number
	if v == nil then
		return -1
	elseif v.probe == "unit" then
		return 100 + v.index
	elseif v.probe == "build" then
		return 200 + v.index
	elseif v.probe == "player" then
		return 300 + v.index
	elseif getmetatable(v) == Tile then
		return v:pos()
	elseif Item.instanceOf(v) then
		return 1000 + v.id
	elseif Block.instanceOf(v) then
		return 2000 + v.id
	elseif UnitCommand.instanceOf(v) then
		return 3000 + v.id
	elseif getmetatable(v) == Teams.BlockPlan then
		return 4000 + v.x
	end
	return 1
end

-- The unit probe: what VectorsAi's unit probes replace, and upstream's own short methods.
local Probe: any = { probe = "unit" }
Probe.__index = Probe
for name, method in Position :: any do
	if type(method) == "function" then
		Probe[name] = method
	end
end
for _, name in { "hitboxTile", "updateLastPosition" } do
	Probe[name] = (HitboxComp :: any)[name]
end
for _, name in { "set", "tileX", "tileY", "getX", "getY", "tileOn" } do
	Probe[name] = (PosComp :: any)[name]
end
for _, name in { "item", "clearItem", "acceptsItem", "hasItem", "addItem", "maxAccepted" } do
	Probe[name] = (ItemsComp :: any)[name]
end

local function moved(unit: any, what: number, v: any)
	row(what, bits(v.x), bits(v.y))
	local x, y = f32(unit.x + v.x), f32(unit.y + v.y)
	unit.vel:set(v)
	unit:set(x, y)
end

function Probe.itemCapacity(self: any): number
	return self.type.itemCapacity
end
function Probe.speed(self: any): number
	return self.speedNow
end
function Probe.prefRotation(self: any): number
	return self.pref
end
function Probe.movePref(self: any, v: any)
	moved(self, MOVE, v)
end
function Probe.moveAt(self: any, v: any)
	moved(self, MOVEAT, v)
end
function Probe.lookAt(self: any, a: any, b: number?)
	local angle: number = if type(a) == "table" or b ~= nil then self:angleTo(a, b) else a
	row(LOOK, self.index, bits(angle))
	self.rotation = Angles.moveToward(self.rotation, angle, 20)
end
function Probe.wobble(_self: any)
	row(CALL, 1)
end
function Probe.updateBoosting(_self: any, boost: boolean, event: boolean?)
	row(CALL, 2, bits(boost), bits(event == true))
end
function Probe.kill(_self: any)
	row(CALL, 3)
end
function Probe.aim(self: any, a: any, b: number?)
	local x, y = a, b
	if type(a) == "table" then
		x, y = a:getX(), a:getY()
	end
	row(CALL, 4, bits(x), bits(y))
	self.aimX = x
	self.aimY = y
end
function Probe.controlWeapons(_self: any, rotate: boolean, shoot: boolean?)
	row(CALL, 5, bits(rotate), bits(if shoot == nil then rotate else shoot))
end
function Probe.resetController(_self: any)
	row(CALL, 6)
end
function Probe.clearBuilding(self: any)
	row(CALL, 7)
	self.plans:clear()
end
function Probe.addBuild(self: any, plan: any)
	row(CALL, 8, plan.x, plan.y, plan.rotation, plan.block.id)
	self.plans:addLast(plan)
end
function Probe.remove(_self: any)
	row(CALL, 9)
end
function Probe.removeBuild(self: any, x: number, y: number, breaking: boolean)
	row(CALL, 14, self.index, x, y, bits(breaking))
end
function Probe.add(self: any)
	row(CALL, 15, self.index, bits(self.x), bits(self.y), bits(self.rotation), bits(self.spawnedByCore), self.team.id)
end
function Probe.isAdded(self: any): boolean
	return self.added
end
function Probe.isValid(self: any): boolean
	return self.added and not self.dead
end
function Probe.targetable(self: any, _targeter: any): boolean
	return self.targetableNow
end
function Probe.inFogTo(_self: any, _viewer: any): boolean
	return false
end
function Probe.onSolid(self: any): boolean
	return self.solid
end
function Probe.canLand(self: any): boolean
	return self.land
end
function Probe.canPass(self: any, x: number, y: number): boolean
	return math.fmod(x * 7 + y * 13 + self.pass, 4) ~= 0
end
function Probe.isPathImpassable(self: any, x: number, y: number): boolean
	return math.fmod(x * 5 + y * 3 + self.pass, 5) == 0
end
function Probe.validMine(self: any, tile: any): boolean
	return tile ~= nil and (tile.x + tile.y + self.pass) % 3 ~= 0
end
function Probe.canMine(self: any, item: any): boolean
	if item ~= nil then
		return self.type.mineTier >= item.hardness
	end
	return self.mines
end
function Probe.canBuild(self: any): boolean
	return self.builds
end
function Probe.activelyBuilding(self: any): boolean
	return self.builds and self.plans.size > 0
end
function Probe.isBuilding(self: any): boolean
	return self.plans.size ~= 0
end
function Probe.buildPlan(self: any): any
	return if self.plans.size == 0 then nil else self.plans:first()
end
function Probe.floorOn(self: any): any
	return self.floorNow
end
function Probe.buildOn(self: any): any
	return self.on
end
function Probe.core(self: any): any
	return self.coreNow
end
function Probe.closestCore(self: any): any
	return self.coreNow
end
function Probe.closestEnemyCore(self: any): any
	return self.enemyCore
end
-- PayloadComp's, on the one kind that has it.
function Probe.hasPayload(self: any): boolean
	return self.payloads.size > 0
end
function Probe.dropLastPayload(self: any): boolean
	row(CALL, 10, bits(self.x), bits(self.y))
	if self.land and self.payloads:any() then
		self.payloads:pop()
	end
	return true
end
function Probe.canPickup(self: any, what: any): boolean
	return self.pick and (what.probe == "build" or self.payloads.size < 3)
end
function Probe.canPickupPayload(self: any, _payload: any): boolean
	return self.pick
end
function Probe.pickup(self: any, what: any)
	row(CALL, if what.probe == "unit" then 11 else 12, code(what))
	if what.probe == "unit" then
		self.payloads:add(UnitPayload.new(what))
	end
end
function Probe.addPayload(self: any, payload: any)
	row(CALL, 13)
	self.payloads:add(payload)
end
-- UnitComp's own short methods.
function Probe.isGrounded(self: any): boolean
	return self.elevation < f32(0.001)
end
function Probe.isFlying(self: any): boolean
	return self.elevation >= f32(0.09)
end
function Probe.checkTarget(self: any, air: boolean, ground: boolean): boolean
	return (self:isGrounded() and ground) or (self:isFlying() and air)
end
function Probe.canTarget(self: any, other: any): boolean
	return other ~= nil and other:checkTarget(self.type.targetAir, self.type.targetGround)
end
function Probe.isPlayer(self: any): boolean
	return self.controller.probe == "player"
end
function Probe.physicSize(self: any): number
	return f32(self.hitSize * f32(0.7))
end
function Probe.hasWeapons(self: any): boolean
	return self.type:hasWeapons()
end
function Probe.range(self: any): number
	return self.type.maxRange
end
function Probe.moving(self: any): boolean
	return not self.vel:isZero(f32(0.01))
end
function Probe.collisionLayer(self: any): number
	if self.type.allowLegStep and self.type.legPhysicsLayer then
		return 1
	end
	return if self:isGrounded() then 0 else 2
end
function Probe.isAI(self: any): boolean
	return AIController.instanceOf(self.controller)
end
function Probe.isMissile(self: any): boolean
	return self.components.TimedKillComp == true
end
function Probe.playerControllable(self: any): boolean
	return self.type.playerControllable
end
function Probe.isCommandable(self: any): boolean
	return CommandAI.instanceOf(self.controller)
end
function Probe.command(self: any): any
	assert.truthy(self:isCommandable())
	return self.controller
end
function Probe.setController(self: any, next: any)
	self.controller = next
	if next.unit ~= self then
		next:setUnit(self)
	end
end
function Probe.hitbox(self: any, rect: any)
	rect:setCentered(self.x, self.y, self.hitSize, self.hitSize)
end

-- The building probes: the building classes the AI asks for by name, which aren't ported yet, among them.
local BuildProbe: any = setmetatable({ probe = "build" }, Building)
BuildProbe.__index = BuildProbe
for name, method in Position :: any do
	if type(method) == "function" then
		BuildProbe[name] = method
	end
end
for _, name in { "set", "getX", "getY" } do
	BuildProbe[name] = (PosComp :: any)[name]
end

function BuildProbe.isValid(self: any): boolean
	return self.valid
end
function BuildProbe.hitSize(self: any): number
	return self.block.size * 8
end
function BuildProbe.status(self: any): any
	return self.statusNow
end
function BuildProbe.acceptStack(self: any, _item: any, amount: number, _source: any): number
	return math.min(amount, self.accept)
end
function BuildProbe.handleStack(self: any, item: any, amount: number, _source: any)
	row(CALL, 20, self.index, item.id, amount)
end
function BuildProbe.removeStack(self: any, item: any, amount: number): number
	row(CALL, 21, self.index, item.id, amount)
	return amount
end
function BuildProbe.getPayload(self: any): any
	return self.payloadNow
end
function BuildProbe.takePayload(self: any): any
	row(CALL, 22, self.index)
	return self.payloadNow
end
function BuildProbe.canPickup(self: any): boolean
	return self.pick
end
function BuildProbe.canControlSelect(self: any, _unit: any): boolean
	return self.select
end
function BuildProbe.acceptPayload(self: any, _source: any, _payload: any): boolean
	return self.acceptPay
end
function BuildProbe.handlePayload(self: any, _source: any, _payload: any)
	row(CALL, 23, self.index)
end
function BuildProbe.findClosestEdge(self: any, _to: any, _solid: any): any
	return self.edge
end
function BuildProbe.isPayload(self: any): boolean
	return self.packed
end
function BuildProbe.updateLastAccess(self: any, player: any)
	row(CALL, 24, self.index, code(player))
end
function BuildProbe.configured(self: any, unit: any, value: any)
	row(CALL, 25, self.index, code(unit), if value == nil then -1 else value)
end
function BuildProbe.updateProximity(self: any)
	row(CALL, 26, self.index)
end
function BuildProbe.noSleep(self: any)
	row(CALL, 27, self.index)
end
function BuildProbe.onControlSelect(self: any, unit: any)
	row(CALL, 28, self.index, code(unit))
end
function BuildProbe.onCommand(self: any, target: any)
	row(CALL, 29, self.index, bits(target.x), bits(target.y))
end
function BuildProbe.isCommandable(self: any): boolean
	return self.select
end
function BuildProbe.canBeReplaced(self: any, other: any): boolean
	return other:canReplace(self.block)
end
function BuildProbe.range(self: any): number
	return self.rangeNow
end
function BuildProbe.estimateDps(self: any): number
	return self.dps
end
function BuildProbe.hitbox(self: any, rect: any)
	rect:setCentered(self.x, self.y, self.block.size * 8, self.block.size * 8)
end

local function buildClass(): any
	local class: any = setmetatable({}, BuildProbe)
	class.__index = class
	return class
end
local PlayerProbe: any = { probe = "player" }
PlayerProbe.__index = PlayerProbe
for name, method in Position :: any do
	if type(method) == "function" then
		PlayerProbe[name] = method
	end
end
function PlayerProbe.getX(self: any): number
	return self.x
end
function PlayerProbe.getY(self: any): number
	return self.y
end
function PlayerProbe.unit(self: any): any
	return self.of
end
function PlayerProbe.dead(self: any): boolean
	return self.gone
end
function PlayerProbe.isBuilder(self: any): boolean
	return self.of:canBuild()
end
function PlayerProbe.setUnit(self: any, unit: any)
	row(CALL, 17, self.index, code(unit))
	self.of = unit
end
function PlayerProbe.clearUnit(self: any)
	row(CALL, 18, self.index)
end
function PlayerProbe.checkSpawn(self: any)
	row(CALL, 19, self.index)
end
function PlayerProbe.bestCore(_self: any): any
	return if pass % 3 == 0 then nil else builds[pass % 2 + 1]
end
function PlayerProbe.isLocal(self: any): boolean
	return Vars.player == self
end
function PlayerProbe.coloredName(self: any): string
	return `player {self.index}`
end

local CoreProbe, TurretProbe, ConstructProbe = buildClass(), buildClass(), buildClass()

-- What decides whether a raycast hits something: on a map of no size it does at once, and elsewhere the only obstacle is
-- the water the map lacks, for a naval unit.
local function obstacles(near: boolean)
	Pathfinder.wwidth = if near then 0 else size
	Pathfinder.wheight = if near then 0 else size
end

-- The indexer, the pathfinders and the spawner answer by VectorsAi's rules.
local indexer: any = {}
local function flagged(of: (any) -> boolean, ordinal: number): any
	local out = Seq.new()
	for _, b in builds do
		if of(b.team) and (b.index + ordinal + pass) % 3 == 0 then
			out:add(b)
		end
	end
	return out
end
function indexer.getEnemy(_self: any, team: any, flag: any): any
	if flag == BlockFlag.turret then
		local out = Seq.new()
		for i = 3, 4 do
			if builds[i].team ~= team then
				out:add(builds[i])
			end
		end
		return out
	end
	return flagged(function(t: any): boolean
		return t ~= team
	end, flag.ordinal)
end
function indexer.getFlagged(_self: any, team: any, flag: any): any
	if flag ~= BlockFlag.unitCargoUnloadPoint then
		return flagged(function(t: any): boolean
			return t == team
		end, flag.ordinal)
	end
	return if pass % 5 == 0 then Seq.new() else Seq.with(builds[11], builds[12])
end
function indexer.getDamaged(_self: any, team: any): any
	return flagged(function(t: any): boolean
		return t == team
	end, 1)
end
function indexer.findEnemyTile(
	_self: any,
	team: any,
	x: number,
	y: number,
	range: number,
	_priority: any,
	pred: (any) -> boolean
): any
	local best: any = nil
	for _, b in builds do
		if b.team ~= team and b:within(x, y, range) and b:isValid() and pred(b) then
			if best == nil or b:dst2(x, y) < best:dst2(x, y) then
				best = b
			end
		end
	end
	return best
end
function indexer.getAllPresentOres(_self: any): any
	return Vars.content:items():select(function(item: any)
		return item.id < 7
	end)
end
function indexer.hasOre(_self: any, item: any): boolean
	return (item.id + pass) % 2 == 0
end
function indexer.hasWallOre(_self: any, item: any): boolean
	return (item.id + pass) % 3 == 0
end
-- (x, y, item) and (unit, item).
local function oreArgs(a: any, b: any, c: any): (number, number, any)
	if type(a) == "table" then
		return a.x, a.y, b
	end
	return a, b, c
end
function indexer.findClosestOre(_self: any, a: any, b: any, c: any): any
	local x, y, item = oreArgs(a, b, c)
	if (item.id + pass) % 4 == 0 then
		return nil
	end
	return Vars.world:tile((Num.toInt(f32(x / 8)) + pass) % size, (Num.toInt(f32(y / 8)) + item.id) % size)
end
function indexer.findClosestWallOre(_self: any, a: any, b: any, c: any): any
	local x, y, item = oreArgs(a, b, c)
	if (item.id + pass) % 5 == 0 then
		return nil
	end
	return Vars.world:tile((Num.toInt(f32(x / 8)) - pass) % size, (Num.toInt(f32(y / 8)) - item.id) % size)
end

local pathfinder: any = { tiles = buffer.create(size * size * 4) }
function pathfinder.getField(_self: any, team: any, cost: number, kind: number): any
	return {
		getNextTileInt = function(_: any, from: any, avoidance: number): any
			local avoids = if avoidance == 0 then 0 else 1
			row(CALL, 30, team.id * 100 + cost * 10 + kind, avoids)
			local p = Geometry.d8(from.x * 3 + from.y * 5 + pass + avoids)
			if (from.x + from.y + pass) % 7 == 0 then
				return from
			end
			local to = Vars.world:tile(from.x + p.x, from.y + p.y)
			return if to == nil then from else to
		end,
	}
end

local controlPath: any = {}
function controlPath.getPathPosition(_self: any, unit: any, to: any, main: any): any
	main = if main == nil then to else main
	row(CALL, 31, bits(to.x), bits(to.y), bits(main.x), bits(main.y))
	local dest = Vec2.new()
	if pass % 2 == 0 then
		dest:set(to)
	else
		dest:set((unit:tileX() + (if pass % 5 == 0 then 0 else 1)) * 8, unit:tileY() * 8)
	end
	return {
		unreachable = pass == 3,
		move = pass % 4 ~= 0,
		next = if pass % 3 == 0 then nil else Vars.world:tile((unit:tileX() + 1) % size, unit:tileY() % size),
		dest = dest,
	}
end

local spawner: any = {}
function spawner.getSpawns(_self: any): any
	return if pass % 4 == 0 then Seq.new() else Seq.with(Vars.world:tile(5, 5), Vars.world:tile(30, 20))
end

-- Teams.updateTeamStats, for what the AI reads.
local function updateTeams()
	local present = Vars.state.teams.present
	present:clear()
	for _, team in { Team.derelict, Team.sharded, Team.crux } :: { any } do
		local data = team:data()
		data.units:clear()
		data:tree():clear()
		for _, u in units do
			if u.team == team then
				data:tree():insert(u)
				data.units:add(u)
			end
		end
		if data.units.size > 0 then
			present:add(data)
		end
	end
end

-- The case's units as Groups.unit, a group of their own.
local function groupUnits()
	local group = EntityGroup.new(true, true, function(u: any, pos: number)
		u.index__unit = pos
	end)
	group:resize(-250, -250, size * 8 + 500, size * 8 + 500)
	for _, u in units do
		group:add(u)
	end
	Groups.unit = group
end

local function at(rand: any): any
	local x = rand:randomInt(size - 1)
	local y = rand:randomInt(size - 1)
	return Vars.world:tile(x, y)
end

-- Tile.solid with a building on the tile is the world lane's: these have none that opens.
local function solid(tile: any): boolean
	return tile.blockField.solid or tile.floorField.solid
end

local function makeWorld(seed: number)
	local rand = Rand.new(seed)
	local tiles = Vars.world:resize(size, size)
	for y = 0, size - 1 do
		for x = 0, size - 1 do
			local wall = if rand:randomInt(9) == 0 then Blocks.stoneWall else Blocks.air
			local tile: any = Tile.new(x, y)
			tile.floorField = Blocks.stone
			tile.blockField = wall
			tiles:set(x, y, tile)
		end
	end
	Vars.indexer = indexer
	Vars.pathfinder = pathfinder
	Vars.controlPath = controlPath
	Vars.spawner = spawner
end

local BLOCKS = {
	"core-shard",
	"core-shard",
	"duo",
	"duo",
	"copper-wall",
	"conveyor",
	"combustion-generator",
	"silicon-smelter",
	"conduit",
	"build1",
	"unit-cargo-unload-point",
	"unit-cargo-unload-point",
	"battery",
	"additive-reconstructor",
}

local function makeBuilds(rand: any, own: any)
	builds = {}
	for n, name in BLOCKS do
		local i = n - 1
		local block = Vars.content:block(name) :: any
		local class = if i < 2
			then CoreProbe
			elseif i < 4 then TurretProbe
			elseif i == 9 then ConstructProbe
			else BuildProbe
		local b: any = setmetatable({}, class);
		(Building :: any).construct(b, block)
		local tile
		repeat
			tile = at(rand)
		until tile.build == nil
		b.index = i
		b.block = block
		b.tile = tile
		if i == 0 then
			b.team = Team.sharded
		elseif i == 1 then
			b.team = Team.crux
		elseif i == 10 or i == 11 then
			b.team = own
		else
			b.team = if rand:randomInt(1) == 0 then Team.sharded else Team.crux
		end
		b:set(f32(tile:worldx() + block.offset), f32(tile:worldy() + block.offset))
		b.health = rand:random(50, 900)
		b.maxHealth = b.health
		b.id = 500 + i
		b.rangeNow = rand:random(60, 200)
		b.dps = rand:random(30)
		b.valid = true
		b.accept = 0
		b.pick, b.select, b.acceptPay, b.packed = false, false, false, false
		b.statusNow = BlockStatus.active
		b.items = if i < 2 or i == 6 or i == 7 then ItemModule.new() else nil
		if i == 9 then
			b.current = Blocks.conveyor
			b.buildCost = rand:random(10, 400)
		end
		b.item = nil
		b.stale = false
		tile.build = b
		b.under = tile.blockField
		tile.solid = solid
		tile.blockField = block
		builds[n] = b
	end
end

local function clearBuilds()
	for _, b in builds do
		b.tile.build = nil
		b.tile.solid = nil
		b.tile.blockField = b.under
	end
end

local KINDS = { "", "MechComp", "TimedKillComp", "PayloadComp", "WaterMoveComp" }

local function makeUnit(kind: number, index: number, type: any, team: any, rand: any): any
	local u: any = setmetatable({
		index = index,
		pass = 0,
		speedNow = 1,
		pref = 0,
		added = true,
		targetableNow = true,
		solid = false,
		land = false,
		mines = false,
		builds = false,
		pick = false,
		floorNow = Blocks.stone,
		id = 1000 + index,
		type = type,
		team = team,
		hitSize = type.hitSize,
		vel = Vec2.new(),
		lastX = 0,
		lastY = 0,
		deltaX = 0,
		deltaY = 0,
		dead = false,
		isShooting = false,
		aimX = 0,
		aimY = 0,
		hasTarget = false,
		updateBuilding = true,
		stack = ItemStack.new(),
		plans = Queue.new(1),
		mounts = {},
		flag = 0,
		time = 0,
		payloads = Seq.new(),
	}, Probe)
	u.components = { UnitComp = true, HealthComp = true, TeamComp = true, VelComp = true, HitboxComp = true }
	u.components[KINDS[kind + 1]] = true
	if kind == 3 then
		u.components.BuildingTetherComp = true
	end
	u.maxHealth = rand:random(20, 2000)
	u.health = u.maxHealth
	for i = 0, type.weapons.size - 1 do
		local weapon = type.weapons:get(i)
		u.mounts[i + 1] = weapon.mountType(weapon)
	end
	u.x = rand:random(size * 8)
	u.y = rand:random(size * 8)
	u.rotation = rand:random(360)
	u.elevation = rand:randomInt(1)
	return u
end

local function makeRules(rand: any)
	local rules: any = Rules.new()
	rules.waves = rand:randomInt(1) == 0
	rules.randomWaveAI = rand:randomInt(2) == 0
	rules.pvp = rand:randomInt(5) == 0
	rules.dropZoneRadius = rand:random(20, 120)
	rules.infiniteResources = rand:randomInt(1) == 0
	rules.buildCostMultiplier = rand:random(0.5, 2)
	rules.unitCap = rand:randomInt(20)
	local crux = rules.teams:get(Team.crux)
	crux.prebuildAi = rand:randomInt(3) == 0
	crux.buildAi = rand:randomInt(3) == 0
	crux.rtsAi = rand:randomInt(3) == 0
	Vars.state.rules = rules
	Vars.state.wave = rand:randomInt(1, 30)
	Vars.state.teams = Teams.new()
end

local TYPES = {
	"dagger",
	"fortress",
	"nova",
	"quasar",
	"crawler",
	"atrax",
	"flare",
	"horizon",
	"zenith",
	"mono",
	"poly",
	"mega",
	"quad",
	"risso",
	"retusa",
	"alpha",
	"stell",
	"elude",
	"avert",
	"evoke",
	"disrupt-missile",
	"scathe-missile",
}
local TYPE_FLIPS = {
	"omniMovement",
	"rotateMoveFirst",
	"faceTarget",
	"circleTarget",
	"singleTarget",
	"autoDropBombs",
	"canBoost",
	"flying",
	"targetAir",
	"targetGround",
	"targetUnderBlocks",
	"wobble",
	"mineWalls",
	"mineFloor",
	"boostWhenMining",
	"boostWhenBuilding",
	"naval",
	"autoFindTarget",
	"allowedInPayloads",
}
local WEAPON_FLIPS = { "controllable", "aiControllable", "noAttack" }
local DELTAS = { 1, 1, 0.5, 1.75, 3, 5 }
local TEAMS: { any } = { Team.sharded, Team.crux, Team.crux, Team.sharded, Team.derelict }
local PLANNED = { "conveyor", "conduit", "junction", "titanium-conveyor", "liquid-router", "cultivator" }

-- Draws one of a list.
local function pick(rand: any, from: { any }): any
	return from[rand:randomInt(#from - 1) + 1]
end

local function choose(rand: any, from: { string }, odds: number): { string }
	local out = {}
	for _, name in from do
		if rand:randomInt(odds) == 0 then
			table.insert(out, name)
		end
	end
	return out
end

-- Flips some of an object's boolean fields; the same call undoes it.
local function flip(on: any, names: { string })
	for _, name in names do
		assert.equal(type(on[name]), "boolean", name)
		on[name] = not on[name]
	end
end

local function someone(rand: any): any
	local i = rand:randomInt(1, #units + #builds - 1)
	return if i < #units then units[i + 1] else builds[i - #units + 1]
end

local function delta(rand: any, scale: number)
	local by = pick(rand, DELTAS) * scale
	Time.setDeltaProvider(function()
		return by
	end)
	Time.update()
end

-- The world's changes in one tick.
local function step(rand: any)
	local function one(odds: number): boolean
		return rand:randomInt(odds) == 0
	end
	delta(rand, 1)
	pass = rand:randomInt(11)
	local unit = units[1]
	local statuses = JavaEnum.values(BlockStatus) :: { any }
	for _, b in builds do
		if not one(5) then
			continue
		end
		b.valid = not one(6)
		b.statusNow = statuses[rand:randomInt(3) + 1]
		b.accept = if one(3) then 0 else rand:randomInt(1, 40)
		b.pick = one(1)
		b.select = one(1)
		b.acceptPay = one(1)
		b.packed = one(7)
		b.edge = if one(2) then nil else at(rand)
		b.payloadNow = if one(1) then nil else UnitPayload.new(units[3])
		if b.items ~= nil then
			local item = Vars.content:item(rand:randomInt(6))
			b.items:set(item, if one(3) then 0 else rand:randomInt(400))
		end
	end
	for i, u in units do
		if i > 1 and one(3) then
			local x = f32(unit.x + rand:range(120))
			u:set(x, f32(unit.y + rand:range(120)))
		end
		if not one(5) then
			continue
		end
		u.pass = rand:randomInt(11)
		u.added = i == 1 or not one(8)
		u.targetableNow = not one(8)
		u.solid = one(3)
		u.land = one(1)
		u.mines = not one(8)
		u.builds = (i == 1 or i > 4) and not one(3)
		u.pick = not one(2)
		u.speedNow = rand:random(f32(0.2), 3)
		u.pref = rand:random(360)
		u.coreNow = if one(4) then nil else builds[1]
		u.enemyCore = if one(3) then nil else builds[2]
		u.floorNow = if one(3) then Blocks.deepwater elseif one(3) then Blocks.slag else Blocks.stone
		u.on = if one(2) then pick(rand, builds) else nil
		u.dead = i > 1 and one(9)
		u.elevation = rand:randomInt(2) * 0.5
		u.aimX = rand:random(size * 8)
		u.aimY = rand:random(size * 8)
		if one(2) then
			u.rotation = rand:random(360)
		end
		local vx = rand:range(2)
		local vy = rand:range(2)
		if one(1) then
			u.vel:set(vx, vy)
		else
			u.vel:setZero()
		end
	end
	local where = rand:randomInt(11)
	if where == 0 then
		local x = rand:random(size * 8)
		unit:set(x, rand:random(size * 8))
	elseif where < 3 then
		local b = pick(rand, builds)
		local dx = rand:range(60)
		unit:set(f32(b.x + dx), f32(b.y + rand:range(60)))
	end
	if where == 3 then
		local on = someone(rand)
		unit:set(on.x, on.y)
	end
	for _, p in players do
		if one(5) then
			p.gone = one(3)
			p.x = rand:random(size * 8)
			p.y = rand:random(size * 8)
		end
	end
	unit:set(Mathf.clamp(unit.x, 0, size * 8 - 8), Mathf.clamp(unit.y, 0, size * 8 - 8))
	if one(9) then
		unit.stack.item = Vars.content:item(rand:randomInt(6))
		unit.stack.amount = if one(2) then 0 else rand:randomInt(1, 60)
	end
	if one(7) then
		unit.mineTile = if one(1) then nil else at(rand)
	end
	if unit.components.PayloadComp and one(9) then
		if unit.payloads.size < 3 then
			-- a building's payload, or a unit's
			unit.payloads:add(if one(3) then BuildPayload.new(builds[5]) else UnitPayload.new(units[2]))
		end
	end
	for _, m in unit.mounts do
		if one(9) then
			m.rotation = rand:range(90)
		end
	end
	if one(19) then
		for i = 2, #units do
			units[i].dead = true
		end
	end
	local builder = units[5 + rand:randomInt(1)]
	if one(9) and builder.plans.size < 3 then
		local tile = if one(1) then builds[10].tile else at(rand)
		builder.plans:addLast(BuildPlan.new(tile.x, tile.y, 0, Blocks.conveyor))
	end
	obstacles(one(2))
	updateTeams()
	-- the tree nearbyCheck searches, and how far each unit moved, for Predict
	Groups.unit:updatePhysics()
end

local function stance(rand: any, ai: any)
	local s = Vars.content:unitStances():get(rand:randomInt(12))
	ai:setStance(s, rand:randomInt(2) ~= 0)
end

local function command(rand: any): any
	return Vars.content:unitCommands():get(rand:randomInt(Vars.content:unitCommands().size - 1))
end

-- What a player, a processor or the rest of the game does to this controller, now and then.
local function poke(rand: any, name: string, ai: any, parent: any)
	local function one(odds: number): boolean
		return rand:randomInt(odds) == 0
	end
	local unit = units[1]
	local plans = unit.team:data().plans
	if parent ~= nil and one(5) then
		stance(rand, parent)
	end
	if parent ~= nil and one(7) then
		parent:commandTarget(someone(rand))
	end
	-- what no controller here calls, or only at times that seldom come
	local extra = rand:randomInt(29)
	local other = someone(rand)
	local length = rand:random(100)
	if extra == 0 then
		ai:faceMovement()
	elseif extra == 1 then
		ai:stopShooting()
	elseif extra == 2 then
		ai:moveTo(other, length, 50, length > 50, Vec2.new(3, length), length > 30)
	elseif extra == 3 then
		ai:circle(other, length, 1.5)
	elseif extra == 4 then
		ai:circle(nil, length)
	elseif extra == 5 then
		ai:moveTo(nil, length)
	elseif extra == 6 or extra == 7 then
		ai.noTargetTime = 299
	elseif extra == 8 then
		ai.targetField = nil
	elseif extra >= 9 and extra <= 11 then
		-- an attack run, near another unit or not
		local on = units[rand:randomInt(1, 5) + 1]
		local dx = rand:range(50)
		local dy = rand:range(50)
		unit:set(f32(on.x + dx), f32(on.y + dy))
		ai.targetField = on
		ai.turningAway = one(1)
		ai:circleAttack(length)
	elseif extra == 12 then
		for _, b in builds do
			b.statusNow = BlockStatus.noInput
		end
	end
	if GroundAI.instanceOf(ai) and one(9) then
		-- about to count as stuck, with another next to it
		ai.stuckX = unit.x
		ai.stuckY = unit.y
		ai.stuckTime = f32(math.max(1, f32(24 / unit.type.speed)) - 0.25)
		units[2]:set(f32(unit.x + 5), unit.y)
		updateTeams()
	end
	if name == "DefenderAI" and one(3) then
		unit.coreNow = nil
	end
	if FlyingAI.instanceOf(ai) and one(3) then
		for _, b in builds do
			b.statusNow = BlockStatus.noInput
		end
		local dx = rand:range(30)
		unit:set(f32(units[2].x + dx), units[2].y)
	end
	if name == "MinerAI" and one(3) and ai.ore ~= nil then
		unit:set(ai.ore:worldx(), ai.ore:worldy())
	end
	if name == "RepairAI" then
		if one(7) then
			ai.retreatTimer = 200
		end
	elseif name == "AssemblerAI" then
		if one(9) then
			local x = f32(unit.x + rand:range(20))
			ai.targetPos:set(x, f32(unit.y + rand:range(20)))
			ai.targetAngle = rand:random(360)
		end
	elseif name == "MissileAI" then
		if one(9) then
			ai.shooter = if one(2) then nil else units[rand:randomInt(1, 5) + 1]
		end
		if unit.components.TimedKillComp then
			unit.time = rand:random(90)
		end
	elseif name == "BuilderAI" or name == "PrebuildAI" then
		if one(3) and plans.size < 6 then
			local there = one(5)
			local tile = if there then builds[6].tile else at(rand)
			local rotation = rand:randomInt(3)
			local block = Vars.content:block(if there then PLANNED[1] else pick(rand, PLANNED))
			plans:addLast(Teams.BlockPlan.new(tile.x, tile.y, rotation, block, nil))
		end
		if one(9) then
			PrebuildAI.sortPlans(plans)
		end
		if one(9) then
			local tile = at(rand)
			unit.plans:addLast(
				if one(2) then BuildPlan.new(tile.x, tile.y) else BuildPlan.new(tile.x, tile.y, 1, Blocks.conduit)
			)
		end
		if one(9) and unit.plans.size > 0 then
			unit.plans:removeFirst()
		end
		if unit.plans.size > 0 and one(5) then
			units[6].plans:addFirst(BuildPlan.new(unit.plans:first().x, unit.plans:first().y))
		end
		if unit.plans.size > 0 and one(3) then
			-- the team's own plans in the same place, and beside it
			local same = unit.plans:first()
			plans:addLast(Teams.BlockPlan.new(same.x + 1, same.y, 0, Blocks.conduit, nil))
			plans:addLast(Teams.BlockPlan.new(same.x, same.y, 0, Blocks.conduit, nil))
		end
		if name == "PrebuildAI" then
			if one(5) then
				for i = 0, 6 do
					builds[1].items:set(Vars.content:item(i), 0)
				end
			end
			if one(9) then
				ai.collectingItems = true
				ai.mining = not one(3)
				ai.collectBlock = Vars.content:block(pick(rand, PLANNED))
			end
		end
		if name == "BuilderAI" then
			if one(9) then
				ai.assistFollowing = units[6]
			end
			if one(9) then
				ai.following = units[6]
			end
			if ai.lastPlan ~= nil and one(9) then
				ai.lastPlan.removed = true
			end
		end
	elseif name == "CargoAI" then
		local loader = unit.building
		local where = rand:randomInt(5)
		local dx = rand:range(12)
		local dy = rand:range(12)
		if where < 2 then
			unit:set(f32(loader.x + dx), f32(loader.y + dy))
		elseif where < 4 then
			unit:set(f32(builds[9 + where].x + dx), f32(builds[9 + where].y + dy))
		end
		if one(2) then
			local item = Vars.content:item(rand:randomInt(2))
			loader.items:set(item, rand:randomInt(50))
		end
		if one(9) then
			ai.noDestTimer = 179
		end
		for i = 11, 12 do
			if one(9) then
				builds[i].item = Vars.content:item(rand:randomInt(2))
			end
			if one(9) then
				builds[i].stale = one(1)
			end
		end
	elseif name == "LogicAI" then
		if one(3) then
			ai.control = pick(rand, LUnitControl.all :: any)
			if rand:randomInt(2) ~= 0 then
				ai.control = (LUnitControl.all :: any)[rand:randomInt(6) + 1]
			end
			ai.moveX = rand:random(size * 8)
			ai.moveY = rand:random(size * 8)
			ai.moveRad = rand:random(80)
			ai.boost = one(1)
			ai.shoot = one(1)
			ai.aimControl = if one(1)
				then LUnitControl.target
				elseif one(1) then LUnitControl.targetp
				else LUnitControl.stop
			ai.mainTarget = if one(3) then nil else someone(rand)
			local x = rand:random(size * 8)
			ai.posTarget:set(x, rand:random(size * 8))
			ai.controller = if one(7) then nil else builds[5]
			ai.controlTimer = if one(7) then 0 else 600
		end
		row(CALL, 40, bits(ai:checkTargetTimer(builds[rand:randomInt(3) + 1])))
	elseif name == "CommandAI" then
		local what = rand:randomInt(35)
		local x = f32(unit.x + rand:range(90))
		local pos = Vec2.new(x, f32(unit.y + rand:range(90)))
		if what == 0 then
			ai:command(command(rand))
		elseif what == 1 then
			ai.commandField = command(rand)
		elseif what == 2 then
			ai:commandPosition(pos)
		elseif what == 3 then
			ai:commandPosition(pos, one(1))
		elseif what == 4 then
			ai:commandTarget(someone(rand))
		elseif what == 5 then
			local target = someone(rand)
			ai:commandTarget(target, one(1))
		elseif what == 6 then
			ai:commandQueue(pos)
		elseif what == 7 then
			ai:commandQueue(someone(rand))
		elseif what <= 10 then
			stance(rand, ai)
		elseif what == 11 then
			if one(3) then
				ai:clearCommands()
			end
		elseif what == 12 then
			local dx = rand:range(30)
			local dy = rand:range(30)
			ai.group = {
				units = Seq.with(units[2], units[1]),
				positions = { 4, 5, dx, dy },
				valid = not one(3),
				updateRaycast = function(_: any, index: number, dest: any)
					row(CALL, 32, index, bits(dest.x), bits(dest.y))
				end,
			}
			ai.groupIndex = 1
		elseif what == 13 or what == 14 then
			ai:hit({ owner = someone(rand) })
		elseif what == 15 then
			ai.blockingUnit = true
		elseif what == 16 then
			ai.targetPos = nil
		elseif what == 17 then
			ai.commandField = nil
		elseif what == 18 then
			ai.timeSpentBlocked = 599
			ai.blockingUnit = true
		elseif what == 19 then
			ai:commandPosition(nil)
		elseif what >= 20 and what <= 23 then
			-- the payload commands
			ai.commandField = Vars.content:unitCommands():get(rand:randomInt(5, 9))
			local to = pick(rand, builds)
			ai:commandPosition(Vec2.new(to.x, to.y))
		elseif what == 24 or what == 25 then
			-- to a building that takes units
			ai.commandField = if one(1) then UnitCommand.enterPayloadCommand else UnitCommand.moveCommand
			ai:commandPosition(Vec2.new(builds[14].x, builds[14].y))
		elseif what == 28 then
			ai:setupLastPos()
		elseif what == 29 then
			ai:removed(unit)
		elseif what >= 32 and what <= 34 then
			-- others going to the same place, side by side
			if ai.targetPos ~= nil then
				for _, i in { 3, 6 } do
					local dx = rand:range(12)
					local dy = rand:range(12)
					units[i]:set(f32(unit.x + dx), f32(unit.y + dy))
					units[i].controller.targetPos = ai.targetPos:cpy()
				end
			end
			updateTeams()
		elseif what == 35 then
			-- a building's payload, from above it
			local from = pick(rand, builds)
			from.payloadNow = UnitPayload.new(units[3])
			ai.commandField = UnitCommand.loadBlocksCommand
			ai:commandPosition(Vec2.new(from.x, from.y))
			unit:set(from.x, from.y)
		elseif what == 30 or what == 31 then
			-- others to pick up, right here
			ai.commandField = UnitCommand.loadUnitsCommand
			ai:commandPosition(Vec2.new(unit.x, unit.y))
			for i = 1, 4 do
				units[i + 1]:set(f32(unit.x + i), unit.y)
			end
			updateTeams()
		elseif what == 26 or what == 27 then
			if ai.targetPos ~= nil then
				unit:set(ai.targetPos.x, ai.targetPos.y)
			end
		end
	end
end

local function logUnit(u: any)
	row(
		UNIT,
		bits(u.x),
		bits(u.y),
		bits(u.rotation),
		bits(u.vel.x),
		bits(u.vel.y),
		bits(u.elevation),
		bits(u.isShooting),
		bits(u.aimX),
		bits(u.aimY),
		bits(u.hasTarget),
		u.stack.item.id,
		u.stack.amount,
		code(u.mineTile),
		bits(u.updateBuilding),
		u.plans.size,
		if u.plans.size == 0 then -1 else u.plans:first().x,
		if u.components.PayloadComp then u.payloads.size else 0
	)
	for _, m in u.mounts do
		row(MOUNT, bits(m.shoot), bits(m.rotate), bits(m.aimX), bits(m.aimY), code(m.target))
	end
end

-- The fields whose names a method has too.
local RENAMED: { [string]: string } = { target = "targetField", fallback = "fallbackField", command = "commandField" }

local function logFields(about: number, on: any, names: { string })
	local out = { FIELDS, about }
	for _, entry in names do
		local kind, name = string.sub(entry, 1, 1), string.sub(entry, 3)
		local v = on[RENAMED[name] or name]
		if kind == "v" then
			table.insert(out, if v == nil then -1 else bits(v.x))
			table.insert(out, if v == nil then -1 else bits(v.y))
		elseif kind == "o" then
			table.insert(out, code(v))
		elseif kind == "i" then
			table.insert(out, v)
		else
			assert.truthy(v ~= nil, name)
			table.insert(out, bits(v))
		end
	end
	rowOf(out)
end

local AIS: { [string]: any } = {
	AssemblerAI = AssemblerAI,
	BoostAI = BoostAI,
	CargoAI = CargoAI,
	CommandAI = CommandAI,
	DefenderAI = DefenderAI,
	FlyingAI = FlyingAI,
	FlyingFollowAI = FlyingFollowAI,
	GroundAI = GroundAI,
	HugAI = HugAI,
	LogicAI = LogicAI,
	MinerAI = MinerAI,
	MissileAI = MissileAI,
	PrebuildAI = PrebuildAI,
	RepairAI = RepairAI,
	SuicideAI = SuicideAI,
}

local function make(name: string, rand: any): any
	if name == "BuilderAI" then
		local ai = if rand:randomInt(2) == 0 then BuilderAI.new(true, 200) else BuilderAI.new()
		ai.onlyAssist = rand:randomInt(3) == 0
		return ai
	end
	return AIS[name].new()
end

local function startClock()
	Time.clear()
	Time.setInternalTime(1000)
	Time.time = 1000
	pass = 0
end

-- Runs a controller's case, and returns what is wrong with it, if anything.
local function runController(case: any, data: any): string?
	local name = case.ai
	local rand = Rand.new(case.seed)
	startLog(case.log)
	startClock()
	makeRules(rand)
	local team = pick(rand, TEAMS)
	makeBuilds(rand, team)

	local unitType = Vars.content:unit(pick(rand, TYPES)) :: any
	assert.equal(unitType.name, case.type)
	local kind = if name == "CargoAI" or (name == "CommandAI" and case.seed % 2 == 0)
		then 3
		elseif name == "MissileAI" then 2
		else rand:randomInt(3)
	local flips = choose(rand, TYPE_FLIPS, 4)
	flip(unitType, flips)
	local weapons = {}
	for i = 0, unitType.weapons.size - 1 do
		local chosen = choose(rand, WEAPON_FLIPS, 9)
		flip(unitType.weapons:get(i), chosen)
		weapons[i + 1] = chosen
	end

	local bad: string? = nil
	local ok, err = pcall(function()
		units = {}
		for i = 0, 5 do
			local of = if i == 0 or i == 5 then team else pick(rand, TEAMS)
			local type = if i == 0 then unitType else Vars.content:unit(pick(rand, TYPES))
			units[i + 1] = makeUnit(if i == 0 then kind else 0, i, type, of, rand)
		end
		players = {}
		for i = 0, 1 do
			players[i + 1] =
				setmetatable({ of = units[6 - i], team = units[6 - i].team, x = 0, y = 0, gone = false }, PlayerProbe)
		end
		(Groups :: any).player = Seq.withIterable(players)
		if kind == 3 then
			units[1].building = builds[7 + rand:randomInt(1)]
		end
		local tree = QuadTree.new(Vars.world:getQuadBounds(Rect.new()))
		for _, b in builds do
			if rand:randomInt(2) == 0 then
				tree:insert(b)
			end
		end
		if rand:randomInt(3) ~= 0 then
			team:data().buildingTree = tree
		end

		Mathf.rand:setSeed(case.seed + 1)
		groupUnits()
		units[2]:setController(GroundAI.new())
		units[3]:setController(CommandAI.new())
		units[4]:setController(FlyingFollowAI.new())
		units[5]:setController(GroundAI.new())
		units[6]:setController(CommandAI.new())

		local ai = make(name, rand)
		local parent: any = nil
		if name ~= "CommandAI" and rand:randomInt(1) == 0 then
			parent = CommandAI.new()
			units[1]:setController(parent)
			ai:setUnit(units[1])
		else
			units[1]:setController(ai)
		end

		for tick = 0, data.ticks - 1 do
			step(rand)
			poke(rand, name, ai, parent)
			ai:updateUnit()
			logUnit(units[1])
			logFields(0, ai, data.base)
			logFields(1, ai, data.fields[name])
			if name == "CommandAI" then
				local stances = 0
				for i = 0, 29 do
					stances += if ai.stances:get(i) then 2 ^ i else 0
				end
				row(FIELDS, 2, ai.commandQueueField.size, ai.unreachableBuildings.size, stances)
			end
			if name == "CommandAI" then
				row(
					FIELDS,
					3,
					ai:currentCommand().id,
					bits(ai:isLogicControllable()),
					bits(ai:keepState()),
					bits(ai:hasStance(UnitStance.patrol))
				)
			elseif name == "AssemblerAI" then
				row(FIELDS, 4, bits(ai:inPosition()))
			end
			local ground, other = units[2].controller, units[3].controller
			row(OTHER, bits(ground.stuckTime), bits(ground.stuckX))
			row(OTHER, code(other.targetPos), code(other.attackTarget))
			row(OTHER, units[6].plans.size, units[1].team:data().plans.size)
			if log.bad ~= nil then
				bad = `tick {tick}, {log.bad}`
				return
			end
		end
		row(DRAWS, Mathf.rand:nextInt(), rand:nextInt())
		bad = endLog(case.log)
	end)

	flip(unitType, flips)
	for i, chosen in weapons do
		flip(unitType.weapons:get(i - 1), chosen)
	end
	clearBuilds()
	Time.clear()
	return if ok then bad else `{bad or log.bad or "error"}: {err}`
end

-- Runs one of RtsAI's.
local function runRts(case: any, ticks: number): string?
	local rand = Rand.new(case.seed)
	local function one(odds: number): boolean
		return rand:randomInt(odds) == 0
	end
	startLog(case.log)
	startClock()
	makeRules(rand)
	makeBuilds(rand, Team.crux)
	local rule = Vars.state.rules.teams:get(Team.crux) :: any
	rule.rtsAi = true
	rule.rtsMinSquad = rand:randomInt(1, 4)
	rule.rtsMaxSquad = rand:randomInt(3, 12)
	rule.rtsMinWeight = rand:random(2)
	local naval = one(4)
	local noGround = choose(rand, TYPES, 3)
	for _, name in noGround do
		flip(Vars.content:unit(name), { "targetGround" })
	end
	units = {}
	for i = 0, 13 do
		local type = Vars.content:unit(pick(rand, TYPES))
		local kind = if naval and i < 10 then 4 else 0
		units[i + 1] = makeUnit(kind, i, type, if i < 10 then Team.crux else Team.sharded, rand)
	end
	Mathf.rand:setSeed(case.seed + 1)
	groupUnits()
	for _, u in units do
		u:setController(CommandAI.new())
	end
	local data: any = Team.crux:data()
	local ai = RtsAI.new(data)
	data.rtsAi = ai
	local bad: string? = nil
	for tick = 0, ticks - 1 do
		delta(rand, 20)
		pass = rand:randomInt(11)
		for i, u in units do
			if one(6) then
				local x = rand:random(size * 8)
				u:set(x, rand:random(size * 8))
			elseif i > 1 and one(6) then
				local x = f32(units[i - 1].x + rand:range(30))
				u:set(x, f32(units[i - 1].y + rand:range(30)))
			end
			u.pass = rand:randomInt(11)
			local c = u.controller
			if one(2) then
				c:clearCommands()
			end
			if one(9) then
				c.unreachableBuildings:add(pick(rand, builds):pos())
			end
			if one(12) then
				u.flag = 0
			end
			c.targetField = if one(9) then someone(rand) else nil
		end
		if one(4) then
			local event: any = setmetatable({ build = pick(rand, builds) }, EventType.BuildDamageEvent)
			Events.fire(event)
		end
		updateTeams()
		ai:update()
		for _, u in units do
			local c = u.controller
			row(
				OTHER,
				u.flag,
				if c.targetPos == nil then -1 else bits(c.targetPos.x),
				code(c.attackTarget),
				bits(c.stopAtTarget),
				bits(c.stopWhenInRange)
			)
		end
		if log.bad ~= nil then
			bad = `tick {tick}, {log.bad}`
			break
		end
	end
	if bad == nil then
		row(DRAWS, Mathf.rand:nextInt(), rand:nextInt())
		bad = endLog(case.log)
	end
	for _, name in noGround do
		flip(Vars.content:unit(name), { "targetGround" })
	end
	clearBuilds()
	Time.clear()
	return bad
end

local PINGS = { "", "", "here", string.rep("x", 41), string.rep("y", 39) .. utf8.char(0x1f600) .. "z" }

local function idsOf(rand: any): { number }
	local out = {}
	for i = 1, rand:randomInt(4) do
		out[i] = 1000 + rand:randomInt(#units)
	end
	for _, id in out do
		row(OTHER, id)
	end
	return out
end

local function positionsOf(rand: any): { number }
	local out = {}
	for i = 1, rand:randomInt(3) do
		out[i] = if rand:randomInt(1) == 0 then pick(rand, builds).tile:pos() else at(rand):pos()
	end
	return out
end

-- The unit to pick up, unless units would carry each other in a ring, which no game gets to.
local function carried(by: any, unit: any): any
	return if unit == by or (unit ~= nil and unit.components.PayloadComp and unit.payloads:any()) then nil else unit
end

local function stanceOf(rand: any): any
	local all = Vars.content:unitStances()
	if rand:randomInt(3) == 0 then
		return UnitStance.stop
	end
	return all:get(rand:randomInt(if rand:randomInt(1) == 0 then 7 else all.size - 1))
end

-- VectorsAi.remote's calls, by number: the case's draw, then what is asked of whom.
type Ask = {
	player: any,
	build: any,
	unit: any,
	target: any,
	item: any,
	liquid: any,
	amount: number,
	x: number,
	y: number,
	flag: boolean,
	other: boolean,
	pos: any,
	team: any,
}
local REMOTES: { (Rand.Rand, Ask) -> () } = {
	function(_, a)
		Call.transferItemEffect(a.item, a.x, a.y, a.unit)
	end,
	function(_, a)
		Call.takeItems(a.build, a.item, a.amount, a.unit)
	end,
	function(_, a)
		Call.transferItemToUnit(a.item, a.x, a.y, a.unit)
	end,
	function(_, a)
		Call.setItem(a.build, a.item, a.amount)
	end,
	function(_, a)
		Call.setItems(a.build, ItemStack.with(a.item, a.amount, Items.copper, 3))
	end,
	function(rand, a)
		Call.setTileItems(a.item, a.amount, positionsOf(rand))
	end,
	function(_, a)
		Call.clearItems(a.build)
	end,
	function(_, a)
		Call.setLiquid(a.build, a.liquid, a.x)
	end,
	function(_, a)
		Call.setLiquids(a.build, LiquidStack.with(a.liquid, a.x, Liquids.water, a.y))
	end,
	function(rand, a)
		Call.setTileLiquids(a.liquid, a.x, positionsOf(rand))
	end,
	function(_, a)
		Call.clearLiquids(a.build)
	end,
	function(_, a)
		Call.transferItemTo(a.unit, a.item, a.amount, a.x, a.y, a.build)
	end,
	function(rand, a)
		local plans = (if a.player == nil then a.team else a.player.team):data().plans
		local positions = positionsOf(rand)
		local held = {}
		for _, p in positions do
			if rand:randomInt(3) ~= 0 then
				table.insert(held, Teams.BlockPlan.new(Point2.x(p), Point2.y(p), 0, Blocks.conveyor, nil))
			end
		end
		table.insert(held, Teams.BlockPlan.new(a.amount, a.amount, 0, Blocks.conveyor, nil))
		for _, plan in held do
			plans:addLast(plan)
		end
		Call.deletePlans(a.player, positions)
		for _, plan in held do
			row(OTHER, plan.x, plan.y, bits(plan.removed))
		end
		for _, plan in plans do
			row(OTHER, plan.x, plan.y)
		end
	end,
	function(rand, a)
		local n = rand:randomInt(#PINGS - 1)
		Call.pingLocation(a.player, a.x, a.y, if n == 0 then nil else PINGS[n + 1])
	end,
	function(rand, a)
		local buildTarget = if rand:randomInt(2) == 0 then a.build else nil
		local unitTarget = if rand:randomInt(2) == 0 then a.target else nil
		if a.other then
			Call.commandUnits(a.player, idsOf(rand), buildTarget, unitTarget, a.pos, a.flag, false)
		end
		Call.commandUnits(a.player, idsOf(rand), buildTarget, unitTarget, a.pos, a.flag, true)
	end,
	function(rand, a)
		local ids = idsOf(rand)
		Call.setUnitCommand(a.player, ids, if rand:randomInt(9) == 0 then nil else command(rand))
	end,
	function(rand, a)
		local ids = idsOf(rand)
		Call.setUnitStance(a.player, ids, stanceOf(rand), a.flag)
	end,
	function(rand, a)
		local ids = IntSeq.with(table.unpack(idsOf(rand)))
		InputHandler.setUnitStanceChunked(ids, stanceOf(rand), a.flag)
	end,
	function(rand)
		local ids = IntSeq.with(table.unpack(idsOf(rand)))
		InputHandler.setUnitCommandChunked(ids, command(rand))
	end,
	function(rand, a)
		Call.commandBuilding(a.player, positionsOf(rand), if a.flag and a.other then nil else a.pos)
	end,
	function(_, a)
		Call.requestItem(a.player, a.build, a.item, a.amount)
	end,
	function(_, a)
		Call.transferInventory(a.player, a.build)
	end,
	function(_, a)
		if Vars.player ~= nil then
			InputHandler.removeQueueBlock(a.amount, a.amount + 1, a.flag)
		end
	end,
	function(_, a)
		Call.requestUnitPayload(a.player, carried(if a.player == nil then nil else a.player:unit(), a.target))
	end,
	function(_, a)
		Call.requestBuildPayload(a.player, a.build)
	end,
	function(_, a)
		Call.pickedUnitPayload(a.unit, carried(a.unit, a.target))
	end,
	function(_, a)
		Call.pickedBuildPayload(if a.unit == nil then units[2] else a.unit, a.build, a.flag)
	end,
	function(_, a)
		if a.player == nil or a.player:unit().components.PayloadComp then
			Call.requestDropPayload(a.player, a.x, a.y)
		end
	end,
	function(_, a)
		Call.payloadDropped(a.unit, a.x, a.y)
	end,
	function(_, a)
		Call.unitEnteredPayload(a.unit, a.build)
	end,
	function(_, a)
		Call.dropItem(a.x)
	end,
	function(_, a)
		Call.rotateBlock(a.player, a.build, a.flag)
	end,
	function(_, a)
		Call.tileConfig(a.player, a.build, if a.flag then nil else a.amount)
	end,
	function(rand, a)
		Call.tileTap(a.player, if a.flag and a.other then nil else at(rand))
	end,
	function(_, a)
		Call.buildingControlSelect(a.player, a.build)
	end,
	function(_, a)
		Call.unitBuildingControlSelect(a.unit, if a.build == nil then builds[1] else a.build)
	end,
	function(_, a)
		Call.unitControl(a.player, a.unit)
	end,
	function(_, a)
		Call.unitClear(a.player)
	end,
}

local function remote(rand: any, call: number, team: any)
	local function maybe(from: { any }): any
		return if rand:randomInt(8) == 0 then nil else pick(rand, from)
	end
	local ask: any = { team = team }
	ask.player = maybe(players)
	ask.build = maybe(builds)
	ask.unit = maybe(units)
	ask.target = maybe(units)
	ask.item = Vars.content:item(rand:randomInt(6))
	ask.liquid = Vars.content:liquid(rand:randomInt(3))
	ask.amount = rand:randomInt(40)
	ask.x = rand:random(size * 8)
	ask.y = rand:random(size * 8)
	ask.flag = rand:randomInt(1) == 0
	ask.other = rand:randomInt(1) == 0
	ask.pos = Vec2.new(ask.x, ask.y)
	if (call == 20 or call == 21) and ask.flag and ask.player ~= nil then
		ask.build = builds[6 * rand:randomInt(1) + rand:randomInt(1) + 1]
		ask.player.of.stack.item = ask.item
		ask.player.of.stack.amount = ask.amount
		ask.player.x, ask.player.y = f32(ask.build.x + 20), ask.build.y
	end
	local player, build = ask.player, ask.build
	if player ~= nil and build ~= nil and rand:randomInt(1) == 0 then
		player.x, player.y = f32(build.x + 20), build.y
		player.of:set(f32(build.x + rand:random(90)), build.y)
	end
	if player ~= nil and ask.target ~= nil and rand:randomInt(1) == 0 then
		ask.target:set(f32(player.of.x + rand:random(90)), player.of.y)
	end
	if (call == 23 or call == 24) and ask.flag and player ~= nil and player.of.components.PayloadComp then
		player.of.payloads:clear()
		player.of.pick = true
		if ask.target ~= nil then
			ask.target.elevation = 0
		end
		if build ~= nil and ask.other then
			build.payloadNow = UnitPayload.new(units[3])
		end
	end
	for _, u in units do
		local ai = u.controller
		if not CommandAI.instanceOf(ai) or rand:randomInt(2) ~= 0 then
			continue
		end
		ai.targetPos = Vec2.new(ask.y, ask.x)
		if rand:randomInt(1) == 0 then
			ai.commandQueueField:add(Vec2.new(ask.x, ask.y))
		end
		ai.stances:set(rand:randomInt(7))
		if rand:randomInt(2) == 0 then
			ai.commandField = UnitCommand.enterPayloadCommand
		end
	end
	row(REMOTE, call, code(player), code(build), code(ask.unit), code(ask.target))
	REMOTES[call + 1](rand, ask)
end

local function stanceBits(ai: any): number
	local out = 0
	for i = 0, Vars.content:unitStances().size - 1 do
		out += if ai.stances:get(i) then 2 ^ i else 0
	end
	return out
end

local function logState(dock: any)
	local _, low = Mathf.rand:getState(0)
	row(STATE, 99, Num.int32(low))
	for n, u in units do
		local i = n - 1
		local docked = if u.dockedType == nil then 0 elseif u.dockedType == dock then 1 else 2
		local by = if u.lastCommanded == nil then -1 else tonumber(string.sub(u.lastCommanded, -1)) :: number
		row(
			STATE,
			i,
			bits(u.x),
			bits(u.y),
			bits(u.rotation),
			u.stack.item.id,
			u.stack.amount,
			by,
			docked,
			bits(u.spawnedByCore),
			u.payloads.size
		)
		local ai = u.controller
		if not CommandAI.instanceOf(ai) then
			continue
		end
		local group = ai.group
		row(
			STATE,
			10 + i,
			code(ai.commandField),
			stanceBits(ai),
			ai.commandQueueField.size,
			if ai.targetPos == nil then -1 else bits(ai.targetPos.x),
			if ai.targetPos == nil then -1 else bits(ai.targetPos.y),
			code(ai.attackTarget),
			if group == nil then -1 else group.units.size,
			bits(group ~= nil and group.valid)
		)
		if group ~= nil and group.positions ~= nil then
			for _, f in group.positions do
				row(STATE, 30, bits(f))
			end
		end
	end
	for n, b in builds do
		local held = 0
		if b.items ~= nil then
			for id = 0, 6 do
				held = Num.int32(held * 31 + b.items:get(Vars.content:item(id)))
			end
		end
		row(STATE, 49 + n, if b.items == nil then -1 else b.items:total(), held, b.rotation)
		if b.liquids ~= nil then
			for id = 0, 3 do
				row(STATE, 80, bits(b.liquids:get(Vars.content:liquid(id))))
			end
		end
	end
	for _, p in players do
		local length, chars = -1, 0
		if p.pingText ~= nil then
			local units16, count = JavaString.toChars(p.pingText)
			length = count
			for i = 0, count - 1 do
				chars = Num.int32(chars * 31 + buffer.readu16(units16, i * 2))
			end
		end
		row(
			STATE,
			90 + p.index,
			bits(p.x),
			bits(p.y),
			code(p.of),
			bits(p.pingX),
			bits(p.pingY),
			bits(p.pingTime),
			length,
			chars,
			bits(p.deathTimer)
		)
	end
	for _, e: any in Groups.effect:copy(Seq.new()) do
		if e.effect ~= nil then
			row(
				EFFECT,
				e.effect.id,
				bits(e.x),
				bits(e.y),
				bits(e.rotation),
				Num.int32(e.color:rgba()),
				code(e.data),
				bits(e.lifetime)
			)
			e:remove()
		end
	end
end

local LISTENERS: { { any } } = {
	{
		EventType.BuildingCommandEvent,
		function(e: any)
			row(EVENT, 1, code(e.player), code(e.building), bits(e.position.x))
		end,
	},
	{
		EventType.WithdrawEvent,
		function(e: any)
			row(EVENT, 2, code(e.tile), code(e.player), e.item.id, e.amount)
		end,
	},
	{
		EventType.DepositEvent,
		function(e: any)
			row(EVENT, 3, code(e.tile), code(e.player), e.item.id, e.amount)
		end,
	},
	{
		EventType.ConfigEvent,
		function(e: any)
			row(EVENT, 4, code(e.tile), code(e.player), if e.value == nil then -1 else e.value)
		end,
	},
	{
		EventType.TapEvent,
		function(e: any)
			row(EVENT, 5, code(e.player), code(e.tile))
		end,
	},
	{
		EventType.UnitControlEvent,
		function(e: any)
			row(EVENT, 6, code(e.player), code(e.unit))
		end,
	},
	{
		EventType.BuildRotateEvent,
		function(e: any)
			row(EVENT, 7, code(e.build), code(e.unit), e.previous)
		end,
	},
	{
		EventType.Trigger.unitCommandAttack,
		function()
			row(EVENT, 8)
		end,
	},
	{
		EventType.Trigger.unitCommandPosition,
		function()
			row(EVENT, 9)
		end,
	},
}

-- Java's Arrays.hashCode, or -1 for none.
local function hashOf(values: { number }?): number
	if values == nil then
		return -1
	end
	local out = 1
	for _, v in values do
		out = Num.int32(out * 31 + v)
	end
	return out
end

-- The admins of a hosted game, who refuse some of what players do.
local function hostAdmins(): any
	local settings = Core.settings
	Core.settings = Settings.new()
	local admins: any = Administration.new()
	Core.settings = settings
	admins.actionFilters:clear()
	admins:addActionFilter(function(a: any): boolean
		row(
			HOST,
			1,
			code(a.player),
			a.type.ordinal,
			code(a.tile),
			a.rotation,
			if a.config == nil then -1 else a.config,
			code(a.item),
			a.itemAmount,
			code(a.unit),
			if a.payload == nil
				then -1
				elseif UnitPayload.instanceOf(a.payload) then code(a.payload.unit)
				else code(a.payload.build),
			hashOf(a.plans),
			hashOf(a.unitIDs),
			code(a.unitCommand),
			hashOf(a.buildingPositions),
			if a.pingText == nil then -1 else JavaString.length(a.pingText),
			bits(a.pingX),
			bits(a.pingY)
		)
		return (pass + a.type.ordinal) % 3 ~= 0
	end)
	return admins
end

-- A limit that goes by the tick, not the clock.
local hostRate = {
	allow = function(_self: any, spacing: number, cap: number): boolean
		row(HOST, 4, spacing, cap)
		return pass % 4 ~= 0
	end,
}

-- commandUnits, transferInventory, requestUnitPayload and requestBuildPayload, which do most
local OFTEN = { 14, 21, 23, 24 }

-- A remote player's connection.
local function hostConnection(): any
	return {
		send = function(_self: any, packet: any, reliable: boolean)
			assert.equal(packet.call, "tileConfig")
			row(HOST, 2, code(packet.player), code(packet.build), code(packet.value), bits(reliable))
		end,
	}
end

-- Runs one of the remote methods' cases, on a client that shows effects, or as its host.
local function runRemotes(case: any, ticks: number, dock: any, hosted: boolean): string?
	local rand = Rand.new(case.seed)
	startLog(case.log)
	startClock()
	InputHandler.queuedCommands:clear()
	makeRules(rand)
	Vars.state.rules.onlyDepositCore = rand:randomInt(2) == 0
	local team = pick(rand, TEAMS)
	makeBuilds(rand, team)
	local real = {}
	for i, b in builds do
		local tile = b.tile
		real[i] = tile
		-- one that says when it is told to go
		b.tile = setmetatable({
			x = tile.x,
			y = tile.y,
			remove = function(self: any)
				row(CALL, 16, self:pos())
			end,
		}, Tile)
	end
	builds[7].liquids = LiquidModule.new()
	builds[9].liquids = LiquidModule.new()
	units = {}
	for i = 0, 5 do
		local kind = if i % 3 == 0 then 3 * rand:randomInt(1) else 0
		local type = Vars.content:unit(pick(rand, TYPES))
		local of = if rand:randomInt(2) == 0 then pick(rand, TEAMS) else team
		units[i + 1] = makeUnit(kind, i, type, of, rand)
		units[i + 1].spawnedByCore = false
		if kind == 3 then
			units[i + 1].building = builds[7]
		end
	end
	players = {}
	for i = 0, 1 do
		local of = units[i * 3 + 1]
		players[i + 1] = setmetatable({
			index = i,
			of = of,
			team = of.team,
			x = 0,
			y = 0,
			gone = false,
			pingX = 0,
			pingY = 0,
			pingTime = 0,
			deathTimer = 0,
		}, PlayerProbe)
	end
	(Groups :: any).player = Seq.new()
	Vars.player = if rand:randomInt(3) == 0 then nil else players[1]
	local quiet = Vars.net
	if hosted then
		Vars.net = Net.new()
		Vars.net.serverField, Vars.net.activeField = true, true
		Vars.state.rules.possessionAllowed = rand:randomInt(3) ~= 0
		Vars.state.rules.itemDepositCooldown = rand:random(5)
		for _, p in players do
			p.itemDepositRate = hostRate
		end
		players[2].con = hostConnection()
		-- a used action keeps some of its fields
		Pools.get(Administration.PlayerAction, Administration.PlayerAction.new):clear()
	end
	Mathf.rand:setSeed(case.seed + 1)
	groupUnits()
	for i, u in units do
		local played, ground = rand:randomInt(1) == 0, rand:randomInt(4) == 0
		u:setController(if i == 5 and played then players[2] elseif ground then GroundAI.new() else CommandAI.new())
	end
	local shard = Blocks.coreShard :: any
	local alpha = shard.unitType
	shard.unitType = if rand:randomInt(1) == 0 then dock else alpha

	local bad: string? = nil
	local ok, err = pcall(function()
		for tick = 0, ticks - 1 do
			step(rand)
			Vars.state:set(if rand:randomInt(5) == 0 then GameState.State.paused else GameState.State.playing)
			for _, u in units do
				if rand:randomInt(4) == 0 then
					u.spawnedByCore = rand:randomInt(1) == 0
					local docked = rand:randomInt(2)
					u.dockedType = if docked == 0 then nil elseif docked == 1 then dock else alpha
				end
			end
			if rand:randomInt(4) == 0 then
				units[4].stack.item = Vars.content:item(rand:randomInt(6))
				units[4].stack.amount = rand:randomInt(60)
			end
			local call = if rand:randomInt(3) == 0 then pick(rand, OFTEN) else rand:randomInt(37)
			local done, problem: any = pcall(remote, rand, call, team)
			if not done then
				if not hosted or getmetatable(problem) ~= ValidateException then
					error(problem, 0)
				end
				local text = problem:getMessage()
				row(HOST, 3, code(problem.player), #text, Obj.hashCode(text))
			end
			logState(dock)
			if log.bad ~= nil then
				bad = `tick {tick}, call {call}, {log.bad}`
				return
			end
		end
		row(DRAWS, Mathf.rand:nextInt(), rand:nextInt())
		bad = endLog(case.log)
	end)
	shard.unitType = alpha
	Vars.net = quiet
	for i, b in builds do
		b.tile = real[i]
	end
	clearBuilds()
	Time.clear()
	return if ok then bad else tostring(err)
end

-- Runs the cases with the game, and everything the AI waits for, replaced, and puts it all back.
local function withGame(body: () -> ())
	local kept: { [string]: any } = {}
	for _, name in { "content", "world", "state", "indexer", "pathfinder", "controlPath", "spawner" } do
		kept[name] = (Vars :: any)[name]
	end
	local classes: { { any } } = {
		{ CoreBlock, "CoreBuild", CoreProbe },
		{ ConstructBlock, "ConstructBuild", ConstructProbe },
		{ BaseTurret, "BaseTurretBuild", TurretProbe },
	}
	local before = {}
	local wide, high = Pathfinder.wwidth, Pathfinder.wheight
	local realPlayers, realUnits = Groups.player, Groups.unit
	-- the tiles a block bigger than one would cover, which wait for the world lane
	local realLinked = Tile.getLinkedTilesAs;
	(Tile :: any).getLinkedTilesAs = function(tile: any, block: any, out: any): any
		out:clear()
		for dx = 0, block.size - 1 do
			for dy = 0, block.size - 1 do
				local other = Vars.world:tile(tile.x + dx + block.sizeOffset, tile.y + dy + block.sizeOffset)
				if other ~= nil then
					out:add(other)
				end
			end
		end
		return out
	end
	-- which waits for the world lane to call Units
	local realOverlap = Build.checkNoUnitOverlap;
	(Build :: any).checkNoUnitOverlap = function(block: any, x: number, y: number): boolean
		local side = block.size * 8
		return (not block.solid and not block.solidifes)
			or not Units.anyEntities(
				f32(f32(x * 8 + block.offset) - side / 2),
				f32(f32(y * 8 + block.offset) - side / 2),
				side,
				side
			)
	end
	for i, class in classes do
		before[i] = rawget(class[1], class[2])
		rawset(class[1], class[2], class[3])
	end
	local ok, err = pcall(function()
		Vars.init()
		Vars.content:createBaseContent()
		Vars.content:init()
		Vars.world = World.new()
		body()
	end)
	Groups.player, Groups.unit = realPlayers, realUnits
	Pathfinder.wwidth, Pathfinder.wheight = wide, high;
	(Build :: any).checkNoUnitOverlap = realOverlap;
	(Tile :: any).getLinkedTilesAs = realLinked
	for i, class in classes do
		rawset(class[1], class[2], before[i])
	end
	for _, name in { "content", "world", "state", "indexer", "pathfinder", "controlPath", "spawner" } do
		(Vars :: any)[name] = kept[name]
	end
	Time.clear()
	Time.setDeltaProvider(function()
		return 1
	end)
	if not ok then
		error(err, 0)
	end
end

-- UnitType.init reads some fields off a unit's entity class, which has no Luau yet: the types get Java's.
local function setTypes(types: { [string]: { [string]: any } })
	for name, fields in types do
		local unitType = Vars.content:unit(name) :: any
		for field, value in fields do
			assert.truthy(unitType[field] ~= nil, field)
			if field == "commands" then
				unitType.commands:clear()
				for _, id in value do
					unitType.commands:add(Vars.content:unitCommand(id))
				end
			else
				unitType[field] = value
			end
		end
		unitType.pathCost = ControlPathfinder.costTypes:get(unitType.pathCostId)
	end
end

local function read(name: string): any
	return json.decode(fs.readFile(`data/upstream/vectors/ai-{name}.json`))
end

return {
	["every controller does to its unit what Java's does"] = function()
		withGame(function()
			local data = read("controllers")
			assert.equal(data.size, size)
			assert.truthy(#data.cases > 200)
			setTypes(data.types)
			makeWorld(data.seed)
			local wrong = {}
			for _, case in data.cases do
				local bad = runController(case, data)
				if bad ~= nil then
					table.insert(wrong, `{case.ai} {case.seed} ({case.type}): {bad}`)
				end
			end
			assert.equal(
				#wrong,
				0,
				`{#wrong} of {#data.cases} cases: ` .. table.concat(wrong, "\n    ", 1, math.min(#wrong, 25))
			)
		end)
	end,

	["RtsAI gives a team's units the orders Java's gives"] = function()
		withGame(function()
			local shared = read("controllers")
			setTypes(shared.types)
			makeWorld(shared.seed)
			local data = read("rts")
			assert.equal(#data.cases, 40)
			for _, case in data.cases do
				assert.equal(runRts(case, data.ticks), nil, `case {case.seed}`)
			end
		end)
	end,

	["a remote call does to units, buildings and players what Java's does"] = function()
		withGame(function()
			setTypes(read("controllers").types)
			makeWorld(read("controllers").seed)
			local data = read("remotes")
			assert.equal(#data.cases, 112)
			local alpha = Vars.content:unit("alpha")
			local dock: any = setmetatable(
				{ coreUnitDock = true, flying = true, itemCapacity = 30 },
				{ __index = alpha }
			)
			dock.create = function(self: any, team: any): any
				local u = makeUnit(0, 90, alpha, team, Rand.new(0))
				u.type, u.hitSize, u.spawnedByCore = self, 12, false
				u.x, u.y, u.rotation, u.elevation = 0, 0, 0, 0
				return u
			end
			local before = { Vars.headless, Vars.renderer, Vars.player, Core.camera, Vars.netServer }
			Vars.netServer = { admins = hostAdmins() } :: any
			Vars.headless = false
			Vars.renderer = { enableEffects = true }
			Core.camera = Camera.new()
			Core.camera.width, Core.camera.height = 100000, 100000
			for _, listener in LISTENERS do
				Events.on(listener[1], listener[2])
			end
			local wrong = {}
			for _, case in data.cases do
				local bad = runRemotes(case, data.ticks, dock, case.seed - data.cases[1].seed >= 80)
				if bad ~= nil then
					table.insert(wrong, `{case.seed}: {bad}`)
				end
			end
			for _, listener in LISTENERS do
				Events.remove(listener[1], listener[2])
			end
			Vars.headless, Vars.renderer, Vars.player, Core.camera = before[1], before[2], before[3], before[4]
			Vars.netServer = before[5]
			assert.equal(
				#wrong,
				0,
				`{#wrong} of {#data.cases} cases: ` .. table.concat(wrong, "\n    ", 1, math.min(#wrong, 25))
			)
		end)
	end,
}
