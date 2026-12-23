--!strict
-- Rodustry: original file (GPL-3.0).
-- What the defense lane's vector specs share: it replays a scenario of tools/extract/VectorsDefense.java, or of
-- VectorsDefenseTurrets.java, in the port. A scenario logs rows as Java's does, and the first that differs is an error.
-- The probes stand in for what a building calls that another folder owns, and log the calls.

local assert = require("./assert")
local entities = require("./entities")
local latest = require("./latest")
local fs = require("@lune/fs")
local json = require("../tools/json")
local parity: any = require("../tools/content/parity")
local Blocks: any = require("../src/core/content/Blocks")
local BulletType: any = require("../src/core/entities/bullet/BulletType")
local Bullets: any = require("../src/core/content/Bullets")
local ByteArrayInputStream = require("../src/core/java/ByteArrayInputStream")
local Color: any = require("../src/core/arc/graphics/Color")
local DataInputStream = require("../src/core/java/DataInputStream")
local DataOutputStream = require("../src/core/java/DataOutputStream")
local Groups: any = require("../src/core/gen/Groups")
local Mathf: any = require("../src/core/arc/math/Mathf")
local Num = require("../src/core/java/Num")
local Position: any = require("../src/core/arc/math/geom/Position")
local Rand = require("../src/core/arc/math/Rand")
local Reads = require("../src/core/arc/util/io/Reads")
local ReusableByteOutStream: any = require("../src/core/arc/util/io/ReusableByteOutStream")
local Team: any = require("../src/core/game/Team")
local Time: any = require("../src/core/arc/util/Time")
local Vars: any = require("../src/core/Vars")
local Vec2: any = require("../src/core/arc/math/geom/Vec2")
local Writes = require("../src/core/arc/util/io/Writes")

local f32 = Num.f32

local function present(name: string): boolean
	return fs.isFile(`src/core/entities/{name}.luau`)
end

-- What a row is: its first value. And what a CALL row's call is: its second.
local STATE, CALL, EFFECT, CREATE, BYTES, RAND, SOUND = 1, 2, 3, 4, 5, 6, 7
local CONSUME, RECACHE, DAMAGE, BOOST, ABSORB, REMOVE, INDEXER, INTERSECT, FOG = 1, 2, 3, 4, 5, 6, 7, 8, 9
local PATH, TRIGGER, HEALED, COOLANT, KILL, MOVE, BOOSTING, LOOK, CONFIGURE, ADD, SPAWNED =
	10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20
local LOOP, VOICE, STOP, BEAM = 21, 22, 23, 24

local files: { [string]: any } = {}
local expected: { { number } } = {}
local at = 0
-- The inputs' random numbers, apart from the game's.
local inp: any = Rand.new(0)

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

-- What a looping one does. How loud it is and where from only says that the place is passed on.
function ProbeSound.calcVolume(_self: any, x: number, y: number): number
	return f32(f32(x / 400) + f32(y / 1600))
end
function ProbeSound.calcPan(_self: any, x: number, y: number): number
	return f32(f32(x / 500) - f32(y / 1000))
end
function ProbeSound.loop(_self: any, volume: number, pitch: number, pan: number): number
	call(LOOP, volume, pitch, pan)
	return 5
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
	-- Units.findEnemyTile's and findAllyTile's: the first in the list, where upstream's own picks the nearest.
	findEnemyTile = function(_self: any, team: any, x: number, y: number, range: number, pred: (any) -> boolean): any
		call(INDEXER, int(team.id), x, y, range)
		for _, b in indexed do
			if b.team ~= team and b:within(x, y, f32(range + f32(b:hitSize() / 2))) and pred(b) then
				return b
			end
		end
		return nil
	end,
	findTile = function(_self: any, team: any, x: number, y: number, range: number, pred: (any) -> boolean): any
		call(INDEXER, int(team.id), x, y, range)
		for _, b in indexed do
			if b.team == team and b:within(x, y, f32(range + f32(b:hitSize() / 2))) and pred(b) then
				return b
			end
		end
		return nil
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
-- The port's content, made again if need be: another spec may have taken its own away again, or made it without its init,
-- until when this health is -1.
local function content()
	if not latest(Vars.content) or Blocks.forceProjector.health < 0 then
		parity.build()
	end
end

local function scenario(file: string, name: string, seed: number, body: () -> ())
	content()
	if files[file] == nil then
		files[file] = json.decode(fs.readFile(`data/upstream/vectors/{file}.json`))
	end
	expected = files[file][name]
	at = 0
	inp:setSeed(seed)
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
	local module = (require :: any)(`../src/core/entities/{name}`)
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

return {
	CONSUME = CONSUME,
	RECACHE = RECACHE,
	DAMAGE = DAMAGE,
	BOOST = BOOST,
	ABSORB = ABSORB,
	REMOVE = REMOVE,
	INDEXER = INDEXER,
	INTERSECT = INTERSECT,
	FOG = FOG,
	PATH = PATH,
	TRIGGER = TRIGGER,
	HEALED = HEALED,
	COOLANT = COOLANT,
	KILL = KILL,
	MOVE = MOVE,
	BOOSTING = BOOSTING,
	LOOK = LOOK,
	CONFIGURE = CONFIGURE,
	ADD = ADD,
	SPAWNED = SPAWNED,
	VOICE = VOICE,
	STOP = STOP,
	BEAM = BEAM,
	CALL = CALL,
	EFFECT = EFFECT,
	CREATE = CREATE,
	STATE = STATE,
	int = int,
	S = S,
	row = row,
	call = call,
	content = content,
	rand = rand,
	step = step,
	copy = copy,
	put = put,
	written = written,
	saved = saved,
	load = load,
	inp = inp,
	indexed = indexed,
	bullets = bullets,
	target = target,
	group = group,
	probeEffect = probeEffect,
	probeSound = probeSound,
	probeBullet = probeBullet,
	probeBulletType = probeBulletType,
	bulletType = bulletType,
	scenario = scenario,
	with = with,
	unitOf = unitOf,
}
