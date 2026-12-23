--!strict
-- Rodustry: original file (GPL-3.0).
-- The small worlds of tools/extract/VectorsPathfinding.java, for the specs of src/core/ai: load(w) builds one from its
-- JSON in Vars.world, on the real content, and put(edit) places a block, both through the port's own World and Tile.
--
-- The buildings are the blocks' own where their class is ported. Where it isn't yet, a block takes a plain Building with
-- the one thing the lane's classes ask of it: a core that registers with its team, a door that is solid while it is
-- closed (as these all are), a turret with a range. Each goes away by itself once its block names a buildClass.
local BlockIndexer = require("../src/core/ai/BlockIndexer")
local Blocks = require("../src/core/content/Blocks")
local Building: any = require("../src/core/entities/Building")
local CacheLayer = require("../src/core/graphics/CacheLayer")
local ControlPathfinder = require("../src/core/ai/ControlPathfinder")
local CoreBlock = require("../src/core/world/blocks/storage/CoreBlock")
local Events = require("../src/core/arc/Events")
local GameState = require("../src/core/core/GameState")
local Groups: any = require("../src/core/gen/Groups")
local Num = require("../src/core/java/Num")
local PowerNode: any = require("../src/core/world/blocks/power/PowerNode")
local Team = require("../src/core/game/Team")
local Turret = require("../src/core/world/blocks/defense/turrets/Turret")
local UnitTypes: any = require("../src/core/content/UnitTypes")
local Vars = require("../src/core/Vars")
local WaveSpawner = require("../src/core/ai/WaveSpawner")
local World = require("../src/core/core/World")

local pathworlds = {}

local content: any = nil

local function class(): any
	local made: any = setmetatable({}, Building)
	made.__index = made
	-- These worlds only look at the world a building leaves, not at how it goes.
	function made.onDestroyed(_self: any) end
	return made
end

local StandIn = class()

-- CoreBuild's, as far as the team's list of cores goes.
local StandInCore = class()
function StandInCore.onProximityUpdate(self: any)
	Building.onProximityUpdate(self)
	Vars.state.teams:registerCore(self)
end
function StandInCore.getMaximumAccepted(self: any, _item: any): number
	return if Vars.state.rules.coreIncinerates then 1073741823 else self.block.itemCapacity
end
function StandInCore.onRemoved(self: any)
	Building.onRemoved(self)
	Vars.state.teams:unregisterCore(self)
end

-- DoorBuild's and AutoDoorBuild's: a door is solid while it is closed.
local StandInDoor = class()
function StandInDoor.checkSolid(_self: any): boolean
	return true
end

-- Turret.TurretBuild.range() without ammo.
local StandInTurret = class()
function StandInTurret.range(self: any): number
	return self.block.range
end

local doors = { ["door"] = true, ["door-large"] = true, ["blast-door"] = true }

-- Gives each block whose own building class isn't ported a stand-in.
local function standIns()
	-- A turret's own building makes itself a unit, which the units lane brings.
	local units = pcall(UnitTypes.block.create, UnitTypes.block, Team.derelict)
	for _, block in content:blocks() do
		local missing = Turret.instanceOf(block) and not units
		if block:hasBuilding() and (missing or not pcall(block.newBuilding, block)) then
			block.buildClass = if CoreBlock.instanceOf(block)
				then StandInCore
				elseif doors[block.name] then StandInDoor
				elseif block.attacks then StandInTurret
				else StandIn
		end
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
		world:tile(op[2], op[3]).build:changeTeam(Team.get(op[4]))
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
		standIns()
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
			-- Each power node that joins a world raises maxRange.
			local maxRange = PowerNode.maxRange
			loadContent()
			assign(CacheLayer, layers)
			vars.content = content
			local on, run = events.on, events.run
			events.on = function(event: any, listener: any)
				table.insert(listening, { event, listener })
				on(event, listener)
			end
			events.run = function(trigger: any, listener: () -> ())
				events.on(trigger, function(_: any)
					listener()
				end)
			end
			local ok, err = pcall(test)
			events.on, events.run = on, run
			dropListeners()
			Groups.clear()
			for key in table.clone(vars) do
				vars[key] = before[key]
			end
			assign(vars, before)
			assign(CacheLayer, layersBefore)
			PowerNode.maxRange = maxRange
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

	Groups.clear()
	Vars.headless = true
	local world = World.new()
	Vars.world = world
	world:beginMapLoad()
	local tiles = world:resize(w.w, w.h)
	tiles:fill()
	for i = 0, w.w * w.h - 1 do
		local tile = tiles:geti(i)
		tile:setFloor(content:block(w.floors[w.floor[i + 1] + 1]))
		if w.overlay ~= nil then
			tile:setOverlay(content:block(w.overlays[w.overlay[i + 1] + 1]))
		end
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
	Vars.world:endMapLoad()
end

return pathworlds
