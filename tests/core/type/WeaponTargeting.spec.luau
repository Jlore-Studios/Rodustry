--!strict
-- Rodustry: original file (GPL-3.0).
-- Weapons that find their own targets (src/core/type/Weapon.luau and weapons/), held to Java's bit for bit
-- (tools/extract/VectorsUnits.java, targeting): 160 weapons of random fields, of the four kinds that search, each on a
-- real unit for 24 ticks. Around it other units, buildings and bullets move, die, hide and change health at random.
-- Each tick logs what findTarget finds, what checkTarget says of a unit, a building, a bullet and (Weapon's own) none, and what update
-- aims at and fires, with the missile's shooter handed to its bullets.
--
-- The units are upstream's classes (src/core/gen/EntityMapping.luau). The buildings and bullets are probes that only the trees hold.

local assert = require("../../assert")
local keep = require("../../keep")
local units = require("../../units")
local BlockIndexer = require("../../../src/core/ai/BlockIndexer")
local Blocks = require("../../../src/core/content/Blocks")
local BulletType = require("../../../src/core/entities/bullet/BulletType")
local Groups = require("../../../src/core/gen/Groups")
local HealthComp = require("../../../src/core/entities/comp/HealthComp")
local HitboxComp = require("../../../src/core/entities/comp/HitboxComp")
local Mathf = require("../../../src/core/arc/math/Mathf")
local MissileAI = require("../../../src/core/ai/types/MissileAI")
local PointDefenseBulletWeapon = require("../../../src/core/type/weapons/PointDefenseBulletWeapon")
local PointDefenseWeapon = require("../../../src/core/type/weapons/PointDefenseWeapon")
local PosComp = require("../../../src/core/entities/comp/PosComp")
local Position = require("../../../src/core/arc/math/geom/Position")
local QuadTree = require("../../../src/core/arc/math/geom/QuadTree")
local Rand = require("../../../src/core/arc/math/Rand")
local Rect = require("../../../src/core/arc/math/geom/Rect")
local RepairBeamWeapon = require("../../../src/core/type/weapons/RepairBeamWeapon")
local Rules = require("../../../src/core/game/Rules")
local Seq = require("../../../src/core/arc/struct/Seq")
local Team = require("../../../src/core/game/Team")
local Teams = require("../../../src/core/game/Teams")
local Time = require("../../../src/core/arc/util/Time")
local Vars = require("../../../src/core/Vars")
local Weapon = require("../../../src/core/type/Weapon")
local World = require("../../../src/core/core/World")

local f32 = require("../../../src/core/java/Num").f32
local bits, row = units.bits, units.row

-- What a row is: its first value.
local CREATE, HEAL, REMOVE, DRAWS, DAMAGE, TARGET = 1, 7, 8, 9, 11, 29
local TICKS, AROUND = 24, 10
local DELTAS = { 1, 1, 0.5, 1.75, 3, 5 }
local UNIT_TYPES = { "dagger", "flare", "mono", "nova", "zenith", "risso", "crawler", "quasar", "horizon", "stell" }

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

local ProbeBuilding = class({
	components = { BuildingComp = true, HealthComp = true, TeamComp = true },
	hitSize = function(self: any): number
		return self.block.size * 8
	end,
	hitbox = function(self: any, out: any)
		out:setCentered(self.x, self.y, self.block.size * 8, self.block.size * 8)
	end,
	isValid = function(self: any): boolean
		return self.valid
	end,
	isDiscovered = function(self: any, _viewer: any): boolean
		return self.discovered
	end,
	wasRecentlyDamaged = function(_self: any): boolean
		return false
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
	components = { BulletComp = true, HitboxComp = true, TeamComp = true },
	hitbox = HitboxComp.hitbox,
	isAdded = function(_self: any): boolean
		return true
	end,
	-- BulletComp's: a bullet that doesn't move has the rotation it was given.
	rotation = function(self: any, angle: number?): number
		if angle ~= nil then
			self.rotationField = angle
		end
		return self.rotationField
	end,
	remove = function(self: any)
		row(REMOVE, if self.index == nil then 0 else 200 + self.index)
	end,
})

local function probeBulletType(from: any): any
	local out = from:copy()
	out.shootEffect = units.probeEffect(1)
	out.smokeEffect = units.probeEffect(2)
	out.chargeEffect = units.probeEffect(3)
	out.hitEffect = units.probeEffect(4)
	out.create = function(
		self: any,
		by: any,
		shooter: any,
		team: any,
		x: number,
		y: number,
		angle: number,
		damage: number,
		velocityScl: number,
		lifetimeScl: number,
		_data: any,
		mover: any,
		aimX: number,
		aimY: number,
		target: any
	): any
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
		return setmetatable({
			type = self,
			lifetime = 30,
			time = 0,
			x = x,
			y = y,
			rotationField = angle,
			aimX = aimX,
			aimY = aimY,
		}, ProbeBullet)
	end
	return out
end

local KINDS: { any } = { Weapon, PointDefenseWeapon, PointDefenseBulletWeapon, RepairBeamWeapon }
local bounds = Rect.new(-500, -500, 1000, 1000)

local function pick(rand: any, list: { any }): any
	return list[rand:randomInt(#list - 1) + 1]
end

-- Mirrors VectorsUnits.targeting, one draw for one.
local function run(case: any, index: number)
	local blocks =
		{ Blocks.duo, Blocks.conveyor, Blocks.router, Blocks.scrapWallLarge, Blocks.shockMine, Blocks.thoriumReactor }
	local teams = { Team.sharded, Team.crux, Team.derelict, Team.malis }
	local kind = index % 4
	local rand = Rand.new(case.seed)
	Groups.clear()
	Time.clear()
	Vars.state.rules = Rules.new()
	Vars.state.teams = Teams.new()
	Vars.state.rules.unitCap = 1000
	Vars.indexer = BlockIndexer.new()
	Vars.indexer.activeTeams = Seq.new()
	for _, team in teams do
		local data = team:data()
		Vars.state.teams.present:add(data)
		data.unitTree = QuadTree.new(bounds)
		data.buildingTree = QuadTree.new(bounds)
		Vars.indexer.activeTeams:add(team)
	end
	-- a group finds nothing in its tree while it is empty, and the probes are only in the tree
	local resident: any = { id = 0 }
	function resident.remove(self: any)
		Groups.bullet:remove(self)
	end
	Groups.bullet:add(resident)

	Mathf.rand:setSeed(case.seed)
	local around, numbers = {}, {}
	for i = 1, AROUND do
		local type = Vars.content:unit(pick(rand, UNIT_TYPES))
		local u = type:create(if i == 1 then teams[1] else pick(rand, teams))
		u:add()
		around[i] = u
		numbers[u] = i
	end
	local unit = around[1]
	units.owner = unit
	if rand:randomInt(2) == 0 then
		local ai = MissileAI.new()
		ai.shooter = if rand:randomInt(3) == 0 then unit else around[2]
		unit:setController(ai)
	end
	local builds = {}
	for i = 1, AROUND do
		local b: any = setmetatable({ index = i - 1 }, ProbeBuilding)
		b.block = pick(rand, blocks)
		b.team = pick(rand, teams)
		b.maxHealth = 100
		b.health = 100
		b.dead = false
		b.x = rand:randomInt(-20, 20) * 8
		b.y = rand:randomInt(-20, 20) * 8
		b.team:data().buildingTree:insert(b)
		builds[i] = b
	end
	-- 0, or 1 + a unit's place among units, a building's 20 + its place or a bullet's 200
	local function found(t: any): number
		if t == nil then
			return 0
		end
		return numbers[t] or (if t.components == ProbeBullet.components then 200 else 20) + t.index
	end

	local w: any = KINDS[kind + 1].new()
	local speed = rand:random(1, 9)
	local b = probeBulletType(BulletType.new(speed, rand:random(1, 30)))
	b.range = rand:random(40, 260)
	b.keepVelocity = rand:randomInt(1) == 0
	b.collidesAir = rand:randomInt(3) ~= 0
	b.collidesGround = rand:randomInt(3) ~= 0
	w.bullet = b
	w.ejectEffect = units.probeEffect(5)
	if kind == 1 then
		w.beamEffect = units.probeEffect(6)
	elseif kind == 3 then
		w.healEffect = units.probeEffect(6)
		w.targetUnits = rand:randomInt(3) ~= 0
		w.targetBuildings = rand:randomInt(3) ~= 0
	elseif kind == 2 then
		w.damageTargetWeight = rand:random(400)
	end
	w.autoTarget = true
	w.controllable = false
	w.rotate = true
	w.predictTarget = rand:randomInt(3) ~= 0
	w.x = rand:range(12)
	w.y = rand:range(12)
	w.shootY = rand:range(30)
	w.reload = rand:random(1, 6)
	w.rotateSpeed = 360
	w.shootCone = 60
	w.targetInterval = rand:random(1, 6)
	w.targetSwitchInterval = rand:random(1, 6)
	w:init()
	local mount = w.mountType(w)
	unit.mounts = { mount }
	local under = unit.type.targetUnderBlocks

	for _ = 1, TICKS do
		local delta = pick(rand, DELTAS)
		Time.setDeltaProvider(function()
			return delta
		end)
		Time.update()
		for _, team in teams do
			team:data().unitTree:clear()
		end
		for i, u in around do
			local spread = if i == 1 then 20 else 200
			local x = rand:range(spread)
			u:set(x, rand:range(spread))
			u.rotation = rand:random(360)
			u.elevation = rand:randomInt(1)
			u.deltaX = rand:range(8)
			u.deltaY = rand:range(8)
			u.health = if rand:randomInt(2) == 0 then u.maxHealth else f32(u.maxHealth * rand:random(f32(0.1), 1))
			u.dead = i ~= 1 and rand:randomInt(6) == 0
			u.team:data().unitTree:insert(u)
		end
		for _, o in builds do
			o.health = if rand:randomInt(1) == 0 then 100 else rand:random(10, 99)
			o.valid = rand:randomInt(5) ~= 0
			o.discovered = rand:randomInt(5) ~= 0
		end
		local tree = Groups.bullet:tree()
		tree:clear()
		local bullets = {}
		for i = 1, AROUND do
			local o: any = setmetatable({ index = i - 1, hitSize = 4, deltaX = 0, deltaY = 0 }, ProbeBullet)
			o.type = BulletType.new(1, 1)
			o.type.hittable = rand:randomInt(4) ~= 0
			o.type.collidesAir = rand:randomInt(2) ~= 0
			o.type.collidesTiles = rand:randomInt(1) ~= 0
			o.team = pick(rand, teams)
			o.damage = rand:random(1, 80)
			o.x = rand:range(200)
			o.y = rand:range(200)
			tree:insert(o)
			bullets[i] = o
		end
		unit.type.targetUnderBlocks = rand:randomInt(1) == 0

		local x, y = rand:range(100), rand:range(100)
		local range = rand:random(20, 300)
		local air = rand:randomInt(2) ~= 0
		local ground = rand:randomInt(2) ~= 0
		row(TARGET, found(w:findTarget(unit, x, y, range, air, ground)))
		local some = { pick(rand, around), pick(rand, builds), pick(rand, bullets) }
		for _, t in some do
			row(TARGET, bits(w:checkTarget(unit, t, x, y, range)))
		end
		if kind == 0 then
			row(TARGET, bits(w:checkTarget(unit, nil, x, y, range)))
		end

		w:update(unit, mount)
		row(
			TARGET,
			found(mount.target),
			bits(mount.aimX),
			bits(mount.aimY),
			bits(mount.shoot),
			bits(mount.rotation),
			bits(mount.retarget),
			bits(mount.reload)
		)
		for _, u in around do
			row(TARGET, bits(u.health))
		end
		for _, o in bullets do
			row(TARGET, bits(o.damage))
		end
	end
	row(DRAWS, Mathf.rand:nextInt())
	unit.type.targetUnderBlocks = under
end

-- The fields of Vars the test sets.
local KEPT = { "content", "logicVars", "indexer", "world", "state" }

return keep({}, {
	["weapons find, keep, lead and fire at Java's targets"] = function()
		local before: { [string]: any } = {}
		for _, name in KEPT do
			before[name] = (Vars :: any)[name]
		end
		local wrong: { string } = {}
		local ok, err = pcall(function()
			Vars.init()
			Vars.content:createBaseContent()
			Vars.content:init()
			-- adding a unit makes the physics' trees, over the world's bounds
			Vars.world = World.new()
			Groups.resize(bounds.x, bounds.y, bounds.width, bounds.height)
			for i, case in units.read("targeting").cases do
				units.startLog(case.log)
				run(case, i - 1)
				local bad = units.endLog(case.log)
				if bad ~= nil then
					table.insert(wrong, `{case.name}: {bad}`)
				end
			end
		end)
		Groups.clear()
		units.owner = nil
		Time.clear()
		Time.setDeltaProvider(function()
			return 1
		end)
		for _, name in KEPT do
			(Vars :: any)[name] = before[name]
		end
		Vars.init()
		if not ok then
			error(err, 0)
		end
		assert.equal(#wrong, 0, table.concat(wrong, "\n", 1, math.min(#wrong, 5)))
	end,
})
