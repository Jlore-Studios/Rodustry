--!strict
-- Rodustry: original file (GPL-3.0).
-- Tower Defense (docs/PLAN.md, M13). Everyone is one team with one core. Waves of enemies come at the start of a fixed
-- path and walk it to the core, which each one that arrives damages. The round ends when the core falls, scored by the
-- waves cleared, and the next one is on the next map.
--
-- The host makes one TowerDefense for its Logic, and calls start, join and leave. The rest follows the game's own updates.
-- What a player wants to do goes through guard:allow (BuildGuard), which the host adds to its Administration's action
-- filters. Of a player the mode uses name, uuid(), setTeam(team) and clearUnit(), and a unit's getPlayer() gives one.
--
-- What the plan leaves open, and what this does:
--   - Enemies walk; none fly, swim or shoot. Upstream's WaveSpawner makes them, from the rules' spawn groups and wave
--     timer, and each gets a PathAI. Their team deals no damage, so what goes off as they die hurts nothing either.
--   - An enemy at the core is gone, and the core loses its size (UnitType.hitSize) times TowerConfig.coreDamage.
--   - A wave is cleared once none of it is left, whether it was destroyed or got through. Waves that end in the frame the
--     core falls don't count.
--   - The path's floor can't be built on, by a tag of the rules that Build reads (Build.closedFloorTag). A wall that nobody
--     can take down goes along both of its sides (TowerConfig.pathWall), up to the core.
local Build = require("../world/Build")
local BuildGuard = require("./BuildGuard")
local Events = require("../arc/Events")
local EventType = require("../game/EventType")
local ModeEvents = require("./ModeEvents")
local ModeRules = require("./ModeRules")
local PathAI = require("./PathAI")
local Seq = require("../arc/struct/Seq")
local SpawnGroup = require("../game/SpawnGroup")
local Team = require("../game/Team")
local Time = require("../arc/util/Time")
local TowerConfig = require("./TowerConfig")
local TowerMaps = require("./TowerMaps")
local TowerPath = require("./TowerPath")

local TowerDefense = {}
TowerDefense.__index = TowerDefense

TowerDefense.name = "towerDefense"

type Fields = {
	config: TowerConfig.TowerConfig,
	maps: { TowerMaps.TowerMap },
	logic: any,
	guard: BuildGuard.BuildGuard,
	-- The map of this round, from 1, and its path. 0 before the first.
	mapIndex: number,
	path: TowerPath.TowerPath,
	running: boolean,
	elapsed: number,
	-- How many waves are over.
	cleared: number,
	-- Everyone connected, in the order they came.
	players: { any },
	-- The living enemies, and which wave each came in, from 1.
	enemies: { { unit: any, wave: number } },
	drop: () -> (),
}

export type TowerDefense = typeof(setmetatable({} :: Fields, TowerDefense))

-- Required on first use: these modules' own requires reach Vars, which a host may load after this one.
local Vars: any
local function vars(): any
	Vars = Vars or (require :: any)("../Vars")
	return Vars
end

function TowerDefense.new(logic: any, config: TowerConfig.TowerConfig?, maps: { TowerMaps.TowerMap }?): TowerDefense
	local used = config or TowerConfig.with()
	local rotation = maps or TowerMaps
	local self: TowerDefense
	self = setmetatable(
		{
			config = used,
			maps = rotation,
			logic = logic,
			guard = BuildGuard.new(used),
			mapIndex = 0,
			path = TowerPath.new(rotation[1].path),
			running = false,
			elapsed = 0,
			cleared = 0,
			players = {},
			enemies = {},
			drop = Events.collect(function()
				Events.on(EventType.UnitSpawnEvent, function(e: any)
					self:spawned(e.unit)
				end)
				Events.run(EventType.Trigger.afterGameUpdate, function()
					self:update()
				end)
			end),
		} :: Fields,
		TowerDefense
	)
	return self
end

-- Takes the mode off the game. The world stays as it is.
function TowerDefense.stop(self: TowerDefense)
	self.running = false
	self.drop()
	self.guard:stop()
end

local function groupOf(content: any, group: TowerConfig.Group): any
	local unitType = assert(content:unit(group.unit), group.unit)
	local made: any = SpawnGroup.new(unitType)
	made.begin = group.begin
	made["end"] = group.last or made["end"]
	made.spacing = group.spacing or made.spacing
	made.unitAmount = group.amount or made.unitAmount
	made.unitScaling = group.scaling or made.unitScaling
	made.max = group.max or made.max
	made.shields = group.shields or made.shields
	made.shieldScaling = group.shieldScaling or made.shieldScaling
	if group.boss then
		made.effect = content:statusEffect("boss")
	end
	return made
end

-- The rules of a round.
function TowerDefense.applyRules(self: TowerDefense, rules: any)
	local config, content = self.config, vars().content
	ModeRules.apply(rules, config.planet, config.loadout)
	rules.modeName = "Tower Defense"
	rules.pvp = false
	rules.attackMode = false
	rules.waves = true
	rules.waveTimer = true
	rules.waitEnemies = false
	rules.winWave = 0
	rules.waveSpacing = config.waveSpacing
	rules.initialWaveSpacing = config.firstWave
	-- Players may build and stand by the enemies' start. The path itself is what's closed.
	rules.dropZoneRadius = 0
	rules.coreIncinerates = true
	-- A processor's unit builds over blocks and picks them up, and nobody asks whose they are (BuildGuard).
	rules.logicUnitControl = false
	-- The waves destroy no block, so what explodes is a player's, a reactor say, and would take down what others built.
	rules.reactorExplosions = false
	rules.damageExplosions = false
	rules.tags:put(Build.closedFloorTag, config.pathFloor)
	-- What a dying unit's explosion does is worked out from this too (Rules.unitCrashDamage).
	rules.teams:get(rules.waveTeam).unitDamageMultiplier = 0

	rules.spawns = Seq.new()
	for _, group in config.waves do
		rules.spawns:add(groupOf(content, group))
	end
end

-- Whether a tile is the path's, which nothing can be built on.
function TowerDefense.onPath(self: TowerDefense, x: number, y: number): boolean
	local config, path = self.config, self.path
	if not path:covers(x, y, config.pathReach) then
		return false
	elseif not config.coreSides then
		return true
	end
	local corners = self:map().path
	local last, before = corners[#corners], corners[#corners - 1]
	local core = vars().content:block(config.core)
	local first = core.sizeOffset
	local tilesize = vars().tilesize
	local along = path:nearest(x * tilesize, y * tilesize, 0, path.length)
	if along < path.length - core.size * tilesize then
		return true
	end
	-- Whether it lies before the core's edge, as the enemies come.
	if last[2] == before[2] then
		return if last[1] > before[1] then x < last[1] + first else x > last[1] + first + core.size - 1
	elseif last[1] == before[1] then
		return if last[2] > before[2] then y < last[2] + first else y > last[2] + first + core.size - 1
	end
	return true
end

-- The tiles beside the path, by x + y * width: all that touch it, at a corner too, but for those by the core, where what is built has to reach it.
function TowerDefense.besidePath(self: TowerDefense, map: TowerMaps.TowerMap): { [number]: boolean }
	local on: { [number]: boolean }, beside: { [number]: boolean } = {}, {}
	local width, height = map.width, map.height
	for y = 0, height - 1 do
		for x = 0, width - 1 do
			on[x + y * width] = self:onPath(x, y)
		end
	end
	local path, tilesize = self.path, vars().tilesize
	-- As near as the least of the enemies comes: the core's corners stay free as well.
	local last = path.length - vars().content:block(self.config.core).size * tilesize / 2 - tilesize
	for y = 1, height - 2 do
		for x = 1, width - 2 do
			local at = x + y * width
			if on[at] then
				continue
			end
			for i = at - width - 1, at + width - 1, width do
				if on[i] or on[i + 1] or on[i + 2] then
					beside[at] = path:nearest(x * tilesize, y * tilesize, 0, path.length) < last
					break
				end
			end
		end
	end
	return beside
end

-- The round's tiles: rock around the edge, the ground and its patches, and the path and its walls over them.
function TowerDefense.generate(self: TowerDefense, tiles: any, map: TowerMaps.TowerMap)
	local content, config = vars().content, self.config
	local function block(name: string): any
		local found = assert(content:block(name), name)
		return found
	end
	local ground, pathFloor, wall = block(map.floor), block(config.pathFloor), block(config.wall)
	local pathWall, beside = block(config.pathWall), self:besidePath(map)

	tiles:fill()
	for _, tile in tiles do
		local x, y = tile.x, tile.y
		if x == 0 or y == 0 or x == map.width - 1 or y == map.height - 1 then
			tile:setFloor(ground)
			tile:setBlock(wall)
			continue
		elseif self:onPath(x, y) then
			tile:setFloor(pathFloor)
			continue
		end
		tile:setFloor(ground)
		if beside[x + y * map.width] then
			tile:setBlock(pathWall)
			continue
		end
		for _, patch in map.patches do
			if (x - patch.x) ^ 2 + (y - patch.y) ^ 2 <= patch.radius ^ 2 then
				if patch.kind == "ore" then
					tile:setOverlay(block(patch.block))
				elseif patch.kind == "floor" then
					tile:setFloor(block(patch.block))
				else
					tile:setBlock(block(patch.block))
				end
				break
			end
		end
	end

	local first, last = map.path[1], map.path[#map.path]
	tiles:get(first[1], first[2]):setOverlay(block("spawn"))
	tiles:get(last[1], last[2]):setBlock(block(config.core), vars().state.rules.defaultTeam)
end

-- Starts a round with everyone who is connected, on the next map in turn, or on the one named by its place.
function TowerDefense.start(self: TowerDefense, mapIndex: number?)
	local Vars = vars()
	self.mapIndex = mapIndex or self.mapIndex % #self.maps + 1
	local map = assert(self.maps[self.mapIndex], "no such map")
	self.path = TowerPath.new(map.path)
	self.running = false
	self.elapsed = 0
	self.cleared = 0
	self.enemies = {}
	self.guard:reset()

	self.logic:reset()
	self:applyRules(Vars.state.rules)
	Vars.world:loadGenerator(map.width, map.height, function(tiles: any)
		self:generate(tiles, map)
	end)
	self.logic:play()
	self.running = true
	Events.fire(ModeEvents.RoundStartEvent.new(TowerDefense.name, nil))

	for _, player in self.players do
		self:admit(player)
	end
end

function TowerDefense.map(self: TowerDefense): TowerMaps.TowerMap
	return self.maps[self.mapIndex]
end

function TowerDefense.core(_self: TowerDefense): any?
	return vars().state.rules.defaultTeam:core()
end

function TowerDefense.admit(_self: TowerDefense, player: any): any
	local team = vars().state.rules.defaultTeam
	player:clearUnit()
	player:setTeam(team)
	return team
end

-- A player's team now: everyone's while a round is on, and derelict otherwise.
function TowerDefense.teamOf(self: TowerDefense, player: any): any
	return if self.running and table.find(self.players, player) ~= nil
		then vars().state.rules.defaultTeam
		else Team.derelict
end

-- A player connects. Returns the team, which is everyone's. Between rounds they spectate.
function TowerDefense.join(self: TowerDefense, player: any): any
	if table.find(self.players, player) ~= nil then
		error("TowerDefense.join: the player is already here", 2)
	end
	table.insert(self.players, player)
	self.guard:join(player:uuid())
	if not self.running then
		player:clearUnit()
		player:setTeam(Team.derelict)
		return Team.derelict
	end
	return self:admit(player)
end

-- A player disconnects. What they built stays theirs, should they come back in the same round.
function TowerDefense.leave(self: TowerDefense, player: any)
	local index = table.find(self.players, player)
	if index ~= nil then
		table.remove(self.players, index)
		self.guard:leave(player:uuid())
	end
end

-- An enemy the wave spawner made: on the path it goes.
function TowerDefense.spawned(self: TowerDefense, unit: any)
	local state = vars().state
	local core = self:core()
	-- A wave can come in the frame the core falls.
	if not self.running or core == nil or unit.team ~= state.rules.waveTeam then
		return
	end
	local tilesize = vars().tilesize
	local margin = core.block.size * tilesize / 2 + tilesize
	unit:setController(PathAI.new(self.path, self.config, margin, function(it: any)
		self:reached(it)
	end))
	-- runWave raises state.wave once the wave is out.
	table.insert(self.enemies, { unit = unit, wave = state.wave })
end

function TowerDefense.reached(self: TowerDefense, unit: any)
	local core = self:core()
	if not self.running or core == nil then
		return
	end
	local damage = unit.hitSize * self.config.coreDamage
	Events.fire(ModeEvents.CoreReachedEvent.new(unit, damage));
	(require :: any)("../gen/Call").unitDespawn(unit)
	core:damageTeam(unit.team, damage)
end

-- After each update of the game: the waves that are over, and whether the core still stands.
function TowerDefense.update(self: TowerDefense)
	if not self.running then
		return
	end
	self.elapsed += Time.delta
	self.guard:update(Time.delta)
	if self:core() == nil then
		self:finish()
		return
	end

	local living: { { unit: any, wave: number } } = {}
	local waves: { [number]: boolean } = {}
	local ongoing = 0
	for _, enemy in self.enemies do
		if not enemy.unit.dead and enemy.unit:isAdded() then
			table.insert(living, enemy)
			if not waves[enemy.wave] then
				waves[enemy.wave] = true
				ongoing += 1
			end
		end
	end
	self.enemies = living
	self.cleared = vars().state.wave - 1 - ongoing
end

function TowerDefense.finish(self: TowerDefense)
	self.running = false
	local placements = {}
	for i, player in self.players do
		placements[i] = table.freeze({ uuid = player:uuid(), name = player.name, team = player.team.id, place = 1 })
	end
	Events.fire(
		ModeEvents.RoundEndEvent.new(
			TowerDefense.name,
			"coreLost",
			self.elapsed,
			table.freeze(placements),
			self.cleared,
			self:map().name
		)
	)
end

return TowerDefense
