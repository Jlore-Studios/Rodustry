--!strict
-- Rodustry: original file (GPL-3.0).
-- The defense blocks' buildings at work, held to Java's bit for bit (tools/extract/VectorsDefense.java, which has the
-- same scenarios in the same order). Each scenario drives one block's building step by step with inputs drawn from a
-- Rand of its own, and what the building calls that another folder owns is a probe that logs the call.
--
-- Lightning and Units belong to the bullets lane. Until those modules are here, the scenarios that reach them check
-- that they stop at the missing module instead. Once they are, the probes below take their functions' place.

local assert = require("../../../../assert")
local entities = require("../../../../entities")
local fs = require("@lune/fs")
local json = require("../../../../../tools/json")
local parity: any = require("../../../../../tools/content/parity")
local Blocks: any = require("../../../../../src/core/content/Blocks")
local AutoDoor: any = require("../../../../../src/core/world/blocks/defense/AutoDoor")
local BaseShield: any = require("../../../../../src/core/world/blocks/defense/BaseShield")
local BulletType: any = require("../../../../../src/core/entities/bullet/BulletType")
local Bullets: any = require("../../../../../src/core/content/Bullets")
local ByteArrayInputStream = require("../../../../../src/core/java/ByteArrayInputStream")
local Color: any = require("../../../../../src/core/arc/graphics/Color")
local Consume: any = require("../../../../../src/core/world/consumers/Consume")
local DataInputStream = require("../../../../../src/core/java/DataInputStream")
local DataOutputStream = require("../../../../../src/core/java/DataOutputStream")
local Door: any = require("../../../../../src/core/world/blocks/defense/Door")
local EventType: any = require("../../../../../src/core/game/EventType")
local Events: any = require("../../../../../src/core/arc/Events")
local Groups: any = require("../../../../../src/core/gen/Groups")
local LAccess: any = require("../../../../../src/core/logic/LAccess")
local Liquids: any = require("../../../../../src/core/content/Liquids")
local Mathf: any = require("../../../../../src/core/arc/math/Mathf")
local Num = require("../../../../../src/core/java/Num")
local Position: any = require("../../../../../src/core/arc/math/geom/Position")
local QuadTree: any = require("../../../../../src/core/arc/math/geom/QuadTree")
local Rand = require("../../../../../src/core/arc/math/Rand")
local Reads = require("../../../../../src/core/arc/util/io/Reads")
local Rect: any = require("../../../../../src/core/arc/math/geom/Rect")
local ReusableByteOutStream: any = require("../../../../../src/core/arc/util/io/ReusableByteOutStream")
local Seq: any = require("../../../../../src/core/arc/struct/Seq")
local TargetDummy: any = require("../../../../../src/core/world/blocks/defense/TargetDummy")
local Team: any = require("../../../../../src/core/game/Team")
local Time: any = require("../../../../../src/core/arc/util/Time")
local Tmp: any = require("../../../../../src/core/arc/util/Tmp")
local UnitCargoLoader: any = require("../../../../../src/core/world/blocks/units/UnitCargoLoader")
local UnitTypes: any = require("../../../../../src/core/content/UnitTypes")
local Vars: any = require("../../../../../src/core/Vars")
local Vec2: any = require("../../../../../src/core/arc/math/geom/Vec2")
local Writes = require("../../../../../src/core/arc/util/io/Writes")

local f32 = Num.f32

local function present(name: string): boolean
	return fs.isFile(`src/core/entities/{name}.luau`)
end

-- What a row is: its first value. And what a CALL row's call is: its second.
local STATE, CALL, EFFECT, CREATE, BYTES, RAND, SOUND = 1, 2, 3, 4, 5, 6, 7
local CONSUME, RECACHE, DAMAGE, BOOST, ABSORB, REMOVE, INDEXER, INTERSECT, FOG = 1, 2, 3, 4, 5, 6, 7, 8, 9
local PATH, TRIGGER, HEALED, COOLANT, KILL, MOVE, BOOSTING, LOOK, CONFIGURE, ADD, SPAWNED =
	10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20

local vectors: any = nil
local expected: { { number } } = {}
local at = 0
-- The inputs' random numbers, apart from the game's.
local inp: any = nil

local scratch = buffer.create(4)

-- A float as its bits. A whole number that Java has as an int goes through int() below.
local function bits(v: number): number
	buffer.writef32(scratch, 0, v)
	return buffer.readi32(scratch, 0)
end

-- One row. Each value is a float, a boolean, or an int wrapped as { int }.
local function row(...: any)
	at += 1
	local want = expected[at]
	if want == nil then
		error(`row {at}: Java has {#expected}`, 2)
	end
	local got = table.pack(...)
	local label = `row {at} (Java {table.concat(want, ",")})`
	if got.n ~= #want then
		error(`{label}: {got.n} values`, 2)
	end
	for i = 1, got.n do
		local value = got[i]
		if type(value) == "table" then
			value = value[1]
		elseif type(value) == "boolean" then
			value = if value then 1 else 0
		elseif type(value) == "number" then
			local nan = value ~= value
			value = bits(value)
			if nan and entities.float(want[i]) ~= entities.float(want[i]) then
				value = want[i]
			end
		else
			error(`{label}, value {i}: a {type(value)}`, 2)
		end
		if value ~= want[i] then
			error(`{label}, value {i}: got {value} ({entities.float(value)}), Java {entities.float(want[i])}`, 2)
		end
	end
end

local function int(n: number): { number }
	return { n }
end

local S = int(STATE)

-- A CALL row.
local function call(kind: number, ...: any)
	row(int(CALL), int(kind), ...)
end

local function rand()
	row(int(RAND), int(Mathf.rand:nextInt()))
end

local function step()
	Time.delta = inp:random(0.5, 2)
	Time.time = f32(Time.time + Time.delta)
end

-- A block to change without changing the content's own: its fields, copied.
local function copy(block: any): any
	return setmetatable(table.clone(block), getmetatable(block) :: any) :: any
end

local function put(block: any, team: any, x: number, y: number, overrides: { [string]: any }?): any
	local class: any = setmetatable(overrides or {}, block.buildClass)
	class.__index = class
	local build: any = setmetatable({}, class)
	build:construct(block)
	build:create(block, team)
	build.x = x
	build.y = y
	local tile = Vars.world:tile(x // 8, y // 8)
	build.tile = tile
	tile.build = build
	return build
end

local function written(build: any): buffer
	local out: any = ReusableByteOutStream.new(64)
	build:write(Writes.new(DataOutputStream.new(out)))
	return out:toByteArray()
end

local function saved(build: any)
	local bytes = written(build)
	local values: { any } = { int(BYTES), int(build:version()) }
	for i = 0, buffer.len(bytes) - 1 do
		table.insert(values, int(buffer.readu8(bytes, i)))
	end
	row(table.unpack(values))
end

local function load(from: any, to: any, revision: number)
	to:read(Reads.new(DataInputStream.new(ByteArrayInputStream.new(written(from)))), revision)
end

local ProbeEffect = {}
ProbeEffect.__index = ProbeEffect

-- at(pos), at(pos, rotation), at(x, y), at(x, y, rotation), at(x, y, color), at(x, y, rotation, color) and
-- at(x, y, rotation, color, data), as the create they end in.
function ProbeEffect.at(self: any, ...: any)
	local args = table.pack(...)
	if type(args[1]) == "table" then
		args = table.pack(args[1].x, args[1].y, args[2])
	end
	local rotation, color, data = args[3], args[4], args[5]
	if type(rotation) == "table" then
		rotation, color = 0, rotation
	end
	local rgba = Num.int32((color or Color.white):rgba8888())
	row(int(EFFECT), int(self.code), args[1], args[2], rotation or 0, int(rgba), data ~= nil)
end

local function probeEffect(code: number): any
	return setmetatable({ code = code }, ProbeEffect)
end

local ProbeSound = {}
ProbeSound.__index = ProbeSound

-- at(pos), at(pos, pitch), at(pos, pitch, volume), and x and y for pos.
function ProbeSound.at(_self: any, a: any, b: any, c: any, d: any)
	local x, y, pitch, volume = a, b, c, d
	if type(a) == "table" then
		x, y, pitch, volume = a:getX(), a:getY(), b, c
	end
	row(int(SOUND), x, y, pitch or 1, volume or 1)
end

local function probeSound(): any
	return setmetatable({}, ProbeSound)
end

local ProbeBullet: any = {}
ProbeBullet.__index = ProbeBullet
ProbeBullet.within = Position.within
ProbeBullet.dst = Position.dst
ProbeBullet.dst2 = Position.dst2

function ProbeBullet.getX(self: any): number
	return self.x
end
function ProbeBullet.getY(self: any): number
	return self.y
end
function ProbeBullet.absorb(self: any)
	self.absorbed = true
	call(ABSORB)
end
function ProbeBullet.remove(_self: any)
	call(REMOVE)
end
function ProbeBullet.trns(self: any, x: number, y: number)
	self.x = f32(self.x + x)
	self.y = f32(self.y + y)
end
function ProbeBullet.rotation(self: any): number
	return if self.vel:isZero(f32(0.001)) then 0 else self.vel:angle()
end

local function probeBullet(type_: any, team: any, x: number, y: number, damage: number): any
	return setmetatable({
		type = type_,
		team = team,
		x = f32(x),
		y = f32(y),
		damage = damage,
		buildingDamageMultiplier = f32(0.8),
		vel = Vec2.new(),
		time = 0,
		absorbed = false,
	}, ProbeBullet)
end

local function bulletType(): any
	local out = BulletType.new()
	-- Upstream's buildingDamage and shieldDamage, which the bullets lane's bullet methods bring.
	out.buildingDamage = function(_self: any, b: any): number
		return f32(b.damage * b.buildingDamageMultiplier)
	end
	out.shieldDamage = function(self: any, b: any): number
		return f32(b.damage * self.shieldDamageMultiplier)
	end
	return out
end

local function probeBulletType(): any
	local out = BulletType.new()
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
		_mover: any,
		aimX: number,
		aimY: number,
		target: any
	)
		row(
			int(CREATE),
			by ~= nil,
			shooter ~= nil,
			int(team.id),
			x,
			y,
			angle,
			damage,
			velocityScl,
			lifetimeScl,
			data ~= nil,
			aimX,
			aimY,
			target ~= nil
		)
		return nil
	end
	return out
end

local function group(list: { any }): any
	return {
		list = list,
		intersect = function(self: any, x: number, y: number, width: number, height: number, cons: (any) -> ())
			call(INTERSECT, x, y, width, height)
			for _, item in table.clone(self.list) do
				cons(item)
			end
		end,
	}
end

local indexed: { any } = {}

local indexer = {
	-- eachBlock(teamc, range, pred, cons) and eachBlock(team, rect, pred, cons).
	eachBlock = function(_self: any, a: any, area: any, pred: (any) -> boolean, cons: (any) -> ()): boolean
		local found = {}
		if type(area) == "table" then
			call(INDEXER, int(a.id), area.x, area.y, area.width, area.height)
			for _, b in indexed do
				if area:contains(b.x, b.y) and pred(b) then
					table.insert(found, b)
				end
			end
		else
			call(INDEXER, int(a.team.id), a.x, a.y, area)
			for _, b in indexed do
				if b:within(a.x, a.y, area) and pred(b) then
					table.insert(found, b)
				end
			end
		end
		for _, b in found do
			cons(b)
		end
		return #found > 0
	end,
	notifyHealthChanged = function() end,
}

-- A plain building of a small wall that logs its boosts.
local function target(x: number, y: number, health: number, overdriven: boolean?): any
	local wall = copy(Blocks.copperWall)
	wall.canOverdrive = overdriven == true
	local b = put(wall, Team.sharded, x, y, {
		applyBoost = function(self: any, intensity: number, duration: number)
			call(BOOST, int(self.tile.x), intensity, duration)
		end,
		recentlyHealed = function(self: any)
			self.lastHealTime = Time.time
			call(HEALED, int(self.tile.x))
		end,
	})
	b.health = health
	return b
end

local bullets = group({})

-- Runs one scenario of Java's, in a world of its own, and puts back what it changed.
local function scenario(name: string, seed: number, body: () -> ())
	-- Another spec may have taken its content away again, or made it without its init, until when this health is -1.
	if Vars.content == nil or Blocks.forceProjector == nil or Blocks.forceProjector.health < 0 then
		parity.build()
	end
	if vectors == nil then
		vectors = json.decode(fs.readFile("data/upstream/vectors/defense-buildings.json"))
	end
	expected = vectors[name]
	at = 0
	inp = Rand.new(seed)
	local vars = {}
	for _, key in { "headless", "indexer", "fogControl", "pathfinder", "net" } do
		vars[key] = Vars[key]
	end
	local time, delta, bulletGroup = Time.time, Time.delta, Groups.bullet
	local lightning, ground = Bullets.damageLightning, Bullets.damageLightningGround
	local ok, err = pcall(function()
		entities.withWorld(40, 40, {}, function()
			Vars.headless = true
			Vars.indexer = indexer
			Vars.net = {
				client = function()
					return false
				end,
				server = function()
					return false
				end,
			}
			Vars.fogControl = {
				forceUpdate = function(_self: any, team: any, build: any)
					call(FOG, int(team.id), build:fogRadius())
				end,
			}
			Vars.pathfinder = {
				updateTile = function(_self: any, tile: any)
					call(PATH, int(tile.x), int(tile.y))
				end,
			}
			Groups.bullet = bullets
			bullets.list = {}
			Mathf.rand:setSeed(seed + 1000)
			Time.time = 0
			Time.delta = 1
			body()
			rand()
		end)
	end)
	for _, key in { "headless", "indexer", "fogControl", "pathfinder", "net" } do
		Vars[key] = vars[key]
	end
	Time.time, Time.delta, Groups.bullet = time, delta, bulletGroup
	Bullets.damageLightning, Bullets.damageLightningGround = lightning, ground
	if not ok then
		error(`{name}: {err}`, 0)
	end
	assert.equal(at, #expected, `{name}: rows`)
end

-- Runs with name's functions replaced, or, while src/core/entities has no such module, checks that run stops there.
local function with(name: string, functions: { [string]: any }, run: () -> ())
	if not present(name) then
		assert.errors(run, `entities/{name}`)
		return
	end
	local module = (require :: any)(`../../../../../src/core/entities/{name}`)
	local before = {}
	for key, value in functions do
		before[key] = module[key]
		module[key] = value
	end
	local ok, err = pcall(run)
	for key in functions do
		module[key] = before[key]
	end
	if not ok then
		error(err, 0)
	end
end

-- Lightning.create(team, color, damage, x, y, angle, length) and create(type, team, color, ...): the first bullet it
-- makes, and the game's random numbers it draws, two a bullet.
local lightningColor: any = nil
local lightning = {
	create = function(...: any)
		local args = table.pack(...)
		if args.n == 7 then
			table.insert(args, 1, Bullets.damageLightning)
		end
		local type_, team, color, damage, x, y, angle, length = table.unpack(args, 1, 8)
		assert.truthy(color == lightningColor, "the lightning's color")
		type_:create(nil, nil, team, x, y, angle, damage, 1, 1, nil, nil, -1, -1, nil)
		for _ = 1, length // 2 do
			Mathf.range(3)
			Mathf.range(3)
		end
	end,
}

local tests: { [string]: () -> () } = {}

for kind = 0, 3 do
	tests[`Wall takes, arcs and deflects bullets ({kind})`] = function()
		local function run()
			scenario(`wall-{kind}`, 10 + kind, function()
				local wall =
					copy(({ Blocks.copperWall, Blocks.surgeWall, Blocks.phaseWall, Blocks.surgeWallLarge })[kind + 1])
				if kind == 1 then
					wall.lightningChance = 0.5
				elseif kind == 3 then
					wall.lightningChance = f32(0.4)
					wall.chanceDeflect = 9
				end
				wall.lightningSound = probeSound()
				wall.deflectSound = probeSound()
				lightningColor = wall.lightningColor
				Bullets.damageLightning = probeBulletType()
				local build = put(wall, Team.sharded, 100, 100, {
					damageBullet = function(_self: any, _bullet: any, source: any, amount: number)
						call(DAMAGE, int(source.id), amount)
					end,
				})
				local plain, solid = bulletType(), bulletType()
				solid.reflectable = false
				for i = 0, 59 do
					local x = f32(build.x + inp:range(8))
					local y = f32(build.y + inp:range(8))
					local b = probeBullet(if i % 7 == 3 then solid else plain, Team.crux, x, y, inp:random(1, 40))
					local vx = inp:range(4)
					b.vel:set(vx, inp:range(4))
					if i % 9 == 4 then
						b.vel:set(f32(0.05), f32(0.05))
					end
					b.time = inp:random(20)
					build.hit = 0
					local hit = build:collision(b)
					row(S, hit, build.hit, b.x, b.y, b.vel.x, b.vel.y, b.time, int(b.team.id), b.owner == build)
					rand()
				end
			end)
		end
		if kind == 1 or kind == 3 then
			with("Lightning", lightning, run)
		else
			run()
		end
	end
end

tests["Wall's autotile bits are its whole neighbours"] = function()
	scenario("wall-autotile", 15, function()
		local wall = Blocks.titaniumWall
		do
			for _ = 1, 12 do
				local grid: { [number]: any } = {}
				for i = 0, 8 do
					local code = if i == 4 then 0 else inp:randomInt(3)
					local tx, ty = 10 + i % 3, 10 + i // 3
					Vars.world:tile(tx, ty).build = nil
					if code == 3 then
						continue
					end
					local block = if code == 1 then Blocks.copperWall else wall
					local team = if code == 2 then Team.crux else Team.sharded
					grid[i] = put(block, team, tx * 8, ty * 8, {
						recache = function(self: any)
							call(RECACHE, int(self.tile.x), int(self.tile.y))
						end,
					})
				end
				grid[4]:updateAutotileBits()
				row(S, int(grid[4].autotileBits))
				grid[4]:updateAutotileBits()
				grid[4]:updateOtherBits()
				for i = 0, 8 do
					if grid[i] ~= nil then
						row(S, int(i), int(grid[i].autotileBits))
					end
				end
			end
		end
	end)
end

tests["Wall's autotile bits follow its neighbours on a client"] = function()
	scenario("wall-hooks", 16, function()
		for round = 0, 15 do
			local wall = copy(if round % 2 == 0 then Blocks.titaniumWall else Blocks.titaniumWallLarge)
			wall.autotile = round % 8 < 6
			local pair: { any } = {}
			for i = 0, 1 do
				pair[i] = put(wall, Team.sharded, (10 + i * wall.size) * 8, 80, {
					recache = function(self: any)
						call(RECACHE, int(self.tile.x), int(self.tile.y))
					end,
				})
			end
			local function bitsOf()
				row(S, int(pair[0].autotileBits), int(pair[1].autotileBits))
			end
			Vars.headless = round % 4 == 3
			Vars.world.generating = round % 3 == 2
			pair[0]:onProximityUpdate()
			bitsOf()
			pair[0]:onProximityAdded()
			bitsOf()
			pair[0].tile.build = nil
			pair[0]:onProximityRemoved()
			bitsOf()
			pair[1].tile.build = nil
			Vars.headless = true
			Vars.world.generating = false
		end
	end)
end

for kind = 0, 2 do
	tests[`ShieldWall's shield takes damage, breaks and comes back ({kind})`] = function()
		scenario(`shield-wall-{kind}`, 20 + kind, function()
			local wall = Blocks.shieldedWall
			local can = true
			local build = put(wall, Team.sharded, 100, 100, {
				canConsume = function()
					return can
				end,
			})
			build.health = 1000000
			build.maxHealth = 1000000
			row(S, build.shield, build.shieldRadius, build.breakTimer)
			for i = 0, 89 do
				step()
				build.efficiency = inp:random(1)
				build.timeScale = inp:random(1, 3)
				can = kind ~= 2 or inp:chance(0.7)
				if inp:chance(0.4) then
					build:damage(inp:random(if kind == 0 then 60 else 1200))
				end
				if kind == 1 and i % 20 == 7 then
					build:damage(inp:random(300), i % 40 == 7)
				end
				build:updateTile()
				if i == 60 then
					build.breakTimer = 3
				end
				row(
					S,
					build.shield,
					build.shieldRadius,
					build.breakTimer,
					build.hit,
					build.lastDamageTime,
					build.health,
					build:broken()
				)
				if i % 30 == 29 then
					saved(build)
				end
			end
			local other = put(wall, Team.sharded, 100, 100)
			build.shield = 0.75
			load(build, other, 0)
			row(S, other.shield, other.shieldRadius)
			build.shield = 0
			other.shieldRadius = 0
			load(build, other, 0)
			row(S, other.shield, other.shieldRadius)
			build.shieldRadius = f32(0.7)
			build:pickedUp()
			row(S, build.shieldRadius)
		end)
	end
end

for kind = 0, 1 do
	tests[`Door opens its whole chain, but not over a unit ({kind})`] = function()
		local over: any = nil
		with("Units", {
			anyEntities = function(tile: any): boolean
				return over ~= nil and tile.build == over
			end,
		}, function()
			scenario(`door-{kind}`, 30 + kind, function()
				-- A door of its own, since its config handler reads the fields of the door it was made for.
				local door = Door.new(`vectors-door-{kind}`)
				door.health = Blocks.door.health
				door.openfx, door.closefx, door.chainEffect = probeEffect(1), probeEffect(2), kind == 1
				door.doorSound = probeSound()
				do
					local all: { any } = {}
					local function configure(self: any, value: any)
						call(CONFIGURE, int(self.tile.x), value)
						self:configured(nil, value)
					end
					for i = 0, 7 do
						all[i] = put(door, Team.sharded, (10 + i) * 8, 80, {
							recache = function(self: any)
								call(RECACHE, int(self.tile.x))
							end,
							configure = configure,
							configureAny = configure,
						})
					end
					local wall = target(200, 80, 10)
					for _, link in { { 0, 1 }, { 1, 2 }, { 2, 3 }, { 3, 4 }, { 1, 5 }, { 6, 7 } } do
						all[link[1]].proximity:add(all[link[2]])
						all[link[2]].proximity:add(all[link[1]])
					end
					all[2].proximity:add(wall)
					-- Before it knows its chain, a door is its own.
					all[4]:configured(nil, true)
					all[4]:configured(nil, false)
					row(S, all[4]:origin() == all[4], int(all[4].chained.size))
					for _, i in { 2, 6, 0 } do
						all[i]:onProximityAdded()
						for j = 0, 7 do
							local b = all[j]
							local values: { any } = { S, int(b.tile.x), int(b:origin().tile.x) }
							for _, other in b.chained do
								table.insert(values, int(other.tile.x))
							end
							row(table.unpack(values))
						end
					end
					for _ = 1, 80 do
						Time.time = f32(Time.time + inp:random(50))
						local b = all[inp:randomInt(7)]
						over = nil
						if inp:chance(0.3) then
							over = if inp:chance(0.6) then b else all[inp:randomInt(7)]
						end
						local value = if inp:chance(0.5) then 0 elseif inp:chance(0.2) then 0.0000005 else 1
						local op = inp:randomInt(3)
						if op == 0 then
							b:tapped()
						elseif op == 1 then
							b:control(LAccess.enabled, value, 0, 0, 0)
						elseif op == 2 then
							b:configured(nil, value ~= 0)
						else
							b:control(LAccess.shoot, value, 0, 0, 0)
						end
						row(S, int(op), int(b.tile.x), b:sense(LAccess.enabled), b:checkSolid(), b:config())
						local open = 0
						for j = 0, 7 do
							if all[j].open then
								open += bit32.lshift(1, j)
							end
						end
						row(S, int(open))
					end
					all[1].open = true
					saved(all[1])
					all[2].open = false
					load(all[1], all[2], 0)
					row(S, all[2].open, all[2]:sense(LAccess.health))
					-- Taking the middle door away parts the line.
					for _, near in all[2].proximity do
						near.proximity:remove(all[2])
					end
					all[2]:onProximityRemoved()
					for j = 0, 7 do
						row(S, int(all[j].tile.x), int(all[j].chained.size), int(all[j].chained:first().tile.x))
					end
				end
			end)
		end)
	end
end

local Unit: any = {}
Unit.__index = Unit
function Unit.isGrounded(self: any): boolean
	return self.elevation == 0
end
function Unit.hitbox(self: any, rect: any)
	rect:setCentered(self.x, self.y, self.hitSize, self.hitSize)
end
function Unit.set(self: any, x: number, y: number)
	self.x = f32(x)
	self.y = f32(y)
end
function Unit.getX(self: any): number
	return self.x
end
function Unit.getY(self: any): number
	return self.y
end
Unit.dst = Position.dst
Unit.dst2 = Position.dst2
Unit.within = Position.within
function Unit.kill(_self: any)
	call(KILL)
end
function Unit.move(self: any, v: any)
	self.x = f32(self.x + v.x)
	self.y = f32(self.y + v.y)
	call(MOVE, v.x, v.y)
end
function Unit.isAdded(_self: any): boolean
	return true
end
function Unit.isRemote(self: any): boolean
	return self.remote
end
function Unit.updateBoosting(_self: any, boost: boolean)
	call(BOOSTING, boost)
end
function Unit.lookAt(_self: any, angle: number)
	call(LOOK, angle)
end
function Unit.moving(self: any): boolean
	return not self.vel:isZero(f32(0.01))
end

local function unitOf(type_: any, team: any): any
	return setmetatable({
		type = type_,
		team = team,
		x = 0,
		y = 0,
		vel = Vec2.new(),
		elevation = 0,
		hitSize = type_.hitSize,
		remote = false,
		dead = false,
		armor = 0,
		components = {},
	}, Unit)
end

tests["AutoDoor opens for a unit on the ground"] = function()
	scenario("auto-door", 35, function()
		local door = copy(Blocks.blastDoor)
		door.openfx, door.closefx = probeEffect(1), probeEffect(2)
		door.doorSound = probeSound()
		Mathf.rand:setSeed(3535)
		local build = put(door, Team.sharded, 100, 100, {
			recache = function(self: any)
				call(RECACHE, int(self.tile.x))
			end,
		})
		rand()
		local units = {
			unitOf(UnitTypes.dagger, Team.sharded),
			unitOf(UnitTypes.flare, Team.sharded),
			unitOf(UnitTypes.atrax, Team.sharded),
			unitOf(UnitTypes.mace, Team.sharded),
		}
		units[2].elevation = 1
		-- What a type with legs sets in init, once the entity classes are here.
		units[3].type = setmetatable({ allowLegStep = true }, { __index = UnitTypes.atrax })
		local data = Team.sharded:data()
		local tree: any
		-- TeamData.tree, which waits for the unit trees.
		data.tree = function()
			return tree
		end
		local ok, err = pcall(function()
			for i = 0, 119 do
				step()
				Time.time = f32(Time.time + 8)
				tree = QuadTree.new(Rect.new(0, 0, 320, 320))
				for _, unit in units do
					local x = f32(100 + inp:range(45))
					unit:set(x, f32(100 + inp:range(45)))
					if inp:chance(0.4) then
						tree:insert(unit)
					end
				end
				build.wasVisible = i > 40
				build:updateTile()
				row(S, build.open, build:checkSolid(), build:sense(LAccess.enabled))
			end
			saved(build)
			local other = put(door, Team.sharded, 100, 100)
			other.open = not build.open
			load(build, other, 0)
			row(S, other.open, other:sense(LAccess.health))
		end)
		data.tree = nil
		AutoDoor.units:clear()
		if not ok then
			error(err, 0)
		end
	end)
end

for kind = 0, 1 do
	tests[`ShockMine arcs under an enemy ({kind})`] = function()
		with("Lightning", lightning, function()
			scenario(`shock-mine-{kind}`, 40 + kind, function()
				local mine = copy(Blocks.shockMine)
				lightningColor = mine.lightningColor
				Bullets.damageLightningGround = probeBulletType()
				mine.bullet = if kind == 1 then probeBulletType() else nil
				mine.shots = 7
				mine.inaccuracy = 11
				local build = put(mine, Team.sharded, 100, 100, {
					damage = function(_self: any, amount: number)
						call(DAMAGE, amount)
					end,
				})
				local units = { unitOf(UnitTypes.dagger, Team.crux), unitOf(UnitTypes.dagger, Team.sharded) }
				for _ = 1, 60 do
					Time.time = f32(Time.time + inp:random(30))
					build.enabled = inp:chance(0.8)
					local unit = units[inp:randomInt(1) + 1]
					row(S, build.enabled, int(unit.team.id))
					build:unitOn(unit)
					rand()
				end
			end)
		end)
	end
end

tests["Radar's fog radius grows with its progress"] = function()
	scenario("radar", 45, function()
		local radar = copy(Blocks.radar)
		radar.discoveryTime = 60
		local build = put(radar, Team.sharded, 100, 100)
		for i = 0, 99 do
			step()
			build.efficiency = if i % 30 < 20 then 1 else inp:random(1)
			build.timeScale = inp:random(1, 2)
			build:updateTile()
			row(
				S,
				build.progressField,
				build:progress(),
				build.lastRadius,
				build.smoothEfficiency,
				build.totalProgressField,
				build:fogRadius(),
				build:canPickup()
			)
			if i % 40 == 10 then
				saved(build)
			end
		end
		local other = put(radar, Team.sharded, 100, 100)
		load(build, other, 0)
		row(S, other.progressField)
	end)
end

for kind = 0, 1 do
	tests[`MendProjector heals what is damaged in range ({kind})`] = function()
		scenario(`mender-{kind}`, 50 + kind, function()
			local mender = copy(if kind == 0 then Blocks.mender else Blocks.mendProjector)
			mender.reload = 25
			mender.useTime = 40
			mender.mendSound = probeSound()
			indexed = {}
			for i = 0, 5 do
				table.insert(indexed, target((10 + i * 2) * 8, 100, inp:random(1, 320)))
			end
			local build = put(mender, Team.sharded, 100, 100, {
				consume = function()
					call(CONSUME)
				end,
			})
			row(S, build.charge, build:range())
			for i = 0, 159 do
				step()
				build.efficiency = if i % 40 < 30 then 1 else inp:random(1)
				if i % 70 > 65 then
					build.efficiency = 0
				end
				build.optionalEfficiency = if i > 60 then inp:random(1) else 0
				build.timeScale = inp:random(1, 2)
				if i == 90 then
					build:applyHealSuppression(20)
				end
				if i == 40 then
					indexed[2]:applyHealSuppression(60)
				end
				if i % 25 == 24 then
					for _, b in indexed do
						b.health = inp:random(1, 320)
					end
				end
				build:updateTile()
				row(
					S,
					build.heat,
					build.charge,
					build.phaseHeat,
					build.smoothEfficiency,
					build:sense(LAccess.progress),
					build:sense(LAccess.health)
				)
				if i % 10 == 9 then
					for _, b in indexed do
						row(S, int(b.tile.x), b.health)
					end
				end
				rand()
			end
			saved(build)
			local other = put(mender, Team.sharded, 100, 100)
			load(build, other, 0)
			row(S, other.heat, other.phaseHeat)
		end)
	end

	tests[`OverdriveProjector speeds up what can be ({kind})`] = function()
		scenario(`overdrive-{kind}`, 55 + kind, function()
			local block = copy(if kind == 0 then Blocks.overdriveProjector else Blocks.overdriveDome)
			block.reload = 20
			block.useTime = 35
			indexed = {}
			for i = 0, 3 do
				table.insert(indexed, target((10 + i * 4) * 8, 100, 100, true))
			end
			local radar = copy(Blocks.radar)
			radar.canOverdrive = false
			table.insert(
				indexed,
				put(radar, Team.sharded, 108, 100, {
					applyBoost = function()
						call(BOOST, int(-1))
					end,
				})
			)
			local build = put(block, Team.sharded, 100, 100, {
				consume = function()
					call(CONSUME)
				end,
			})
			row(S, build.charge, build:range())
			for i = 0, 119 do
				step()
				build.efficiency = if i % 40 < 30 then 1 else inp:random(1)
				if i % 50 > 42 then
					build.efficiency = 0
				end
				build.optionalEfficiency = if i > 40 then inp:random(1) else 0
				build.timeScale = inp:random(1, 2)
				build:updateTile()
				row(
					S,
					build.heat,
					build.charge,
					build.phaseHeat,
					build.smoothEfficiency,
					build.useProgress,
					build:realBoost()
				)
			end
			saved(build)
			local other = put(block, Team.sharded, 100, 100)
			load(build, other, 0)
			row(S, other.heat, other.phaseHeat)
		end)
	end
end

tests["RegenProjector heals once a frame, without stacking"] = function()
	local state = Vars.state
	local before = state.updateId
	local ok, err = pcall(function()
		scenario("regen", 60, function()
			local block = copy(Blocks.regenProjector)
			block.effect = probeEffect(1)
			block.effectChance = f32(0.2)
			block.optionalUseTime = 30
			block.healPercent = 3
			indexed = {}
			for i = 0, 6 do
				table.insert(indexed, target((8 + i) * 8, 100, inp:random(1, 320)))
			end
			table.insert(indexed, put(Blocks.copperWallLarge, Team.sharded, 120, 120))
			local builds = {}
			for i = 0, 1 do
				table.insert(
					builds,
					put(block, Team.sharded, 100 + i * 16, 140, {
						consume = function()
							call(CONSUME)
						end,
					})
				)
			end
			for i = 0, 99 do
				step()
				state.updateId += 1
				if i % 30 == 29 then
					Vars.world.tileChanges += 1
				end
				if i % 20 == 19 then
					for _, b in indexed do
						b.health = inp:random(1, 320)
					end
				end
				if i == 35 then
					indexed[3]:applyHealSuppression(30)
				end
				if i == 50 then
					builds[1]:applyHealSuppression(15)
				end
				if i > 84 and i < 92 then
					for _, b in indexed do
						b.health = b.maxHealth
					end
				end
				if i == 90 then
					builds[2]:applyHealSuppression(15)
				end
				if i == 70 then
					Vars.world:tile(11, 12).build = nil
				end
				for _, build in builds do
					build.efficiency = if inp:chance(0.8) then 1 else inp:random(1)
					if i % 40 > 36 then
						build.efficiency = 0
					end
					build.optionalEfficiency = if i > 25 then inp:random(1) else 0
					build:updateTile()
					row(
						S,
						build.warmupField,
						build:warmup(),
						build.totalTime,
						build:totalProgress(),
						build.optionalTimer,
						build.anyTargets,
						build.didRegen,
						build:shouldConsume(),
						int(build.targets.size)
					)
				end
				if i % 5 == 4 then
					for _, b in indexed do
						row(S, int(b.tile.x), b.health)
					end
				end
				rand()
			end
		end)
	end)
	state.updateId = before
	if not ok then
		error(err, 0)
	end
end

local function fire(x: number, y: number, spread: number, amount: number)
	bullets.list = {}
	local plain, tough = bulletType(), bulletType()
	tough.absorbable = false
	tough.hittable = false
	plain.shieldDamageMultiplier = 1.5
	for _ = 1, amount do
		local type_ = if inp:chance(0.2) then tough else plain
		local team = if inp:chance(0.2) then Team.sharded else Team.crux
		local bx = f32(x + inp:range(spread))
		local by = f32(y + inp:range(spread))
		table.insert(bullets.list, probeBullet(type_, team, bx, by, inp:random(1, 200)))
	end
end

-- Runs with a listener on trigger that logs it.
local function hearing(trigger: any, first: boolean, run: () -> ())
	local function heard()
		call(TRIGGER, first)
	end
	Events.on(trigger, heard)
	local ok, err = pcall(run)
	Events.remove(trigger, heard)
	if not ok then
		error(err, 0)
	end
end

tests["ShockwaveTower wears down the bullets around it"] = function()
	hearing(EventType.Trigger.shockwaveTowerUse, true, function()
		scenario("shockwave", 65, function()
			local block = copy(Blocks.shockwaveTower)
			block.reload = 30
			block.falloffCount = 3
			block.shootSound = probeSound()
			block.waveEffect = probeEffect(1)
			block.hitEffect = probeEffect(2)
			local build = put(block, Team.sharded, 100, 100)
			row(S, build.reloadCounter)
			for i = 0, 149 do
				step()
				build.efficiency = if i % 40 < 30 then 1 else inp:random(1)
				build.potentialEfficiency = if i % 60 > 50 then 0 else 1
				build.timeScale = inp:random(1, 2)
				fire(100, 100, 160, if i % 3 == 0 then 0 else inp:randomInt(if i % 4 == 1 then 40 else 3))
				build:updateTile()
				row(
					S,
					build.reloadCounter,
					build.heat,
					build:warmup(),
					build:shouldConsume(),
					build:sense(LAccess.progress),
					build:sense(LAccess.heat),
					build:sense(LAccess.health)
				)
				if build.targets.size > 0 then
					for _, b in bullets.list do
						row(S, b.damage)
					end
				end
				rand()
			end
		end)
	end)
end

tests["BaseShield absorbs bullets and pushes units out"] = function()
	local asked, wanted = 0, 0
	with("Units", {
		nearbyEnemies = function(team: any, x: number, y: number, radius: number, cons: any)
			assert.equal(team, Team.sharded)
			assert.equal(x, 160)
			assert.equal(y, 160)
			assert.equal(radius, f32(BaseShield.paramBuild:radius() + 10))
			assert.equal(cons, BaseShield.unitConsumer)
			asked += 1
		end,
	}, function()
		scenario("base-shield", 70, function()
			local block = Blocks.shieldProjector
			local build = put(block, Team.sharded, 160, 160)
			row(S, build:inFogTo(Team.crux))
			for i = 0, 59 do
				step()
				build.efficiency = if i % 30 < 25 then 1 else 0
				fire(160, 160, 200, 3)
				build:updateTile()
				if build:radius() > 1 then
					wanted += 1
				end
				row(S, build.smoothRadius, build:radius())
			end
			-- It looks for units to push on every update that its shield is up.
			assert.equal(asked, wanted)
			assert.equal(asked > 0, true)
			BaseShield.paramBuild = build
			for i = 0, 79 do
				step()
				local unit = unitOf(if i % 2 == 0 then UnitTypes.dagger else UnitTypes.fortress, Team.crux)
				local angle = inp:random(360)
				Tmp.v2:trns(angle, f32(build:radius() + inp:range(f32(unit.hitSize * f32(1.4)))))
				unit:set(f32(build.x + Tmp.v2.x), f32(build.y + Tmp.v2.y))
				unit.vel:set(1, 2)
				BaseShield.unitConsumer(unit)
				row(S, unit.x, unit.y, unit.vel.x, unit.vel.y)
				rand()
			end
			build.broken = true
			saved(build)
			local other = put(block, Team.sharded, 160, 160)
			load(build, other, 0)
			row(S, other.smoothRadius, other.broken)
			load(build, other, 1)
			row(S, other.smoothRadius, other.broken)
		end)
	end)
end

for kind = 0, 2 do
	tests[`ForceProjector's shield builds up, breaks and cools down ({kind})`] = function()
		hearing(EventType.Trigger.forceProjectorBreak, false, function()
			scenario(`force-projector-{kind}`, 75 + kind, function()
				local block = copy(Blocks.forceProjector)
				block.absorbEffect = probeEffect(1)
				block.shieldBreakEffect = probeEffect(2)
				block.forceShrinkEffect = probeEffect(3)
				block.phaseUseTime = 40
				block.hitSound = probeSound()
				block.breakSound = probeSound()
				block.shieldHealth = 300
				local function probeConsume(coolant: boolean): any
					local out = Consume.new()
					out.value = 0
					out.efficiency = function(self: any): number
						return self.value
					end
					out.updateBuilding = function()
						call(COOLANT, coolant)
					end
					return out
				end
				local item, coolant = probeConsume(false), probeConsume(true)
				block.itemConsumer = if kind == 0 then nil else item
				block.coolantConsumer = if kind == 0 then nil else coolant
				block.hasLiquids = true
				local team = if kind == 2 then Team.crux else Team.sharded
				local build = put(block, team, 160, 160, {
					consume = function()
						call(CONSUME)
					end,
				})
				build.liquids:add(if kind == 1 then Liquids.cryofluid else Liquids.water, 5)
				row(S, build.broken, build:inFogTo(Team.crux))
				for i = 0, 159 do
					step()
					build.efficiency = if i % 50 < 40 then 1 else inp:random(1)
					build.timeScale = inp:random(1, 2)
					item.value = if i > 40 and i % 60 < 45 then 1 else 0
					coolant.value = if i % 30 < 15 then 1 else 0
					fire(160, 160, 130, inp:randomInt(if i % 50 < 25 then 4 else 0))
					build:updateTile()
					if i % 13 == 5 then
						local x = f32(160 + inp:range(120))
						local y = f32(160 + inp:range(120))
						row(S, build:absorbExplosion(x, y, inp:random(60)))
					end
					if i == 100 then
						build:setProp(LAccess.shield, 120.5)
					elseif i == 101 then
						build:setProp(LAccess.shield, 100000)
					elseif i == 102 then
						build:setProp(LAccess.shoot, 5)
					end
					row(
						S,
						build.broken,
						build.buildup,
						build.radscl,
						build.hit,
						build.warmupField,
						build.phaseHeat,
						build:realRadius(),
						build:range(),
						build:sense(LAccess.heat),
						build:sense(LAccess.shield),
						build:sense(LAccess.health),
						build:shouldAmbientSound(),
						-- warmup() stays Building's.
						0
					)
					if i % 40 == 39 then
						saved(build)
						build:onRemoved()
					end
					rand()
				end
				local other = put(block, team, 160, 160)
				load(build, other, 0)
				row(S, other.broken, other.buildup, other.radscl, other.warmupField, other.phaseHeat)
				other:pickedUp()
				row(S, other.radscl, other.warmupField)
				local third = put(block, team, 160, 160)
				build.broken = false
				build.buildup = 77
				third:overwrote(Seq.new())
				row(S, third.broken, third.buildup)
				third:overwrote(Seq.with(target(40, 40, 5)))
				row(S, third.broken, third.buildup)
				third:overwrote(Seq.with(build))
				row(S, third.broken, third.buildup)
			end)
		end)
	end
end

tests["TargetDummy makes its unit, and finds it again by its id"] = function()
	local made: { any } = {}
	for i = 0, 3 do
		local unit = unitOf(UnitTypes.dummy, Team.derelict)
		unit.id, unit.here, unit.rotation = 9000 + i, false, 0
		unit.components = { TargetDummyComp = true }
		unit.isAdded = function(self: any): boolean
			return self.here
		end
		unit.add = function(self: any)
			call(ADD)
			self.here = true
		end
		made[i] = unit
	end
	local next_ = 0
	local block = copy(Blocks.targetDummy)
	block.unitType = {
		create = function(_self: any, team: any): any
			local unit = made[next_]
			unit.team = team
			next_ += 1
			return unit
		end,
	}
	-- Upstream's unitTetherBlockSpawned, which comes with the cargo loader's building.
	local spawned = UnitCargoLoader.unitTetherBlockSpawned
	UnitCargoLoader.unitTetherBlockSpawned = function(tile: any, id: number)
		tile.build:spawned(id)
	end
	local known: any = nil
	Groups.unit.getByID = function(_self: any, id: number): any
		return if known ~= nil and known.id == id then known else nil
	end
	local ok, err = pcall(scenario, "target-dummy-unit", 81, function()
		local build: any
		build = put(block, Team.crux, 100, 100, {
			configure = function(self: any, value: any)
				self:configured(nil, value)
			end,
			spawned = function(self: any, id: number)
				call(SPAWNED, int(id))
				TargetDummy.TargetDummyBuild.spawned(self, id)
			end,
		})
		for i = 0, 23 do
			step()
			if i == 4 then
				build.unitTeam = Team.derelict
			elseif i == 6 then
				build.unit.dead = true
			elseif i == 10 then
				build.unit.here = false
			elseif i == 14 then
				build.unit = nil
				build.readUnitId = 12345
			elseif i == 18 then
				known = made[1]
				known.here = true
				known.dead = false
				build.readUnitId = 9001
			end
			local before = next_
			build:updateTile()
			local unit = build.unit
			row(
				S,
				int(next_ - before),
				int(unit.id),
				int(build.readUnitId),
				unit.x,
				unit.y,
				unit.rotation,
				int(unit.team.id),
				int(build.unitTeam.id),
				unit.building == build
			)
			if i == 8 then
				saved(build)
			end
		end
		for _, team in { Team.crux, Team.sharded, Team.derelict, Team.all[256], Team.all[255] } do
			build.team, build.unitTeam = team, team
			row(S, int(build:dummyTeam()))
			build:configureInt(0, build:dummyTeam())
			row(S, int(build.unitTeam.id), int(build:dummyTeam()))
		end
		build.team, build.unitTeam = Team.derelict, Team.derelict
		build:created()
		row(S, int(build.unitTeam.id))
		build.team = Team.crux
		build:created()
		row(S, int(build.unitTeam.id))
		build:configureInt(1, 1)
		build:configureInt(2, 7)
		build:configureInt(3, 30)
		build:configureInt(4, Num.floatToIntBits(20))
		row(S, build.boosting, build.unitArmor, build.resetTime, build.dummySize)
		for i = 0, 69 do
			step()
			if i < 6 then
				build:dummyHit(10 + i)
			end
			build:updateTile()
			row(
				S,
				build.time,
				build.reset,
				build.total,
				int(build.hits),
				build.dps,
				build.totalDisplay,
				build.timeDisplay,
				int(build.hitsDisplay)
			)
		end
	end)
	Groups.unit.getByID = nil
	UnitCargoLoader.unitTetherBlockSpawned = spawned
	if not ok then
		error(err, 0)
	end
end

tests["TargetDummy pulls its unit back and counts the damage"] = function()
	scenario("target-dummy", 80, function()
		local block = TargetDummy.new("vectors-dummy")
		block.health = Blocks.targetDummy.health
		local build = put(block, Team.sharded, 100, 100, {
			configure = function(self: any, value: any)
				self:configured(nil, value)
			end,
		})
		local unit = unitOf(UnitTypes.dummy, Team.sharded)
		unit:set(100, 100)
		build.unit = unit
		row(
			S,
			int(build.unitTeam.id),
			build.resetTime,
			build.dummySize,
			build.reset,
			build:canPickup(),
			build:collide(nil),
			build:collision(nil)
		)
		for i = 0, 139 do
			step()
			unit.remote = i > 100
			if i % 30 < 12 then
				build:dummyHit(inp:random(50))
			end
			if i % 15 == 3 then
				local x = f32(100 + inp:range(30))
				unit:set(x, f32(100 + inp:range(30)))
			end
			if i % 4 == 0 then
				unit.vel:scl(0.5)
			end
			if i % 20 == 8 then
				unit.vel:setZero()
			end
			if i % 25 == 6 then
				local a, b = inp:randomInt(1), inp:randomInt(1)
				local armor, reset = inp:randomInt(-5, 200), inp:randomInt(-5, 400)
				build:configured(nil, { a, b, armor, reset, Num.floatToIntBits(inp:random(0.5, 40)) })
			end
			if i == 50 then
				build:configureInt(1, 1)
			elseif i == 51 then
				build:configured(nil, { 1, 2 })
			elseif i == 60 then
				build:configureInt(0, build:dummyTeam())
			end
			build:updateTile()
			row(
				S,
				build.time,
				build.reset,
				build.total,
				int(build.hits),
				build.dps,
				build.totalDisplay,
				build.timeDisplay,
				int(build.hitsDisplay)
			)
			row(S, unit.x, unit.y, unit.vel.x, unit.vel.y, unit.armor, int(unit.team.id), unit.hitSize)
			if i % 25 == 6 then
				local config = build:config()
				row(S, int(config[1]), int(config[2]), int(config[3]), int(config[4]), int(config[5]))
				row(S, int(build:dummyTeam()), int(build.unitTeam.id))
			end
		end
		build:damage(50)
		build:damage(50, true)
		row(S, build.health)
		build.unit = nil
		saved(build)
		local other = put(block, Team.sharded, 100, 100)
		load(build, other, 0)
		row(
			S,
			int(other.readUnitId),
			other.boosting,
			other.unitArmor,
			other.resetTime,
			other.dummySize,
			int(other.unitTeam.id)
		)
	end)
end

return tests
