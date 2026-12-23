--!strict
-- Rodustry: original file (GPL-3.0).
-- The abilities at work (src/core/entities/abilities): over two hundred with random fields, of every kind, and every
-- unit type's own, act for 40 ticks on a unit among others, buildings, bullets and puddles that change at random. Each
-- tick's state, effects, heals, damage, spawns, puddles and draws from Mathf.rand are held to Java's, bit for bit
-- (tools/extract/VectorsUnits.java, whose run drives upstream's own Units, Damage, Puddles, Lightning and Call).
--
-- Those five are other lanes' and not ported yet, so the spec stands in for them (entities/units/Needs) with what each
-- does to the things a run logs, over the ported QuadTree. When one lands, its stand-in here goes.

local assert = require("../../../assert")
local keep = require("../../../keep")
local units = require("../../../units")
local Blocks = require("../../../../src/core/content/Blocks")
local BulletType = require("../../../../src/core/entities/bullet/BulletType")
local Color = require("../../../../src/core/arc/graphics/Color")
local EventType = require("../../../../src/core/game/EventType")
local Events = require("../../../../src/core/arc/Events")
local Fx = require("../../../../src/core/content/Fx")
local Groups = require("../../../../src/core/gen/Groups")
local HealthComp = require("../../../../src/core/entities/comp/HealthComp")
local HitboxComp = require("../../../../src/core/entities/comp/HitboxComp")
local Liquids = require("../../../../src/core/content/Liquids")
local Mathf = require("../../../../src/core/arc/math/Mathf")
local Needs = require("../../../../src/core/entities/units/Needs")
local Num = require("../../../../src/core/java/Num")
local Position = require("../../../../src/core/arc/math/geom/Position")
local PosComp = require("../../../../src/core/entities/comp/PosComp")
local QuadTree = require("../../../../src/core/arc/math/geom/QuadTree")
local Rand = require("../../../../src/core/arc/math/Rand")
local Rect = require("../../../../src/core/arc/math/geom/Rect")
local Sized = require("../../../../src/core/entities/Sized")
local StatusEffects = require("../../../../src/core/content/StatusEffects")
local Team = require("../../../../src/core/game/Team")
local Time = require("../../../../src/core/arc/util/Time")
local Tile = require("../../../../src/core/world/Tile")
local Vars = require("../../../../src/core/Vars")
local Vec2 = require("../../../../src/core/arc/math/geom/Vec2")
local VelComp = require("../../../../src/core/entities/comp/VelComp")
local World = require("../../../../src/core/core/World")

local f32 = Num.f32
local bits, row = units.bits, units.row

-- What a row is: its first value.
local CREATE, APPLY, UNIT, BULLET, HEAL, REMOVE, DRAWS = 1, 3, 5, 6, 7, 8, 9
local DAMAGE, STATE, RAND, BUILD, SPAWN, EVENT, LIGHTNING, SUPPRESS, PUDDLE = 11, 12, 13, 14, 15, 16, 17, 18, 19

local WORLD, UNITS, BUILDS, WALLS, BULLETS = 60, 9, 5, 6, 8
local TICKS = 40
local DELTAS = { 1, 1, 0.5, 1.75, 3, 5 }
local UNIT_TYPES = { "dagger", "mace", "tecta", "flare" }
local EFFECT_FIELDS = {
	"healEffect",
	"activeEffect",
	"applyEffect",
	"damageEffect",
	"hitEffect",
	"spawnEffect",
	"slurpEffect",
	"shootEffect",
	"pushEffect",
	"effect",
}
local STATE_FIELDS = {
	"timer",
	"data",
	"alpha",
	"widthScale",
	"radiusScale",
	"wasBroken",
	"healTimer",
	"downTimer",
	"healthMissing",
	"sumMaxHealth",
	"sumTypeMult",
	"healthChange",
	"hasHealed",
	"healNow",
	"applied",
	"curStroke",
	"anyNearby",
	"counter",
	"side",
	"warmup",
}

local bounds = Rect.new(-250, -250, WORLD * 8 + 500, WORLD * 8 + 500)

-- A thing in the world: the ported comps' methods, then these.
local function class(methods: { [string]: any }): any
	local out: any = {}
	for _, from in { Position, PosComp, HealthComp } :: { any } do
		for name, value in from do
			if type(value) == "function" then
				out[name] = value
			end
		end
	end
	for name, value in methods do
		out[name] = value
	end
	out.__index = out
	return out
end

local ProbeUnit = class({
	hitbox = HitboxComp.hitbox,
	move = VelComp.move,
	solidity = VelComp.solidity,
	components = { UnitComp = true, HealthComp = true, StatusComp = true },
	isMissile = function(self: any): boolean
		return self.missile
	end,
	isFlying = function(self: any): boolean
		return self.elevation >= f32(0.09)
	end,
	checkTarget = function(self: any, air: boolean, ground: boolean): boolean
		return (self.elevation < f32(0.001) and ground) or (self:isFlying() and air)
	end,
	targetable = function(self: any, _team: any): boolean
		return self.canTarget
	end,
	inFogTo = function(self: any, team: any): boolean
		assert.equal(team, Team.sharded)
		return self.fog
	end,
	add = function(self: any)
		row(EVENT, 1, self.index)
	end,
	remove = function(self: any)
		row(REMOVE, self.index)
	end,
	apply = function(self: any, effect: any, duration: number)
		row(APPLY, self.index, effect.id, bits(duration))
	end,
	damage = function(self: any, amount: number)
		row(DAMAGE, self.index, bits(amount))
		self.health = f32(self.health - amount)
	end,
	heal = function(self: any, amount: number)
		row(HEAL, self.index, bits(amount))
		HealthComp.heal(self, amount)
	end,
})

local ProbeBuilding = class({
	components = { BuildingComp = true, HealthComp = true },
	hitSize = function(self: any): number
		return self.block.size * 8
	end,
	hitbox = function(self: any, out: any)
		out:setCentered(self.x, self.y, self.block.size * 8, self.block.size * 8)
	end,
	damageTeam = function(self: any, team: any, amount: number)
		row(DAMAGE, self.index, team.id, bits(amount))
		self.health = f32(self.health - amount)
	end,
	heal = function(self: any, amount: number)
		row(HEAL, self.index, bits(amount))
		HealthComp.heal(self, amount)
	end,
})

local ProbeBullet = class({
	components = { BulletComp = true },
	hitbox = HitboxComp.hitbox,
	absorb = function(self: any)
		self.absorbed = true
		row(REMOVE, 200 + self.index)
	end,
})

local function newUnit(index: number): any
	return setmetatable({
		index = index,
		x = 0,
		y = 0,
		vel = Vec2.new(),
		deltaX = 0,
		deltaY = 0,
		rotation = 0,
		elevation = 0,
		health = 0,
		maxHealth = 1,
		shield = 0,
		shieldAlpha = 0,
		healthMultiplier = 1,
		damageMultiplier = 1,
		isShooting = false,
	}, ProbeUnit)
end

-- A team's units and buildings, which Java keeps in its TeamData.
type TeamTrees = { team: any, units: any, builds: any }
local present: { TeamTrees } = {}

local function overlapping(team: any, x: number, y: number, width: number, height: number, cons: (any) -> ())
	for _, trees in present do
		if trees.team == team then
			trees.units:intersect(x, y, width, height, cons)
		end
	end
end

local function near(x: number, y: number, range: number, cons: (any) -> ()): (any) -> ()
	return function(e: any)
		if e:within(x, y, f32(range + f32(Sized.hitSize(e) / 2))) then
			cons(e)
		end
	end
end

local function nearbyBuildings(x: number, y: number, range: number, cons: (any) -> ())
	local found = {}
	for _, trees in present do
		trees.builds:intersect(f32(x - range), f32(y - range), f32(range * 2), f32(range * 2), function(b: any)
			table.insert(found, b)
		end)
	end
	for _, b in found do
		near(x, y, range, cons)(b)
	end
end

local canCreate = true
local lightningType: any = nil

local standIns: { [string]: any } = {
	Units = {
		nearby = function(team: any?, x: number, y: number, range: number, cons: (any) -> ())
			for _, trees in present do
				if team == nil or trees.team == team then
					local size = f32(range * 2)
					overlapping(trees.team, f32(x - range), f32(y - range), size, size, near(x, y, range, cons))
				end
			end
		end,
		nearbyEnemies = function(team: any, x: number, y: number, width: number, height: number, cons: (any) -> ())
			for _, trees in present do
				if trees.team ~= team then
					overlapping(trees.team, x, y, width, height, cons)
				end
			end
		end,
		nearbyBuildings = nearbyBuildings,
		canCreate = function(team: any, unitType: any): boolean
			assert.equal(team, units.owner.team)
			assert.equal(unitType.name, "rodustry-spawned")
			return canCreate
		end,
		notifyUnitSpawn = function(unit: any)
			assert.equal(unit.index, 50)
		end,
	},
	Call = {
		unitSafeDeath = function(unit: any)
			unit:remove()
		end,
	},
	Damage = {
		findAbsorber = function(team: any, x1: number, y1: number, x2: number, y2: number): any
			local absorber: any = nil
			local found = World.raycast(
				World.toTile(x1),
				World.toTile(y1),
				World.toTile(x2),
				World.toTile(y2),
				function(x: number, y: number): boolean
					absorber = Vars.world:build(x, y)
					return absorber ~= nil and absorber.team ~= team and absorber.block.absorbLasers
				end
			)
			return if found then absorber else nil
		end,
		applySuppression = function(
			team: any,
			x: number,
			y: number,
			range: number,
			reload: number,
			maxDelay: number,
			particleChance: number,
			source: any,
			color: any
		)
			-- headless, Java does nothing with these three
			assert.equal(maxDelay > 0 and particleChance, 13)
			assert.equal(source, units.owner)
			nearbyBuildings(x, y, range, function(b: any)
				if b.team ~= team and not b.block.privileged then
					row(SUPPRESS, b.index, bits(f32(reload + 1)), Num.int32(color:rgba8888()))
				end
			end)
		end,
	},
	Puddles = {
		get = function(tile: any): any
			return Vars.world.tiles:getPuddle(tile:array())
		end,
		deposit = function(tile: any, liquid: any, amount: number)
			assert.equal(Vars.world.tiles:getPuddle(tile:array()), nil)
			-- a new Puddle's lastRipple and effectTime
			Mathf.random(40)
			Mathf.random(50)
			Vars.world.tiles:setPuddle(tile:array(), { liquid = liquid, amount = Num.min(amount, 70) })
		end,
	},
	Lightning = {
		create = function(team: any, color: any, damage: number, x: number, y: number, angle: number, length: number)
			for i = 1, length // 2 do
				if i == 1 then
					row(LIGHTNING, bits(x), bits(y), bits(angle), bits(damage), team.id)
				end
				Mathf.range(3)
				Mathf.range(3)
			end
			lightningType.count = length // 2
			row(LIGHTNING, Num.int32(color:rgba8888()))
		end,
	},
}

local spawned: any = { name = "rodustry-spawned", made = 0, ready = {} }
for i = 0, 15 do
	spawned.ready[i + 1] = newUnit(50 + i)
end

function spawned.create(self: any, team: any): any
	row(SPAWN, self.made, team.id)
	self.made += 1
	return self.ready[self.made]
end

function spawned.spawn(self: any, team: any, x: number, y: number): any
	row(SPAWN, self.made, team.id, bits(x), bits(y))
	self.made += 1
	return self.ready[self.made]
end

-- The bullet a MoveLightning ability fires beside its lightning.
local function probeBulletType(): any
	local out = BulletType.new(1, 1)
	out.create = function(
		_self: any,
		by: any,
		shooter: any,
		team: any,
		x: number,
		y: number,
		angle: number,
		damage: number,
		velocityScl: number,
		lifetimeScl: number,
		data: any,
		mover: any,
		aimX: number,
		aimY: number,
		target: any
	): any
		assert.equal(by, units.owner)
		assert.equal(data, nil)
		row(
			CREATE,
			bits(x),
			bits(y),
			bits(angle),
			bits(damage),
			bits(velocityScl),
			bits(lifetimeScl),
			bits(mover ~= nil),
			bits(aimX),
			bits(aimY),
			bits(target ~= nil),
			bits(shooter == by),
			team.id
		)
		return nil
	end
	return out
end

local function half(rand: any, usual: number, from: number, to: number): number
	return if rand:randomInt(1) == 0 then usual else rand:random(from, to)
end

local TEAMS = { Team.sharded, Team.crux, Team.derelict }

local function randomTeam(rand: any): any
	return TEAMS[math.min(rand:randomInt(4) // 2, 2) + 1]
end

-- Runs a case as VectorsUnits.runAbility does, and returns what is wrong with it, if anything.
local function run(kind: string, caseSeed: number, ability: any, want: any): string?
	local rand = Rand.new(caseSeed)
	Time.clear()
	local log = units.startLog(want)
	for i, name in EFFECT_FIELDS do
		if ability[name] ~= nil and not (kind == "StatusField" and name == "effect") then
			ability[name] = units.probeEffect(i)
		end
	end
	if kind == "UnitSpawn" or kind == "SpawnDeath" then
		ability.unit = spawned
	elseif kind == "MoveLightning" then
		ability.bullet = if rand:randomInt(2) == 0 then nil else probeBulletType()
	elseif kind == "ShieldArc" then
		ability.color = if rand:randomInt(1) == 0 then nil else Color.valueOf("12ab34")
	end

	local rules = Vars.state.rules
	rules.unitHealthMultiplier = half(rand, 1, 0.5, 2)
	rules.unitDamageMultiplier = half(rand, 1, 0.5, 2)
	rules.unitBuildSpeedMultiplier = half(rand, 1, 0.5, 2)
	rules.coreCapture = rand:randomInt(1) == 0

	local trees: { [any]: TeamTrees } = {}
	present = {}
	for i, team in TEAMS do
		present[i] = { team = team, units = QuadTree.new(bounds), builds = QuadTree.new(bounds) }
		trees[team] = present[i]
	end

	local all = {}
	for i = 0, UNITS - 1 do
		local u = newUnit(i)
		u.type = Vars.content:unit(UNIT_TYPES[rand:randomInt(#UNIT_TYPES - 1) + 1])
		u.hitSize = rand:random(4, 40)
		u.maxHealth = rand:random(50, 400)
		u.health = f32(u.maxHealth * rand:random(f32(0.1), 1))
		u.team = if i == 0 then Team.sharded else randomTeam(rand)
		u.shield = if rand:randomInt(1) == 0 then 0 else rand:random(80)
		all[i + 1] = u
	end
	local unit = all[1]
	units.owner = unit

	local tiles = Vars.world.tiles
	local blocks = { Blocks.duo, Blocks.router, Blocks.worldProcessor, Blocks.scrapWallLarge, Blocks.shockMine }
	local builds, standing = {}, {}
	for i = 0, BUILDS + WALLS - 1 do
		local b: any = setmetatable({ index = 20 + i }, ProbeBuilding)
		b.block = if i >= BUILDS then Blocks.plastaniumWall else blocks[rand:randomInt(#blocks - 1) + 1]
		b.team = randomTeam(rand)
		b.maxHealth = rand:random(50, 400)
		b.health = if rand:randomInt(2) == 0 then b.maxHealth else f32(b.maxHealth * rand:random(f32(0.1), 1))
		local tx = 30 + rand:randomInt(-9, 9)
		local ty = 30 + rand:randomInt(-9, 9)
		b.x, b.y = tx * 8, ty * 8
		if i >= BUILDS and kind == "EnergyField" then
			local tile = Vars.world:tile(tx, ty)
			tile.build = b
			table.insert(standing, tile)
		end
		trees[b.team].builds:insert(b)
		builds[i + 1] = b
	end

	local bulletTypes = {}
	for i = 0, 2 do
		local multiplier = half(rand, 1, f32(0.2), 2)
		bulletTypes[i + 1] = {
			absorbable = i ~= 1,
			reflectable = i ~= 2,
			shieldDamage = function(_self: any, b: any): number
				return f32(b.damage * multiplier)
			end,
		}
	end

	if kind == "LiquidRegen" then
		for x = 22, 37 do
			for y = 22, 37 do
				if rand:randomInt(2) ~= 0 then
					local liquid = if rand:randomInt(3) == 3 then Liquids.oil else Liquids.water
					tiles:setPuddle(Vars.world:packArray(x, y), { liquid = liquid, amount = rand:random(70) })
				end
			end
		end
	end
	local amounts: { [number]: number } = {}
	for i = 0, WORLD * WORLD - 1 do
		local puddle = tiles:getPuddle(i)
		amounts[i] = if puddle ~= nil then puddle.amount else 0
	end

	Vars.headless = not (kind == "MoveEffect" and rand:randomInt(7) ~= 0)
	Vars.player = { team = Team.sharded }
	Mathf.rand:setSeed(caseSeed + 1)
	ability:created(unit)
	for tick = 0, TICKS - 1 do
		local delta = DELTAS[rand:randomInt(#DELTAS - 1) + 1]
		Time.setDeltaProvider(function()
			return delta
		end)
		Time.update()
		for i, u in all do
			local spread = if rand:randomInt(1) == 0 then 50 else 140
			if i == 1 then
				spread = 12
			end
			u.x = f32(240 + rand:range(spread))
			u.y = f32(240 + rand:range(spread))
			u.rotation = rand:random(360)
			u.vel.x = rand:range(3)
			u.vel.y = rand:range(3)
			u.deltaX = rand:range(20)
			u.deltaY = rand:range(20)
			u.elevation = rand:randomInt(1)
			u.missile = rand:randomInt(4) == 0
			u.canTarget = rand:randomInt(5) ~= 0
			if rand:randomInt(5) == 0 then
				u.health = f32(u.maxHealth * rand:random(f32(0.02), 1))
			end
		end
		unit.isShooting = rand:randomInt(3) ~= 0
		unit.fog = rand:randomInt(5) == 0
		unit.damageMultiplier = half(rand, 1, 0.5, 2)
		unit.healthMultiplier = 1
		for _, team in present do
			team.units:clear()
		end
		for _, u in all do
			trees[u.team].units:insert(u)
		end
		local tree = Groups.bullet:tree()
		tree:clear()
		local bullets = {}
		for i = 0, BULLETS - 1 do
			local b: any = setmetatable({ index = i, vel = Vec2.new(), hitSize = 4 }, ProbeBullet)
			b.buildingDamageMultiplier = 0
			b.absorbed = false
			b.type = bulletTypes[rand:randomInt(#bulletTypes - 1) + 1]
			b.team = if rand:randomInt(4) == 0 then Team.sharded else Team.crux
			b.x = f32(unit.x + rand:range(80))
			b.y = f32(unit.y + rand:range(80))
			b.vel.x = if rand:randomInt(7) == 0 then 0 else rand:range(6)
			b.vel.y = if b.vel.x == 0 then 0 else rand:range(6)
			b.deltaX = rand:range(20)
			b.deltaY = rand:range(20)
			b.damage = rand:random(1, 40)
			b.lifetime = rand:random(10, 90)
			b.time = rand:random(9)
			tree:insert(b)
			bullets[i + 1] = b
		end
		spawned.made = 0
		canCreate = rand:randomInt(3) ~= 0
		lightningType.count = 0

		ability:update(unit)
		local dies = tick == TICKS - 1
		if kind == "SpawnDeath" or kind == "LiquidExplode" then
			dies = tick % 8 == 7
		end
		if dies then
			ability:death(unit)
		end

		for i, name in STATE_FIELDS do
			if ability[name] ~= nil then
				row(STATE, i - 1, bits(ability[name]))
			end
		end
		if lightningType.count > 0 then
			row(LIGHTNING, lightningType.count)
		end
		for i = 1, spawned.made do
			local u = spawned.ready[i]
			row(SPAWN, i - 1, bits(u.x), bits(u.y), bits(u.rotation))
		end
		for _, u in all do
			row(
				UNIT,
				u.index,
				bits(u.x),
				bits(u.y),
				bits(u.vel.x),
				bits(u.vel.y),
				bits(u.health),
				bits(u.shield),
				bits(u.shieldAlpha)
			)
		end
		row(UNIT, bits(unit.healthMultiplier))
		for _, b in builds do
			row(BUILD, b.index, bits(b.health))
		end
		for _, b in bullets do
			row(
				BULLET,
				bits(b.x),
				bits(b.y),
				bits(b.vel.x),
				bits(b.vel.y),
				bits(b.time),
				b.team.id,
				bits(b.owner == unit),
				bits(b.buildingDamageMultiplier),
				bits(b.absorbed)
			)
		end
		if kind == "LiquidRegen" or kind == "LiquidExplode" then
			for i = 0, WORLD * WORLD - 1 do
				local puddle = tiles:getPuddle(i)
				local amount = if puddle ~= nil then puddle.amount else 0
				if amount ~= amounts[i] then
					row(PUDDLE, i, puddle.liquid.id, bits(amount))
				end
				if kind == "LiquidExplode" then
					tiles:setPuddle(i, nil)
				else
					amounts[i] = amount
				end
			end
		end
		local _, low0 = Mathf.rand:getState(0)
		local _, low1 = Mathf.rand:getState(1)
		row(RAND, Num.int32(low0), Num.int32(low1))
		if log.bad ~= nil then
			return `tick {tick}, {log.bad}`
		end
	end
	row(DRAWS, Mathf.rand:nextInt())
	for _, tile in standing do
		tile.build = nil
	end
	for i = 0, WORLD * WORLD - 1 do
		tiles:setPuddle(i, nil)
	end
	return units.endLog(want)
end

local FX = { absorb = 20, shieldBreak = 21, arcShieldBreak = 22, healBlockFull = 23 }

-- Runs with the stand-ins, probe effects, content and a world of empty tiles, and puts everything back.
local function withGame(body: () -> ())
	local needs, fx: any = Needs, Fx
	local before: { [string]: any } = {}
	for _, name in { "content", "world", "state", "headless", "player" } do
		before[name] = (Vars :: any)[name]
	end
	local neededBefore, effectsBefore = table.clone(needs), {}
	local resident = { id = 0 }
	local function onCreate(e: any)
		row(EVENT, 0, e.unit.index, bits(e.spawner == nil), bits(e.spawnerUnit == units.owner))
	end
	Events.on(EventType.UnitCreateEvent, onCreate)
	local ok, err = pcall(function()
		Vars.init()
		Vars.content:createBaseContent()
		Vars.content:init()
		local world: any = World.new()
		Vars.world = world
		world:resize(WORLD, WORLD)
		for y = 0, WORLD - 1 do
			for x = 0, WORLD - 1 do
				world.tiles:set(x, y, Tile.new(x, y))
			end
		end
		Groups.resize(bounds.x, bounds.y, bounds.width, bounds.height)
		for name, standIn in standIns do
			needs[name] = standIn
		end
		for name, code in FX do
			effectsBefore[name] = fx[name]
			fx[name] = units.probeEffect(code)
		end
		lightningType = { count = 0 }
		-- a group finds nothing in its tree while it is empty, and the probes are only in the tree
		Groups.bullet:add(resident)
		body()
	end)
	Groups.bullet:remove(resident)
	Events.remove(EventType.UnitCreateEvent, onCreate)
	for name in FX do
		if effectsBefore[name] ~= nil then
			fx[name] = effectsBefore[name]
		end
	end
	for name, value in neededBefore do
		needs[name] = value
	end
	for _, name in { "content", "world", "state", "headless", "player" } do
		(Vars :: any)[name] = before[name]
	end
	units.owner = nil
	Groups.bullet:tree():clear()
	Time.clear()
	Time.setDeltaProvider(function()
		return 1
	end)
	if not ok then
		error(err, 0)
	end
end

local function abilityClass(kind: string): any
	return (require :: any)(`../../../../src/core/entities/abilities/{kind}Ability`)
end

local KINDS = {
	"ForceField",
	"ShieldArc",
	"RepairField",
	"EnergyField",
	"ShieldRegenField",
	"StatusField",
	"SuppressionField",
	"UnitSpawn",
	"SpawnDeath",
	"LiquidRegen",
	"LiquidExplode",
	"MoveEffect",
	"MoveLightning",
	"Regen",
	"ArmorPlate",
}

return keep({}, {
	["abilities of every kind, made from random fields and every unit type's own, do what Java's do"] = function()
		withGame(function()
			local data = units.read("abilities")
			assert.equal(data.ticks, TICKS)
			local seen: { [string]: number } = {}
			local own = 0
			for index, case in data.cases do
				local kind, ability = case.kind, nil :: any
				if kind ~= nil then
					ability = abilityClass(kind).new()
					units.setAll(ability, case.ability)
					if kind == "StatusField" then
						ability.effect = StatusEffects.overclock
					elseif kind == "LiquidRegen" then
						ability.liquid = Liquids.water
					end
					seen[kind] = (seen[kind] or 0) + 1
				else
					ability = Vars.content:unit(case.unit).abilities:get(case.index):copy()
					for _, name in KINDS do
						if abilityClass(name).instanceOf(ability) then
							kind = name
						end
					end
					own += 1
				end
				local wrong = run(kind, case.seed, ability, case.log)
				assert.equal(wrong, nil, `case {index}, {case.unit or ""} {kind}`)
			end
			for _, kind in KINDS do
				assert.truthy((seen[kind] or 0) >= 3, kind)
			end
			local expected = 0
			for _, unitType in Vars.content:units() do
				expected += unitType.abilities.size
			end
			assert.equal(own, expected, "every unit type's own abilities")
		end)
	end,
})
