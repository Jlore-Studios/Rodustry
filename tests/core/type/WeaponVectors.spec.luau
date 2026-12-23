--!strict
-- Rodustry: original file (GPL-3.0).
-- The weapons at work (src/core/type/Weapon.luau, src/core/type/weapons/): every unit type's own weapons, and 240 made
-- from random fields, fire for a while from a unit that moves at random. Every mount, bullet, effect, status and heal
-- is held to Java's, bit for bit, tick by tick (tools/extract/VectorsUnits.java).
--
-- A run's log is rows of ints, a float as its bits. Java's file has a hash over every row, and some rows in full: the
-- first ones, every sixteenth and the last, each with the hash up to it, so a failure says where the two part.

local assert = require("../../assert")
local keep = require("../../keep")
local Angles = require("../../../src/core/arc/math/Angles")
local Blocks = require("../../../src/core/content/Blocks")
local BuildPlan = require("../../../src/core/entities/units/BuildPlan")
local BuildWeapon = require("../../../src/core/type/weapons/BuildWeapon")
local BulletType = require("../../../src/core/entities/bullet/BulletType")
local Bullets = require("../../../src/core/content/Bullets")
local Effect = require("../../../src/core/entities/Effect")
local Mathf = require("../../../src/core/arc/math/Mathf")
local MineWeapon = require("../../../src/core/type/weapons/MineWeapon")
local Num = require("../../../src/core/java/Num")
local PointDefenseBulletWeapon = require("../../../src/core/type/weapons/PointDefenseBulletWeapon")
local PointDefenseWeapon = require("../../../src/core/type/weapons/PointDefenseWeapon")
local Position = require("../../../src/core/arc/math/geom/Position")
local Rand = require("../../../src/core/arc/math/Rand")
local RepairBeamWeapon = require("../../../src/core/type/weapons/RepairBeamWeapon")
local ShootAlternate = require("../../../src/core/entities/pattern/ShootAlternate")
local Team = require("../../../src/core/game/Team")
local Tile = require("../../../src/core/world/Tile")
local Time = require("../../../src/core/arc/util/Time")
local Vars = require("../../../src/core/Vars")
local Vec2 = require("../../../src/core/arc/math/geom/Vec2")
local Weapon = require("../../../src/core/type/Weapon")
local World = require("../../../src/core/core/World")
local units = require("../../units")

local f32 = Num.f32
local bits, float, row = units.bits, units.float, units.row

-- What a row is: its first value.
local CREATE, APPLY, MOUNT, UNIT, BULLET, HEAL, REMOVE, DRAWS = 1, 3, 4, 5, 6, 7, 8, 9

local Probe = {}
Probe.__index = Probe
Probe.angleTo = Position.angleTo
Probe.dst2 = Position.dst2
Probe.dst = Position.dst
Probe.within = Position.within

function Probe.getX(self: any): number
	return self.x
end
function Probe.getY(self: any): number
	return self.y
end
function Probe.set(self: any, x: number, y: number)
	self.x = x
	self.y = y
end
function Probe.isAdded(self: any): boolean
	return self.added
end
function Probe.isValid(_self: any): boolean
	return true
end
function Probe.damaged(_self: any): boolean
	return true
end
function Probe.isRemote(_self: any): boolean
	return false
end
function Probe.canShoot(self: any): boolean
	return self.can
end
function Probe.mining(self: any): boolean
	return self.mines
end
function Probe.activelyBuilding(self: any): boolean
	return self.builds
end
function Probe.buildPlan(self: any): any
	return self.plan
end
function Probe.deltaLen(self: any): number
	return Mathf.len(self.deltaX, self.deltaY)
end
function Probe.wasRecentlyDamaged(self: any): boolean
	return self.recent
end
function Probe.apply(_self: any, effect: any, duration: number)
	row(APPLY, effect.id, bits(duration))
end
function Probe.heal(_self: any, amount: number)
	row(HEAL, bits(amount))
end
function Probe.remove(_self: any)
	row(REMOVE, 0)
end
-- A bullet's rotation is a method, as BulletComp's is: with an angle it sets it. One that doesn't move has the rotation it
-- was given.
local function bulletRotation(self: any, angle: number?): number
	if angle ~= nil then
		self.rotationField = angle
	end
	return self.rotationField
end

local function probe(components: { string }, fields: { [string]: any }): any
	local self: any = setmetatable({ x = 0, y = 0, rotation = 0, time = 0, added = true, components = {} }, Probe)
	for _, name in components do
		self.components[name] = true
	end
	for name, value in fields do
		self[name] = value
	end
	return self
end

local function probeBulletType(from: any, life: number): any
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
		data: any,
		mover: any,
		aimX: number,
		aimY: number,
		target: any
	): any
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
		return probe({ "BulletComp" }, {
			type = self,
			lifetime = life,
			x = x,
			y = y,
			rotation = bulletRotation,
			rotationField = angle,
			aimX = aimX,
			aimY = aimY,
			keepAlive = false,
		})
	end
	return out
end

local function logMounts(unit: any)
	for i, m in unit.mounts do
		row(
			MOUNT,
			i - 1,
			bits(m.reload),
			bits(m.rotation),
			bits(m.recoil),
			bits(m.targetRotation),
			bits(m.heat),
			bits(m.warmup),
			bits(m.charging),
			bits(m.charge),
			bits(m.smoothReload),
			bits(m.aimX),
			bits(m.aimY),
			bits(m.shoot),
			bits(m.rotate),
			bits(m.side),
			m.totalShots,
			m.barrelCounter,
			bits(m.lastLength),
			bits(m.retarget),
			bits(m.target ~= nil)
		)
		if m.lastEnd ~= nil then
			row(MOUNT, bits(m.lastEnd.x), bits(m.lastEnd.y), bits(m.strength), bits(m.effectTimer))
		end
		if m.recoils ~= nil then
			for _, r in m.recoils do
				row(MOUNT, bits(r))
			end
		end
		local b = m.bullet
		if b ~= nil then
			row(
				BULLET,
				bits(b.x),
				bits(b.y),
				bits(b:rotation()),
				bits(b.aimX),
				bits(b.aimY),
				bits(b.time),
				bits(b.keepAlive)
			)
		end
	end
	row(UNIT, bits(unit.vel.x), bits(unit.vel.y))
end

local DELTAS = { 1, 1, 0.5, 1.75, 3, 5 }

-- The next tick's inputs, drawn as VectorsUnits.step draws them.
local function step(rand: any, unit: any, tick: number)
	local delta = DELTAS[rand:randomInt(#DELTAS - 1) + 1]
	if unit.steady then
		delta = 1
	end
	Time.setDeltaProvider(function()
		return delta
	end)
	Time.update()
	unit.rotation = rand:random(360)
	local x = rand:range(200)
	unit:set(x, rand:range(200))
	unit.deltaX = rand:range(3)
	unit.deltaY = rand:range(3)
	unit.reloadMultiplier = if rand:randomInt(1) == 0 then 1 else rand:random(0.5, 3)
	if unit.steady then
		unit.reloadMultiplier = 1
	end
	unit.added = rand:randomInt(8) ~= 0
	unit.damageMultiplier = if rand:randomInt(1) == 0 then 1 else rand:random(0.5, 2)
	local effects = rand:randomInt(4) ~= 0
	unit.can = rand:randomInt(12) ~= 0
	unit.mines = rand:randomInt(2) == 0
	unit.builds = rand:randomInt(2) == 0
	local shoot = rand:randomInt(6) ~= 0
	local rotate = shoot or rand:randomInt(1) == 0
	local near = rand:randomInt(2) == 0
	local angle = f32(unit.rotation + rand:range(if near then 180 else 6))
	local len = rand:random(4, 240)
	local aimX, aimY = f32(unit.x + Angles.trnsx(angle, len)), f32(unit.y + Angles.trnsy(angle, len))
	for _, m in unit.mounts do
		m.allowShootEffects = effects
		if m.weapon.controllable then
			m.shoot = shoot
			m.rotate = rotate
			m.aimX = aimX
			m.aimY = aimY
		end
	end
	for _, m in unit.mounts do
		if m.bullet ~= nil then
			if tick % 40 == 19 then
				m.bullet.type = Bullets.placeholder
			elseif tick % 40 == 39 then
				m.bullet.time = m.bullet.lifetime
			else
				m.bullet.time = f32(m.bullet.time + delta)
			end
		end
	end
end

-- Runs a case, and returns what is wrong with it, if anything.
local function run(caseSeed: number, weapons: { any }, ticks: number, want: any, each: ((any, number) -> ())?): string?
	local rand = Rand.new(caseSeed)
	Mathf.rand:setSeed(caseSeed + 1)
	Time.clear()
	local log = units.startLog(want)
	local unit = probe({ "UnitComp", "HealthComp" }, {
		vel = Vec2.new(),
		team = Team.sharded,
		hitSize = 60,
		damageMultiplier = 1,
		plan = BuildPlan.new(7, -3, 1, Blocks.duo),
		mineTile = Tile.new(5, 9),
		mounts = {},
		steady = caseSeed % 3 == 0,
	})
	for i, weapon in weapons do
		unit.mounts[i] = weapon.mountType(weapon)
	end
	units.owner = unit
	for i = 0, ticks - 1 do
		step(rand, unit, i)
		if each ~= nil then
			each(unit, i)
		end
		for _, m in unit.mounts do
			m.weapon:update(unit, m)
		end
		logMounts(unit)
		if log.bad ~= nil then
			return `tick {i}, {log.bad}`
		end
	end
	row(DRAWS, Mathf.rand:nextInt())
	Time.clear()
	return units.endLog(want)
end

-- Runs the cases with the clock, the content and Effect.shake (the renderer's) replaced, and puts them back.
local function withGame(body: () -> ())
	local content, world, state, shake = Vars.content, Vars.world, Vars.state, Effect.shake
	local ok, err = pcall(function()
		Vars.init()
		Vars.content:createBaseContent()
		Vars.content:init()
		Vars.world = World.new();
		(Effect :: any).shake = function(intensity: number, duration: number)
			assert.equal(intensity, duration)
		end
		body()
	end)
	Vars.content, Vars.world, Vars.state = content, world, state;
	(Effect :: any).shake = shake
	Time.clear()
	Time.setDeltaProvider(function()
		return 1
	end)
	if not ok then
		error(err, 0)
	end
end

local read, setAll = units.read, units.setAll

local KINDS: { [string]: any } = {
	plain = Weapon,
	auto = Weapon,
	defense = PointDefenseWeapon,
	defenseBullet = PointDefenseBulletWeapon,
	["repair"] = RepairBeamWeapon,
	repairAimed = RepairBeamWeapon,
	build = BuildWeapon,
	mine = MineWeapon,
}
local TARGETS: { [string]: boolean } = { auto = true, defense = true, defenseBullet = true, ["repair"] = true }

return keep({}, {
	["every unit type's weapons fire as Java's do"] = function()
		withGame(function()
			local data = read("weapons")
			assert.truthy(#data.cases > 40)
			for _, case in data.cases do
				local unitType = Vars.content:unit(case.unit)
				local weapons = {}
				for i = 0, unitType.weapons.size - 1 do
					local copy = unitType.weapons:get(i):copy()
					copy.bullet = probeBulletType(copy.bullet, 60)
					copy.ejectEffect = units.probeEffect(5)
					table.insert(weapons, copy)
				end
				assert.equal(#weapons, case.weapons, case.unit)
				assert.equal(run(case.seed, weapons, data.ticks, case.log), nil, case.unit)
			end
		end)
	end,

	["weapons of every kind, made from random fields, fire as Java's do"] = function()
		withGame(function()
			local data = read("synthetic")
			assert.equal(#data.cases, 240)
			for index, case in data.cases do
				local bulletType = probeBulletType(BulletType.new(1, 1), float(case.bullet.life[2]))
				local base = BulletType.new(1, 1)
				base.hittable = case.hittable
				Vars.state.rules.unitDamageMultiplier = float(case.rulesDamage)
				setAll(bulletType, case.bullet)
				local weapon = KINDS[case.kind].new()
				weapon.bullet = bulletType
				weapon.ejectEffect = units.probeEffect(5)
				setAll(weapon, case.weapon)
				weapon.shoot = ShootAlternate.new(0)
				setAll(weapon.shoot, case.shoot)
				weapon:init()

				local each = nil
				if TARGETS[case.kind] then
					local at = Rand.new(case.seed + 7)
					local found: any = nil
					weapon.findTarget = function()
						return found
					end
					if case.kind == "auto" then
						weapon.checkTarget = function(_, _, target: any, x: number, y: number, range: number)
							return not target:within(x, y, f32(range * 1.5))
						end
					elseif case.kind == "defense" then
						weapon.beamEffect = units.probeEffect(6)
					elseif case.kind == "repair" then
						weapon.healEffect = units.probeEffect(6)
					end
					local enemies = case.kind == "defense" or case.kind == "defenseBullet"
					local made: any
					if enemies then
						made = probe({ "BulletComp" }, { type = base, damage = float(case.damage) })
					elseif case.building then
						made = probe({ "BuildingComp", "HealthComp" }, {
							block = Blocks.duo,
							maxHealth = float(case.maxHealth),
							hitSize = function()
								return Blocks.duo.size * 8
							end,
						})
					else
						made = probe(
							{ "UnitComp", "HealthComp" },
							{ hitSize = float(case.hitSize), maxHealth = float(case.maxHealth) }
						)
					end
					each = function(unit: any, _tick: number)
						local none, recent = at:randomInt(5) == 0, at:randomInt(1) == 0
						local tx = f32(unit.x + at:range(150))
						local ty = f32(unit.y + at:range(150))
						local usual = at:randomInt(3) ~= 0
						made.team = if usual == enemies then Team.crux else Team.sharded
						made:set(tx, ty)
						made.recent = recent
						found = if none then nil else made
					end
				end
				assert.equal(run(case.seed, { weapon }, data.ticks, case.log, each), nil, `case {index}, {case.kind}`)
			end
		end)
	end,
})
