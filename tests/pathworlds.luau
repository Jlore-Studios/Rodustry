--!strict
-- Rodustry: original file (GPL-3.0).
-- The small worlds of tools/extract/VectorsPathfinding.java, for the specs of src/core/ai: load(w) builds one from its
-- JSON in Vars.world, on the real content, and put(w, edit) places a block as Tile.setBlock does.
--
-- The port's Tile can't yet reach its neighbours, hold a building or change (its header says what is missing), so these
-- tiles are Tiles with those methods filled in here, and their buildings plain tables with the few members the
-- lane's classes read. Once Tile and Building have them, this file should go through Tile.setBlock instead: the numbers
-- the specs hold the port to are Java's either way.
local BlockIndexer = require("../src/core/ai/BlockIndexer")
local Blocks = require("../src/core/content/Blocks")
local CacheLayer = require("../src/core/graphics/CacheLayer")
local ControlPathfinder = require("../src/core/ai/ControlPathfinder")
local CoreBlock = require("../src/core/world/blocks/storage/CoreBlock")
local EventType = require("../src/core/game/EventType")
local Events = require("../src/core/arc/Events")
local GameState = require("../src/core/core/GameState")
local Num = require("../src/core/java/Num")
local Position = require("../src/core/arc/math/geom/Position")
local Team = require("../src/core/game/Team")
local Tile = require("../src/core/world/Tile")
local Vars = require("../src/core/Vars")
local WaveSpawner = require("../src/core/ai/WaveSpawner")
local World = require("../src/core/core/World")

local pathworlds = {}

local content: any = nil

local preChange = EventType.TilePreChangeEvent.new()
local tileChange = EventType.TileChangeEvent.new()
local floorChange = EventType.TileFloorChangeEvent.new()
local overlayChange = EventType.TileOverlayChangeEvent.new()

local WorldTile = setmetatable({}, { __index = Tile }) :: any
WorldTile.__index = WorldTile
WorldTile.__tostring = Tile.toString

local WorldBuild = {} :: any
WorldBuild.__index = WorldBuild
WorldBuild.dst = Position.dst
WorldBuild.dst2 = Position.dst2
WorldBuild.within = Position.within

function WorldBuild.getX(self: any): number
	return self.x
end

function WorldBuild.getY(self: any): number
	return self.y
end

function WorldBuild.pos(self: any): number
	return self.tile:pos()
end

function WorldBuild.hitSize(self: any): number
	return self.tile:block().size * 8
end

function WorldBuild.hitbox(self: any, out: any)
	out:setCentered(self.x, self.y, self.block.size * 8, self.block.size * 8)
end

function WorldBuild.damaged(self: any): boolean
	return self.health < Num.f32(self.block.health - Num.f32(0.001))
end

-- There is no fog in these worlds.
function WorldBuild.isDiscovered(_self: any, _viewer: any): boolean
	return true
end

-- DoorBuild's and AutoDoorBuild's: a door is solid while it is closed, as these all are. No other building here is by
-- itself.
function WorldBuild.checkSolid(self: any): boolean
	local name = self.block.name
	return name == "door" or name == "door-large" or name == "blast-door"
end

-- Turret.TurretBuild.range() without ammo.
local function range(self: any): number
	return self.block.range
end

-- Building.updateProximity, as far as CoreBuild.onProximityUpdate goes.
local function updateProximity(build: any)
	if CoreBlock.instanceOf(build.block) then
		Vars.state.teams:registerCore(build)
	end
end

function WorldTile.solid(self: any): boolean
	local build = self.build
	return self.blockField.solid or self.floorField.solid or (build ~= nil and build:checkSolid())
end

function WorldTile.nearby(self: any, a: any, b: number?): any
	if type(a) == "table" then
		return Vars.world:tile(self.x + a.x, self.y + a.y)
	elseif b ~= nil then
		return Vars.world:tile(self.x + a, self.y + b)
	end
	if a == 0 then
		return Vars.world:tile(self.x + 1, self.y)
	elseif a == 1 then
		return Vars.world:tile(self.x, self.y + 1)
	elseif a == 2 then
		return Vars.world:tile(self.x - 1, self.y)
	elseif a == 3 then
		return Vars.world:tile(self.x, self.y - 1)
	end
	return nil
end

function WorldTile.getLinkedTiles(self: any, cons: (any) -> ())
	local block = self.blockField
	if not block:isMultiblock() then
		cons(self)
		return
	end
	for dx = 0, block.size - 1 do
		for dy = 0, block.size - 1 do
			local other = Vars.world:tile(self.x + dx + block.sizeOffset, self.y + dy + block.sizeOffset)
			if other ~= nil then
				cons(other)
			end
		end
	end
end

local function firePre(tile: any)
	if not Vars.world:isGenerating() then
		Events.fire(preChange:set(tile))
	end
end

local function fireChanged(tile: any)
	if not Vars.world:isGenerating() then
		Vars.world.tileChanges += 1
		Events.fire(tileChange:set(tile))
	end
end

-- Tile.setBlock, as far as the block, the building and the events go.
function WorldTile.setBlock(self: any, block: any, team: any)
	local world = Vars.world
	firePre(self)
	local old = self.build
	if old ~= nil and CoreBlock.instanceOf(old.block) then
		Vars.state.teams:unregisterCore(old)
	end
	if old ~= nil and old.block:isMultiblock() then
		local offset = -Num.idiv(old.block.size - 1, 2)
		for dx = 0, old.block.size - 1 do
			for dy = 0, old.block.size - 1 do
				local other = world:tile(old.tile.x + dx + offset, old.tile.y + dy + offset)
				if other ~= nil and other ~= self then
					firePre(other)
					other.build = nil
					other.blockField = content:block("air")
					fireChanged(other)
				end
			end
		end
	end

	self.blockField = block
	self.build = nil
	if block:hasBuilding() then
		self.build = setmetatable({
			tile = self,
			team = team,
			block = block,
			health = Num.f32(block.health),
			x = self:drawx(),
			y = self:drawy(),
			wasDamaged = false,
			indexerBuildIndex = 0,
			indexerBuildTypeIndex = 0,
			range = if block.attacks then range else nil,
		}, WorldBuild)
	end

	if block:isMultiblock() then
		local entity = self.build
		local offset = -Num.idiv(block.size - 1, 2)
		for pass = 0, 1 do
			for dx = 0, block.size - 1 do
				for dy = 0, block.size - 1 do
					local other = world:tile(self.x + dx + offset, self.y + dy + offset)
					if other ~= nil and other ~= self then
						if pass == 0 then
							other:setBlock(content:block("air"), Team.derelict)
						else
							other.build = entity
							other.blockField = block
						end
					end
				end
			end
		end
	end
	if self.build ~= nil and not world:isGenerating() then
		updateProximity(self.build)
	end
	fireChanged(self)
end

function WorldTile.setFloor(self: any, floor: any)
	local prev = self.floorField
	if prev == floor then
		return
	end
	self.floorField = floor
	if not Vars.world:isGenerating() then
		if Vars.pathfinder ~= nil then
			Vars.pathfinder:updateTile(self)
		end
		Events.fire(floorChange:set(self, prev, floor))
	end
end

function WorldTile.setOverlay(self: any, overlay: any)
	local prev = self.overlayField
	if prev == overlay then
		return
	end
	self.overlayField = overlay
	if not Vars.world:isGenerating() then
		Events.fire(overlayChange:set(self, prev, overlay))
	end
end

function pathworlds.put(edit: any)
	Vars.world:tile(edit[2], edit[3]):setBlock(content:block(edit[1]), Team.get(edit[4]))
end

-- One of the vectors' operations on a loaded world.
function pathworlds.apply(op: { any })
	local world = Vars.world
	local kind = op[1]
	if kind == "block" then
		world:tile(op[3], op[4]):setBlock(content:block(op[2]), Team.get(op[5]))
	elseif kind == "floor" then
		world:tile(op[3], op[4]):setFloor(content:block(op[2]))
	elseif kind == "overlay" then
		world:tile(op[3], op[4]):setOverlay(content:block(op[2]))
	elseif kind == "damage" then
		local build = world:tile(op[2], op[3]).build
		build.health = Num.f32(op[4])
		Vars.indexer:notifyHealthChanged(build)
	elseif kind == "heal" then
		world:tile(op[2], op[3]).build.health = Num.f32(op[4])
	elseif kind == "team" then
		-- Building.changeTeam, as far as the indexer goes.
		local build = world:tile(op[2], op[3]).build
		Vars.indexer:removeIndex(build.tile)
		build.team = Team.get(op[4])
		Vars.indexer:addIndex(build.tile)
	else
		error(`unknown operation {kind}`)
	end
end

-- The listeners registered while a test runs, to take off again: { class, listener }.
local listening: { { any } } = {}

local function dropListeners()
	for _, entry in listening do
		Events.remove(entry[1], entry[2])
	end
	table.clear(listening)
end

local function assign(to: any, from: any)
	for key, value in from do
		to[key] = value
	end
end

-- The real content, with the cache layers its blocks are on (Vars.init makes new ones). Another spec can make its own
-- content, and then Blocks' fields are that one's, so this one is made again. Block classes register listeners of their
-- own as they load, which must stay.
local layers: any = nil
local function loadContent()
	if content == nil or content:block("air") ~= Blocks.air then
		Vars.init()
		Vars.content:createBaseContent()
		Vars.content:init()
		content = Vars.content
		layers = table.clone(CacheLayer)
	end
end

-- The spec's tests, each leaving Vars and the event listeners as it found them for the specs that run after it.
function pathworlds.tests(tests: { [string]: () -> () }): { [string]: () -> () }
	local events = Events :: any
	local vars = Vars :: any
	local wrapped: { [string]: () -> () } = {}
	for name, test in tests do
		wrapped[name] = function()
			local before = table.clone(vars)
			local layersBefore = table.clone(CacheLayer)
			loadContent()
			assign(CacheLayer, layers)
			local on, run = events.on, events.run
			events.on = function(class: any, listener: any)
				table.insert(listening, { class, listener })
				on(class, listener)
			end
			events.run = function(trigger: any, listener: () -> ())
				events.on(trigger, function(_: any)
					listener()
				end)
			end
			local ok, err = pcall(test)
			events.on, events.run = on, run
			dropListeners()
			for key in table.clone(vars) do
				vars[key] = before[key]
			end
			assign(vars, before)
			assign(CacheLayer, layersBefore)
			if not ok then
				error(err, 0)
			end
		end
	end
	return wrapped
end

-- Builds the world, with waves on, and nothing listening yet. Call loaded() once the listeners are.
function pathworlds.load(w: any)
	dropListeners()
	Vars.state = GameState.new()
	Vars.content = content
	local rules = Vars.state.rules
	rules.waves = true
	rules.coreCapture = w.coreCapture
	rules.canGameOver = false

	local world = World.new()
	Vars.world = world
	local tiles = world:resize(w.w, w.h)
	world:setGenerating(true)
	for i = 0, w.w * w.h - 1 do
		local tile: any = setmetatable(Tile.new(i % w.w, i // w.w) :: any, WorldTile)
		tile.floorField = content:block(w.floors[w.floor[i + 1] + 1])
		if w.overlay ~= nil then
			tile.overlayField = content:block(w.overlays[w.overlay[i + 1] + 1])
		end
		tiles:seti(i, tile)
	end
	for i = 0, w.w * w.h - 1 do
		if w.wall[i + 1] == 1 then
			tiles:geti(i):setBlock(content:block(w.wallBlock), Team.derelict)
		end
	end
	for _, spawn in w.spawns do
		tiles:getn(spawn[1], spawn[2]):setOverlay(content:block("spawn"))
	end
	for _, build in w.builds do
		pathworlds.put(build)
	end
	world:addDarkness(tiles)

	-- In the order upstream's Vars.init makes them, before the pathfinder.
	Vars.spawner = WaveSpawner.new()
	Vars.indexer = BlockIndexer.new()
	Vars.pathfinder = nil
	-- Whoever makes the next ControlPathfinder has it listen again.
	ControlPathfinder.initialized = false
	Vars.controlPath = {
		updated = {},
		updateTile = function(self: any, tile: any)
			table.insert(self.updated, tile)
		end,
	}
end

function pathworlds.loaded()
	-- World.endMapLoad: every building updates its proximity, in the tiles' order.
	for _, tile in Vars.world.tiles do
		if tile.build ~= nil and tile:isCenter() then
			updateProximity(tile.build)
		end
	end
	Vars.world:setGenerating(false)
	Events.fire(EventType.WorldLoadEvent.new())
end

return pathworlds
