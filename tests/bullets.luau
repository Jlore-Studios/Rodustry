--!strict
-- Rodustry: original file (GPL-3.0).
-- Helpers for the bullets lane's specs: Java's vectors (tools/extract/VectorsBullets.java), and a world with units and
-- buildings that log what happens to them, as the vectors' own do. The unit is the ported components with the part of
-- UnitComp that area damage asks; it becomes a real unit once the entities lane has one.

local fs = require("@lune/fs")
local json = require("../tools/json")
local Attributes = require("../src/core/world/blocks/Attributes")
local Building = require("../src/core/entities/Building")
local ContentLoader = require("../src/core/core/ContentLoader")
local Effect: any = require("../src/core/entities/Effect")
local EntityProcess = require("../src/core/entities/EntityProcess")
local Fx = require("../src/core/content/Fx")
local Events = require("../src/core/arc/Events")
local Groups = require("../src/core/gen/Groups")
local HealthComp = require("../src/core/entities/comp/HealthComp")
local HitboxComp = require("../src/core/entities/comp/HitboxComp")
local Num = require("../src/core/java/Num")
local Position = require("../src/core/arc/math/geom/Position")
local PhysicsComp = require("../src/core/entities/comp/PhysicsComp")
local RotComp = require("../src/core/entities/comp/RotComp")
local Rules = require("../src/core/game/Rules")
local ShieldComp = require("../src/core/entities/comp/ShieldComp")
local StatusComp = require("../src/core/entities/comp/StatusComp")
local StatusEffects = require("../src/core/content/StatusEffects")
local SyncComp = require("../src/core/entities/comp/SyncComp")
local Team = require("../src/core/game/Team")
local TeamComp = require("../src/core/entities/comp/TeamComp")
local Teams = require("../src/core/game/Teams")
local Tile = require("../src/core/world/Tile")
local Time = require("../src/core/arc/util/Time")
local Lightning = require("../src/core/entities/Lightning")
local Vars = require("../src/core/Vars")
local Vec2: any = require("../src/core/arc/math/geom/Vec2")
local World = require("../src/core/core/World")

local bullets = {}

bullets.float = Num.intBitsToFloat

-- A float's bits. It has to be one: what isn't rounded where Java rounds shows here.
function bullets.bits(x: number): number
	if x == x and Num.f32(x) ~= x then
		error(`{x} is not a float`, 2)
	end
	return Num.floatToRawIntBits(x)
end

local bits = bullets.bits

function bullets.bit(x: boolean): number
	return if x then 1 else 0
end

-- data/upstream/vectors/bullets-<name>.json.
function bullets.vectors(name: string): any
	return json.decode(fs.readFile(`data/upstream/vectors/bullets-{name}.json`))
end

-- What has happened since the last takeLog().
local log: { any } = {}

function bullets.log(...: any)
	table.insert(log, { ... })
end

function bullets.takeLog(): { any }
	local taken = log
	log = {}
	return taken
end

-- UnitComp's answers, for a unit that carries nothing.
local UnitComp: any = {
	fields = { elevation = 0, index = 0, aimX = 0, aimY = 0 },
	component = {
		name = "UnitComp",
		depends = { HealthComp, HitboxComp, PhysicsComp, RotComp, ShieldComp, StatusComp, SyncComp, TeamComp },
		nulls = { "type", "controller" },
		-- it dies in place, and there is no fog
		replace = { kill = true, inFogTo = true },
	},
}

function UnitComp.bounds(self: any): number
	return self.hitSize * 2
end

function UnitComp.isGrounded(self: any): boolean
	return self.elevation < Num.f32(0.001)
end

function UnitComp.isFlying(self: any): boolean
	return self.elevation >= Num.f32(0.09)
end

function UnitComp.checkTarget(self: any, air: boolean, ground: boolean): boolean
	return (self:isGrounded() and ground) or (self:isFlying() and air)
end

function UnitComp.hittable(self: any): boolean
	return self.type.hittable
end

function UnitComp.targetable(self: any, _team: any): boolean
	return self.type.targetable
end

function UnitComp.inFogTo(_self: any, _team: any): boolean
	return false
end

function UnitComp.isPlayer(_self: any): boolean
	return false
end

function UnitComp.collision(self: any, other: any, _x: number, _y: number)
	if EntityProcess.is(other, "BulletComp") then
		self.controller:hit(other)
	end
end

function UnitComp.kill(self: any)
	self.dead = true
	bullets.log("kill", self.index)
end

local TestUnit = EntityProcess.define({ name = "TestUnit", value = { UnitComp }, serialize = false, genio = false })

local LoggedBuild: any = setmetatable({}, Building)
LoggedBuild.__index = LoggedBuild

-- BuildingComp's part of PosComp.
for name, method in Position :: any do
	if LoggedBuild[name] == nil then
		LoggedBuild[name] = method
	end
end

function LoggedBuild.getX(self: any): number
	return self.x
end

function LoggedBuild.getY(self: any): number
	return self.y
end

local function teamId(team: any?): number
	return if team == nil then -1 else team.id
end

function LoggedBuild.damage(self: any, amount: number)
	bullets.log("hit", self.index, bits(amount))
	self.health = Num.f32(self.health - amount)
end

function LoggedBuild.damageTeam(self: any, team: any?, amount: number)
	bullets.log("team", self.index, teamId(team), bits(amount))
	self.health = Num.f32(self.health - amount)
end

function LoggedBuild.damageBullet(self: any, _bullet: any, team: any?, amount: number)
	bullets.log("bullet", self.index, teamId(team), bits(amount))
	self.health = Num.f32(self.health - amount)
end

function LoggedBuild.kill(self: any)
	self.dead = true
	bullets.log("killed", self.index)
end

function LoggedBuild.isValid(self: any): boolean
	return self.tile.build == self and not self.dead
end

function LoggedBuild.healthf(self: any): number
	return Num.f32(self.health / self.maxHealth)
end

function LoggedBuild.damaged(self: any): boolean
	return self.health < Num.f32(self.maxHealth - Num.f32(0.001))
end

function LoggedBuild.collide(_self: any, _bullet: any): boolean
	return true
end

function LoggedBuild.collision(self: any, bullet: any): boolean
	local amount = bullet.type:buildingDamage(bullet)
	bullets.log("collision", self.index, bits(amount))
	self.health = Num.f32(self.health - amount)
	return self.block.name ~= "thorium-reactor"
end

function LoggedBuild.heal(self: any, amount: number)
	bullets.log("heal", self.index, bits(amount))
	self.health = Num.min(Num.f32(self.health + amount), self.maxHealth)
end

function LoggedBuild.applyHealSuppression(self: any, amount: number, _color: any)
	bullets.log("suppress", self.index, bits(amount))
end

function LoggedBuild.applyBoost(self: any, intensity: number, duration: number)
	bullets.log("boost", self.index, bits(intensity), bits(duration))
	self.timeScale = Num.max(self.timeScale, intensity)
end

function LoggedBuild.applySlowdown(self: any, intensity: number, duration: number)
	bullets.log("slowdown", self.index, bits(intensity), bits(duration))
	self.timeScale = Num.min(self.timeScale, intensity)
end

function LoggedBuild.wasRecentlyHealed(_self: any, _duration: number): boolean
	return false
end

function LoggedBuild.absorbLasers(self: any): boolean
	return self.block.absorbLasers
end

function LoggedBuild.isInsulated(self: any): boolean
	return self.block.insulated
end

function LoggedBuild.puddleOn(self: any, puddle: any)
	bullets.log("puddleOn", self.index, puddle.liquid.id)
end

function LoggedBuild.hitbox(self: any, out: any)
	out:setCentered(self.x, self.y, self.block.size * 8, self.block.size * 8)
end

function LoggedBuild.hitSize(self: any): number
	return self.block.size * 8
end

bullets.units = {} :: { any }
bullets.builds = {} :: { any }

-- An empty world of stone on fresh rules and teams.
function bullets.emptyWorld(width: number, height: number)
	Groups.clear()
	Vars.state.rules = Rules.new()
	-- adding a unit over the cap kills it
	Vars.state.rules.disableUnitCap = true
	Vars.state.teams = Teams.new()
	Vars.state.envAttrs = Attributes.new()
	local world: any = World.new()
	Vars.world = world
	world:resize(width, height)
	for y = 0, height - 1 do
		for x = 0, width - 1 do
			bullets.setTile(x, y, "stone", "air")
		end
	end
	Groups.resize(-250, -250, width * 8 + 500, height * 8 + 500)
	bullets.units = {}
	bullets.builds = {}
	log = {}
	Time.setInternalTime(0)
	Time.delta = 1
	Time.clear()
end

-- Tile's own setters wait for the world lane, so this sets the fields they would.
function bullets.setTile(x: number, y: number, floor: string, wall: string): any
	local tile: any = Tile.new(x, y)
	tile.floorField = Vars.content:block(floor)
	tile.overlayField = Vars.content:block("air")
	tile.blockField = Vars.content:block(wall)
	Vars.world.tiles:set(x, y, tile)
	return tile
end

function bullets.addUnit(
	type_: any,
	team: any,
	x: number,
	y: number,
	elevation: number,
	hitSize: number,
	health: number
): any
	local unit = TestUnit.create()
	unit.index = #bullets.units
	unit.type = type_
	unit.team = team
	unit.controller = {
		hit = function(_: any, _bullet: any)
			bullets.log("heard", unit.index)
		end,
	}
	unit:set(x, y)
	unit.elevation = elevation
	unit.hitSize = hitSize
	unit.health = health
	unit.maxHealth = health
	unit:add()
	table.insert(bullets.units, unit)
	return unit
end

function bullets.addBuild(block: any, team: any, x: number, y: number, health: number): any
	local build = setmetatable({}, LoggedBuild) :: any
	Building.construct(build)
	build.index = #bullets.builds
	build.block = block
	build.team = team
	build.health = health
	build.maxHealth = health
	build.tile = Vars.world:tile(x, y)
	build.x = x * 8 + block.offset
	build.y = y * 8 + block.offset
	local offset = Num.idiv(block.size - 1, 2)
	for dx = 0, block.size - 1 do
		for dy = 0, block.size - 1 do
			local tile = Vars.world:tile(x + dx - offset, y + dy - offset)
			if tile ~= nil then
				tile.build = build
			end
		end
	end
	table.insert(bullets.builds, build)
	return build
end

-- The buildings a search finds, by a plain look at each, as the vectors' own indexer does: the real one is the
-- pathfinding lane's.
bullets.plainIndexer = {} :: any

function bullets.plainIndexer.findEnemyTile(
	_: any,
	team: any,
	x: number,
	y: number,
	range: number,
	_priority: any,
	pred: (any) -> boolean
): any
	local best: any = nil
	for _, build in bullets.builds do
		if
			build.team ~= team
			and build.team ~= Team.derelict
			and build:within(x, y, range)
			and pred(build)
			and (best == nil or build:dst2(x, y) < best:dst2(x, y))
		then
			best = build
		end
	end
	return best
end

function bullets.plainIndexer.eachBlock(
	_: any,
	team: any,
	x: number,
	y: number,
	range: number,
	pred: (any) -> boolean,
	cons: (any) -> ()
): boolean
	local any = false
	for _, build in bullets.builds do
		if (team == nil or build.team == team) and build:within(x, y, range) and pred(build) then
			any = true
			cons(build)
		end
	end
	return any
end

function bullets.plainIndexer.allBuildings(_: any, x: number, y: number, range: number, cons: (any) -> ())
	for _, build in bullets.builds do
		if build:within(x, y, Num.f32(range + build:hitSize() / 2)) then
			cons(build)
		end
	end
end

-- An effect that logs where it is asked for.
function bullets.loggedEffect(name: string): any
	local function create(_: any, x: number, y: number, rotation: number, color: any, data: any?)
		local class = if type(data) == "table" then getmetatable(data :: any) else nil
		local index = if class == nil or class == Vec2 then -1 else bullets.indexOf(data)
		bullets.log("effect", name, bits(x), bits(y), bits(rotation), Num.int32(color:rgba()), index)
		if class == Vec2 then
			bullets.log("to", bits((data :: any).x), bits((data :: any).y))
		elseif type(data) == "number" then
			bullets.log("to", bits(data))
		end
	end
	return setmetatable({ create = create }, Effect)
end

-- Teams.updateTeamStats' part for a world without cores or players: the units in their teams' trees, and the teams that
-- are present. (The rest of Teams is the game lane's.)
function bullets.updateTeams()
	Vars.state.teams.present:clear()
	for _, team in Team.all do
		local data = team:data()
		data.presentFlag = false
		if data.unitTree ~= nil then
			data.unitTree:clear()
		end
	end
	for _, unit in Groups.unit do
		local data = unit.team:data()
		data:tree():insert(unit)
		data.presentFlag = true
	end
	for _, team in Team.all do
		local data = team:data()
		if data.presentFlag or data:active() then
			Vars.state.teams.present:add(data)
		end
	end
end

function bullets.indexOf(x: any?): number
	if x == nil or x.index == nil then -- a block, say
		return -1
	end
	return if EntityProcess.is(x, "BuildingComp") then 1000 + x.index else x.index
end

function bullets.state(): { any }
	local out: { any } = {}
	for _, unit in bullets.units do
		local sum = 0
		local i = unit:statusBits():nextSetBit(0)
		while i >= 0 do
			sum += i + 1
			i = unit:statusBits():nextSetBit(i + 1)
		end
		table.insert(out, {
			bits(unit.health),
			bits(unit.vel.x),
			bits(unit.vel.y),
			bullets.bit(unit.dead),
			sum,
			bits(unit:getDuration(StatusEffects.burning)),
		})
	end
	for _, build in bullets.builds do
		table.insert(out, { bits(build.health) })
	end
	return out
end

-- What run shows: each effect of the named ones it asks for, as { name, at's arguments }, and each shake. No effect is
-- made.
function bullets.shown(names: { string }, run: () -> ()): { any }
	local shown: { any } = {}
	for _, name in names do
		(Fx :: any)[name].at = function(_: any, ...: any)
			table.insert(shown, { name, ... })
		end
	end
	local shake = Effect.shake
	Effect.shake = function(...: any)
		table.insert(shown, { "shake", ... })
	end
	local ok, err = pcall(run)
	Effect.shake = shake
	for _, name in names do
		(Fx :: any)[name].at = nil
	end
	if not ok then
		error(err, 0)
	end
	return shown
end

-- Listens to an event or a trigger until the test that asked is over (headless).
local listeners: { { any } } = {}
function bullets.listen(class: any, listener: (any) -> ())
	Events.on(class, listener)
	table.insert(listeners, { class, listener })
end

-- Runs a test as Java's vectors ran: a headless server with the content loaded. What it changes is put back.
function bullets.headless(run: () -> ()): () -> ()
	return function()
		Vars.init()
		Vars.content = ContentLoader.new()
		Vars.content:createBaseContent()
		Vars.content:init()
		-- UnitType.init reads this off an example unit, which the units lane brings
		Vars.content:unit("atrax").allowLegStep = true
		local world, delta, now, indexer = Vars.world, Time.delta, Time.time, Vars.indexer
		-- every bolt moves it on, and the power worlds count from Java's
		local lightning = Lightning.lastSeed
		-- Without a block indexer, until a test makes one.
		Vars.headless, Vars.indexer = true, nil
		local ok, err = xpcall(run, function(problem: any): string
			return `{problem}\n{debug.traceback()}`
		end)
		for _, pair in listeners do
			Events.remove(pair[1], pair[2])
		end
		table.clear(listeners)
		Groups.clear()
		Vars.headless = false
		Time.clear()
		Vars.init()
		Vars.world, Time.delta, Time.time, Vars.indexer = world, delta, now, indexer
		Lightning.lastSeed = lightning
		if not ok then
			error(err, 0)
		end
	end
end

return bullets
