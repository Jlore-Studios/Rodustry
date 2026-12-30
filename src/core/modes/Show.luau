--!strict
-- Rodustry: original file (GPL-3.0).
-- A world that plays by itself, to be looked at: behind a place's own menu, say (docs/API.md, "A world behind a menu"). It has
-- a few scenes (ShowScenes), each on ground of its own with rock around it: a base, and who attacks it, again and again.
-- Nobody plays in it, and nothing in it ends.
--
-- The host makes one Show for its Logic, and calls start. What is real: every shot is fired by what a belt or a line of power
-- brought, and whoever comes is aimed at and hit. What isn't: the cores never run out, and what falls is there again after a while.
--
-- A host that knows where somebody looks says so (look). Then the other scenes rest: nothing in them has an update, and no time passes there
-- (rest). Each comes to that once it has gone on for long enough that there is something to see (ShowConfig.ready), one after another.
local Build = require("../world/Build")
local Events = require("../arc/Events")
local EventType = require("../game/EventType")
local Groups: any = require("../gen/Groups")
local Idle = require("../entities/Idle")
local Mathf = require("../arc/math/Mathf")
local ModeEvents = require("./ModeEvents")
local ModeRules = require("./ModeRules")
local PathAI = require("./PathAI")
local Rand = require("../arc/math/Rand")
local Seq = require("../arc/struct/Seq")
local ShowConfig = require("./ShowConfig")
local ShowScenes = require("./ShowScenes")
local Simplex = require("../arc/util/noise/Simplex")
local Team = require("../game/Team")
local Threads = require("../arc/util/Threads")
local Time = require("../arc/util/Time")
local TowerConfig = require("./TowerConfig")
local TowerPath = require("./TowerPath")

local Show = {}
Show.__index = Show

Show.name = "show"

-- An attack, when more of it come next, and those who live.
type Wave = {
	attack: ShowScenes.Attack,
	stage: Stage,
	next: number,
	turn: number,
	living: { { unit: any, born: number } },
}
-- A block of a scene, and since when it has been gone.
type Kept = { x: number, y: number, block: any, team: any, rotation: number, config: any, loaded: any, gone: number? }
-- A unit of a scene's crew, and since when it has been gone.
type Hand = { type: any, team: any, x: number, y: number, unit: any?, gone: number? }

-- A scene as it stands in the world: where its middle is, in tiles.
type Stage = {
	scene: ShowScenes.Scene,
	x: number,
	y: number,
	path: TowerPath.TowerPath?,
	kept: { Kept },
	crew: { Hand },
	-- For how many ticks it has gone on, and whether somebody looks at it.
	elapsed: number,
	looked: boolean,
	-- While it rests, its units, its bullets and what else was about.
	resting: { any }?,
}

-- Where a scene is to be seen: the middle of the view, in tiles, and how many of them from left to right and from top to bottom.
export type View = { name: string, x: number, y: number, width: number, height: number }

export type Place = { x: number, y: number, width: number, height: number }

type Fields = {
	config: ShowConfig.ShowConfig,
	scenes: { ShowScenes.Scene },
	logic: any,
	rand: Rand.Rand,
	stages: { Stage },
	waves: { Wave },
	running: boolean,
	elapsed: number,
	-- When the cores and the blocks were seen to last.
	kept: number,
	-- Whether the host says who looks where. Until then every scene goes on.
	told: boolean,
	-- As every mode has them. Nobody is ever in it.
	players: { any },
	drop: () -> (),
}

export type Show = typeof(setmetatable({} :: Fields, Show))

-- Required on first use: these modules' own requires reach Vars, which a host may load after this one.
local Vars: any
local function vars(): any
	Vars = Vars or (require :: any)("../Vars")
	return Vars
end

local function block(name: string): any
	return assert(vars().content:block(name), name)
end

local teams: { [string]: any } =
	table.freeze({ sharded = Team.sharded, crux = Team.crux, malis = Team.malis, green = Team.green, blue = Team.blue })

local function teamOf(name: string): any
	return assert(teams[name], name)
end

-- What a scene's block is set to: "item:graphite", "unit:dagger".
local function configOf(config: string?): any
	if config == nil then
		return nil
	end
	local kind, name = string.match(config, "^(%w+):(.+)$")
	assert(kind ~= nil and name ~= nil, config)
	local content = vars().content
	return assert(if kind == "item" then content:item(name) else content:unit(name), config)
end

function Show.new(logic: any, config: ShowConfig.ShowConfig?, scenes: { ShowScenes.Scene }?): Show
	local self: Show
	self = setmetatable(
		{
			config = config or ShowConfig.with(),
			scenes = scenes or ShowScenes,
			logic = logic,
			rand = Rand.new(),
			stages = {},
			waves = {},
			running = false,
			elapsed = 0,
			kept = 0,
			told = false,
			players = {},
			drop = Events.collect(function()
				Events.run(EventType.Trigger.afterGameUpdate, function()
					self:update()
				end)
			end),
		} :: Fields,
		Show
	)
	return self
end

-- Takes the mode off the game. The world stays as it is.
function Show.stop(self: Show)
	self.running = false
	self.drop()
end

-- The rules of a show.
function Show.applyRules(self: Show, rules: any)
	local config = self.config
	ModeRules.apply(rules, config.planet, {})
	rules.modeName = "Show"
	rules.pvp = false
	rules.attackMode = false
	-- With waves, the units of every team but the default one have the minds of enemies: they go for the nearest core of another's. They come
	-- from here, though.
	rules.waves = true
	rules.waveTimer = false
	rules.waitEnemies = false
	rules.winWave = 0
	rules.dropZoneRadius = 0
	rules.spawns = Seq.new()
	rules.fog = false
	rules.coreIncinerates = true
	rules.reactorExplosions = false
	for _, scene in self.scenes do
		for _, placed in scene.blocks do
			rules.teams:get(teamOf(placed.team)).blockHealthMultiplier = config.blockHealth
		end
	end
end

-- The map's size, in tiles.
function Show.size(self: Show): (number, number)
	local config = self.config
	return config.apartX * math.min(#self.scenes, config.columns),
		config.apartY * math.ceil(#self.scenes / config.columns)
end

-- Where each scene is to be seen, in their order.
function Show.views(self: Show): { View }
	local out: { View } = {}
	for i, stage in self.stages do
		local view = stage.scene.view
		out[i] = table.freeze({
			name = stage.scene.name,
			x = stage.x + view.x,
			y = stage.y + view.y,
			width = view.width,
			height = view.height,
		})
	end
	return table.freeze(out)
end

-- Fills the tiles of the scenes' ground. What stands on it comes later (Show.furnish).
function Show.generate(self: Show, tiles: any)
	local config, rand = self.config, self.rand
	local edgeSeed, floorSeed, patchSeed = rand:randomInt(1000000), rand:randomInt(1000000), rand:randomInt(1000000)
	local pathFloor, pathWall = block(config.pathFloor), block(config.pathWall)
	local looks = {}
	for i, stage in self.stages do
		local floors, patches = {}, {}
		for at, name in stage.scene.floors do
			floors[at] = block(name)
		end
		for at, patch in stage.scene.patches do
			patches[at] = block(patch.block)
		end
		looks[i] = { floors = floors, patches = patches, wall = block(stage.scene.wall) }
	end

	tiles:fill()
	for _, tile in tiles do
		local x, y = tile.x, tile.y
		if x == 0 then
			Threads.rest()
		end
		local index = y // config.apartY * config.columns + x // config.apartX + 1
		local stage, look = self.stages[index], looks[index]
		if stage == nil then
			-- A last row that isn't full.
			stage, look = self.stages[1], looks[1]
			tile:setFloor(look.floors[1])
			tile:setBlock(look.wall)
			continue
		end
		local dx, dy = x - stage.x, y - stage.y
		local floors = look.floors
		local noise = Simplex.noise2d(floorSeed, 3, 0.5, 1 / config.floorScale, x, y)
		noise = (noise - 0.5) * config.floorSpread + 0.5
		tile:setFloor(floors[math.clamp(math.floor(noise * #floors) + 1, 1, #floors)])

		local edge = (Simplex.noise2d(edgeSeed, 3, 0.5, 1 / config.edgeScale, x, y) * 2 - 1) * config.edgeWobble
		if math.max(math.abs(dx) - config.reachX, math.abs(dy) - config.reachY) > edge then
			tile:setBlock(look.wall)
			continue
		end
		local path = stage.path
		if path ~= nil then
			-- Round its end stands the core.
			local last = path.xs[#path.xs] / Vars.tilesize
			local ends = math.max(math.abs(dx - last), math.abs(dy - path.ys[#path.ys] / Vars.tilesize))
				<= config.pathFree
			if ends then
				continue
			elseif path:covers(dx, dy, config.pathReach) then
				tile:setFloor(pathFloor)
				continue
			elseif path:covers(dx, dy, config.pathReach + 1) then
				tile:setBlock(pathWall)
				continue
			end
		end
		local wobble = (Simplex.noise2d(patchSeed, 2, 0.5, 1 / config.patchScale, x, y) * 2 - 1) * config.patchWobble
		local bare = true
		for at, patch in stage.scene.patches do
			if math.sqrt((dx - patch.x) ^ 2 + (dy - patch.y) ^ 2) + wobble <= patch.radius then
				if patch.kind == "ore" then
					tile:setOverlay(look.patches[at])
				elseif patch.kind == "floor" then
					tile:setFloor(look.patches[at])
				else
					tile:setBlock(look.patches[at])
				end
				bare = false
				break
			end
		end
		if bare and rand:chance(1 / config.boulders) then
			local boulder = tile:floor().decoration
			if boulder ~= nil and not boulder:isAir() then
				tile:setBlock(boulder)
			end
		end
	end
end

-- Puts a scene's block where it belongs, as a player's is once it is built.
local function place(kept: Kept)
	local tile = vars().world:tile(kept.x, kept.y)
	tile:setNet(kept.block, kept.team, kept.rotation)
	local build = tile.build
	if build ~= nil then
		if kept.config ~= nil then
			build:configureAny(kept.config)
		end
		build:placed()
		if kept.loaded ~= nil and build.hasAmmo ~= nil then
			while build:acceptItem(build, kept.loaded) do
				build:handleItem(build, kept.loaded)
			end
		end
	end
end

-- Clears the ground under every block, and puts them all there.
function Show.furnish(self: Show)
	local air = block("air")
	for _, stage in self.stages do
		for _, kept in stage.kept do
			kept.block:iterateTaken(kept.x, kept.y, function(x: number, y: number)
				local tile = vars().world:tile(x, y)
				if tile.build == nil and tile:block() ~= air then
					tile:setBlock(air)
				end
			end)
		end
		for _, kept in stage.kept do
			-- The first one of a kind takes longest, and there are hundreds of blocks.
			Threads.rest()
			place(kept)
		end
	end
end

-- Starts a show. seed: what its ground and its attacks come from.
function Show.start(self: Show, seed: number?)
	vars()
	self.rand:setSeed(seed or 1)
	self.running = false
	self.elapsed, self.kept = 0, 0
	self.stages, self.waves = {}, {}
	local config = self.config

	self.logic:reset()
	self:applyRules(Vars.state.rules)
	for i, scene in self.scenes do
		local column, row = (i - 1) % config.columns, (i - 1) // config.columns
		local stage: Stage = {
			scene = scene,
			x = column * config.apartX + config.apartX // 2,
			y = row * config.apartY + config.apartY // 2,
			path = if scene.path ~= nil then TowerPath.new(scene.path) else nil,
			kept = {},
			crew = {},
			elapsed = 0,
			looked = false,
			resting = nil,
		}
		for at, placed in scene.blocks do
			stage.kept[at] = {
				x = stage.x + placed.x,
				y = stage.y + placed.y,
				block = block(placed.block),
				team = teamOf(placed.team),
				rotation = placed.rotation,
				config = configOf(placed.config),
				loaded = if placed.loaded ~= nil then Vars.content:item(placed.loaded) else nil,
				gone = nil,
			}
		end
		for at, hand in scene.crew do
			stage.crew[at] = {
				type = assert(Vars.content:unit(hand.unit), hand.unit),
				team = teamOf(hand.team),
				x = stage.x + hand.x,
				y = stage.y + hand.y,
				unit = nil,
				gone = nil,
			}
		end
		self.stages[i] = stage
		for _, attack in scene.attacks do
			table.insert(self.waves, { attack = attack, stage = stage, next = attack.first, turn = 0, living = {} })
		end
	end
	local width, height = self:size()
	Vars.world:loadGenerator(width, height, function(tiles: any)
		self:generate(tiles)
	end)
	self:furnish()
	Threads.rest()
	self.logic:play()
	Threads.rest()
	-- Every core has the rules' first items by now, and nothing else.
	self:fill()
	Threads.rest()
	self:man(true)
	self.running = true
	Events.fire(ModeEvents.RoundStartEvent.new(Show.name, seed or 1))
end

-- Fills every core.
function Show.fill(self: Show)
	local content = vars().content
	for _, stage in self.stages do
		if stage.resting ~= nil then
			continue
		end
		for _, kept in stage.kept do
			local build = vars().world:build(kept.x, kept.y)
			if build ~= nil and kept.block.unitType ~= nil and build.storageCapacity ~= nil then
				for _, name in self.config.stock do
					build.items:set(content:item(name), build.storageCapacity)
				end
				build.health = build.maxHealth
			end
		end
	end
end

-- Sees to it that the crews are there: all of them at the start, and whoever has been gone for long enough.
function Show.man(self: Show, begins: boolean?)
	for _, stage in self.stages do
		if stage.resting ~= nil then
			continue
		end
		for _, hand in stage.crew do
			local unit = hand.unit
			if unit ~= nil and not unit.dead and unit:isAdded() then
				hand.gone = nil
			elseif begins or (hand.gone ~= nil and stage.elapsed - hand.gone >= self.config.restoreTicks) then
				hand.unit = hand.type:spawn(hand.team, hand.x * Vars.tilesize, hand.y * Vars.tilesize)
				hand.gone = nil
			else
				hand.gone = hand.gone or stage.elapsed
			end
		end
	end
end

-- Mends what is damaged, and puts back what has been gone for long enough and nobody stands on.
function Show.mend(self: Show)
	local config, world = self.config, vars().world
	local Units = (require :: any)("../entities/Units")
	for _, stage in self.stages do
		if stage.resting ~= nil then
			continue
		end
		for _, kept in stage.kept do
			local tile = world:tile(kept.x, kept.y)
			local build = tile.build
			if build ~= nil and build.block == kept.block and build.team == kept.team then
				kept.gone = nil
				if build.health < build.maxHealth then
					build:heal(build.maxHealth * config.mends)
				end
			elseif kept.gone == nil then
				kept.gone = stage.elapsed
			elseif stage.elapsed - kept.gone >= config.restoreTicks then
				local size = kept.block.size * Vars.tilesize
				local left = kept.x * Vars.tilesize + kept.block.offset - size / 2
				local low = kept.y * Vars.tilesize + kept.block.offset - size / 2
				if
					Build.validPlace(kept.block, kept.team, kept.x, kept.y, kept.rotation)
					and not Units.anyEntities(left, low, size, size)
				then
					place(kept)
					kept.gone = nil
				end
			end
		end
	end
end

function Show.come(self: Show, wave: Wave)
	local attack, stage, config = wave.attack, wave.stage, self.config
	local tilesize = Vars.tilesize
	local team = teamOf(attack.team)
	local from = attack.from[wave.turn % #attack.from + 1]
	wave.turn += 1
	local path = if attack.walks then stage.path else nil
	for _, group in attack.units do
		local type = assert(Vars.content:unit(group.unit), group.unit)
		for _ = 1, group.count do
			local spread = if path ~= nil then config.pathReach / 2 else config.spread
			local x = stage.x + from[1] + self.rand:range(spread)
			local y = stage.y + from[2] + self.rand:range(spread)
			local unit = type:spawn(team, x * tilesize, y * tilesize)
			if unit == nil then
				continue
			end
			table.insert(wave.living, { unit = unit, born = stage.elapsed })
			if path ~= nil then
				unit:setController(PathAI.new(self:worldPath(stage), TowerConfig.with(), tilesize * 2, function(it: any)
					(require :: any)("../gen/Call").unitDespawn(it)
				end))
			else
				unit.rotation = Mathf.angle(stage.x - x, stage.y - y)
			end
		end
	end
end

-- A scene's path in the world.
function Show.worldPath(_self: Show, stage: Stage): TowerPath.TowerPath
	local corners: { { number } } = {}
	local path: { { number } } = stage.scene.path or {}
	for i, corner in path do
		corners[i] = { stage.x + corner[1], stage.y + corner[2] }
	end
	return TowerPath.new(corners)
end

-- After each update of the game: who comes now, and what is to be seen to.
function Show.update(self: Show)
	if not self.running then
		return
	end
	self.elapsed += Time.delta
	for _, stage in self.stages do
		if stage.resting == nil then
			stage.elapsed += Time.delta
		end
	end
	for _, wave in self.waves do
		local elapsed = wave.stage.elapsed
		if elapsed < wave.next then
			continue
		end
		wave.next = elapsed + wave.attack.every
		local living = {}
		for _, one in wave.living do
			if not one.unit.dead and one.unit:isAdded() then
				if elapsed - one.born < self.config.life then
					table.insert(living, one)
				else
					one.unit:kill()
				end
			end
		end
		wave.living = living
		if #living < wave.attack.most then
			self:come(wave)
		end
	end
	if self.elapsed - self.kept >= self.config.keepTicks then
		self.kept = self.elapsed
		self:fill()
		self:mend()
		self:man()
	end
	if self.told then
		self:arrange()
	end
end

--#region who looks, and what rests

-- Says where in the world somebody looks: views, or places of their own, in tiles. None if nobody looks at any, and nil if it isn't known. A scene is
-- seen from where a place comes near its open ground: between them is rock. Not while the game is in an update.
function Show.look(self: Show, places: { Place }?)
	local config = self.config
	self.told = places ~= nil
	for _, stage in self.stages do
		stage.looked = places == nil
		for _, place_ in places or ({} :: { Place }) do
			if
				math.abs(place_.x - stage.x) < config.reachX + config.seenFrom + place_.width / 2
				and math.abs(place_.y - stage.y) < config.reachY + config.seenFrom + place_.height / 2
			then
				stage.looked = true
			end
		end
	end
	self:arrange()
end

-- The scene on whose ground this is, or nil.
local function stageAt(self: Show, x: number, y: number): Stage?
	local config = self.config
	local column, row = x // (config.apartX * Vars.tilesize), y // (config.apartY * Vars.tilesize)
	if column < 0 or column >= config.columns then
		return nil
	end
	return self.stages[row * config.columns + column + 1]
end

-- What moves by itself, and rests with its scene. Power is with the buildings.
local MOVES = { "all", "unit", "bullet" }

-- Takes one out of the game as it is, without anybody hearing of it, or puts it back.
local function leaves(entity: any)
	for _, name in entity.groups do
		local index = `index__{name}`
		Groups[name]:removeIndex(entity, entity[index])
		entity[index] = -1
	end
	-- So the units' physics let go of it, too.
	entity.added = false
end

local function comesBack(entity: any)
	for _, name in entity.groups do
		entity[`index__{name}`] = Groups[name]:addIndex(entity)
	end
	entity.added = true
	if entity.hasPhysicsRef ~= nil then
		vars().unitPhysics:add(entity)
	end
end

-- Has the scenes go on that somebody looks at, and the first of the others that isn't ready yet, and all else rest.
function Show.arrange(self: Show)
	local ready = self.config.ready
	local changed, all, warms = false, true, false
	local rests: { [Stage]: boolean } = {}
	for _, stage in self.stages do
		local goes = stage.looked
		if not goes and not warms and stage.elapsed < ready then
			goes, warms = true, true
		end
		rests[stage] = not goes
		all = all and goes
		changed = changed or goes == (stage.resting ~= nil)
	end
	local idle = Groups.build.idle
	-- Horizon reads what is in there on a client. Here nobody does.
	table.clear(idle.news)
	if not changed then
		return
	end

	for _, stage in self.stages do
		if rests[stage] and stage.resting == nil then
			stage.resting = {}
		elseif not rests[stage] and stage.resting ~= nil then
			for _, entity in stage.resting do
				comesBack(entity)
			end
			stage.resting = nil
		end
	end
	local gone: { any } = {}
	for _, name in MOVES do
		for _, entity in Groups[name] do
			local stage = stageAt(self, entity.x, entity.y)
			if stage ~= nil and rests[stage] then
				table.insert(stage.resting :: { any }, entity)
				table.insert(gone, entity)
			end
		end
	end
	for _, entity in gone do
		leaves(entity)
	end

	Idle.limit(idle, not all)
	for _, build in Groups.build do
		local stage = stageAt(self, build.x, build.y)
		local still = stage ~= nil and rests[stage]
		if still then
			Idle.lower(idle, build)
		else
			Idle.raise(idle, build)
		end
		local graph = if build.power ~= nil then build.power.graph else nil
		local entity = if graph ~= nil then graph.entity else nil
		if entity ~= nil then
			if still then
				entity:remove()
			else
				entity:add()
			end
		end
	end
end

--#endregion

-- Nobody plays here: whoever connects only looks.
function Show.teamOf(_self: Show, _player: any): any
	return Team.derelict
end

function Show.join(_self: Show, player: any): any
	player:clearUnit()
	player:setTeam(Team.derelict)
	return Team.derelict
end

function Show.leave(_self: Show, _player: any) end

return Show
