--!strict
-- Rodustry: original file (GPL-3.0).
-- The small worlds of tools/extract/VectorsPathfinding.java, for the specs of src/core/ai: load(w) builds one from its
-- JSON in Vars.world, on the real content, and put(w, edit) places a block as Tile.setBlock does.
--
-- The port's Tile can't yet reach its neighbours, hold a building or change (its header says what is missing), so these
-- tiles are Tiles with those methods filled in here, and their buildings plain tables with the few fields the
-- pathfinders read. Once Tile and Building have them, this file should go through Tile.setBlock instead: the numbers
-- the specs hold the port to are Java's either way.
local EventType = require("../src/core/game/EventType")
local Events = require("../src/core/arc/Events")
local Num = require("../src/core/java/Num")
local Seq = require("../src/core/arc/struct/Seq")
local Team = require("../src/core/game/Team")
local Tile = require("../src/core/world/Tile")
local Vars = require("../src/core/Vars")
local World = require("../src/core/core/World")
local latest = require("./latest")

local pathworlds = {}

local content: any = nil

local preChange = EventType.TilePreChangeEvent.new()
local tileChange = EventType.TileChangeEvent.new()

local WorldTile = setmetatable({}, { __index = Tile }) :: any
WorldTile.__index = WorldTile
WorldTile.__tostring = Tile.toString

-- DoorBuild's and AutoDoorBuild's checkSolid: a door is solid while it is closed, as these all are. No other building
-- here is by itself.
local function checkSolid(build: any): boolean
	return build.block.name == "door" or build.block.name == "blast-door"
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
		Events.fire(tileChange:set(tile))
	end
end

-- Tile.setBlock, as far as the block, the building and the events go.
function WorldTile.setBlock(self: any, block: any, team: any)
	local world = Vars.world
	firePre(self)
	local old = self.build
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
		self.build =
			{ tile = self, team = team, block = block, health = Num.f32(block.health), checkSolid = checkSolid }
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
	fireChanged(self)
end

-- The core buildings of team's enemies, in the order BlockIndexer.getEnemy gives them: it walks the active teams, which
-- the vectors' "enemies" already has.
local function enemyCores(w: any, team: any): Seq.Seq
	local out = Seq.new()
	for _, enemy in w.enemies do
		if enemy.team == team.id then
			for _, pos in enemy.cores do
				out:add(Vars.world.tiles:geti(pos).build)
			end
		end
	end
	return out
end

function pathworlds.put(edit: any)
	Vars.world:tile(edit[2], edit[3]):setBlock(content:block(edit[1]), Team.get(edit[4]))
end

-- The listeners registered while a test runs, to take off again: { class, listener }.
local listening: { { any } } = {}

local function dropListeners()
	for _, entry in listening do
		Events.remove(entry[1], entry[2])
	end
	table.clear(listening)
end

-- The real content, made once, and again if another spec has made its own since. Block classes register listeners of their own as they load, which must stay.
local function loadContent()
	if not latest(content) then
		Vars.init()
		Vars.content:createBaseContent()
		Vars.content:init()
		content = Vars.content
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
			loadContent()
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
			for key, value in before do
				vars[key] = value
			end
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
	Vars.init()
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
		tiles:seti(i, tile)
	end
	for i = 0, w.w * w.h - 1 do
		if w.wall[i + 1] == 1 then
			tiles:geti(i):setBlock(content:block("stone-wall"), Team.derelict)
		end
	end
	local spawns = Seq.new(false)
	for _, spawn in w.spawns do
		local tile = tiles:getn(spawn[1], spawn[2])
		tile.overlayField = content:block("spawn")
		spawns:add(tile)
	end
	for _, build in w.builds do
		pathworlds.put(build)
	end
	world:addDarkness(tiles)

	Vars.indexer = {
		getEnemy = function(_self: any, team: any, _flag: any): Seq.Seq
			return enemyCores(w, team)
		end,
	}
	Vars.spawner = {
		getSpawns = function(_self: any): Seq.Seq
			return spawns
		end,
	}
	Vars.controlPath = {
		updated = {},
		updateTile = function(self: any, tile: any)
			table.insert(self.updated, tile)
		end,
	}
end

function pathworlds.loaded()
	Vars.world:setGenerating(false)
	Events.fire(EventType.WorldLoadEvent.new())
end

return pathworlds
