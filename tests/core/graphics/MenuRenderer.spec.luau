--!strict
-- Rodustry: original file (GPL-3.0).
-- MenuRenderer against Java's by menus.json (tools/extract/VectorsRenderers.java): ten worlds from ten seeds, on a
-- computer and on a phone, with every tile of each, what its two kept lists hold, and what four frames of it draw.
local assert = require("../../assert")
local Blocks: any = require("../../../src/core/content/Blocks")
local Core: any = require("../../../src/core/arc/Core")
local Draw: any = require("../../../src/core/arc/graphics/g2d/Draw")
local EventType: any = require("../../../src/core/game/EventType")
local Events: any = require("../../../src/core/arc/Events")
local Fill = require("../../../src/core/arc/graphics/g2d/Fill")
local GameState = require("../../../src/core/core/GameState")
local Log: any = require("../../../src/core/arc/util/Log")
local Mathf: any = require("../../../src/core/arc/math/Mathf")
local MenuRenderer = require("../../../src/core/graphics/MenuRenderer")
local Num = require("../../../src/core/java/Num")
local Rand = require("../../../src/core/arc/math/Rand")
local Sprites = require("../../../src/view/Sprites")
local Team: any = require("../../../src/core/game/Team")
local Time = require("../../../src/core/arc/util/Time")
local Vars: any = require("../../../src/core/Vars")
local World = require("../../../src/core/core/World")
local drawn = require("../../drawn")
local frames = require("../../frames")
local json = require("../../../tools/json")
local keep = require("../../keep")
local listeners = require("../../../tools/listeners")

local f32 = Num.f32

local vectors: any = json.decode(require("@lune/fs").readFile("data/upstream/vectors/menus.json"))

-- The names of a kind of block across the world, as runs of a name's number and its count, against Java's.
local function sameTiles(want: { number }, of: (any) -> any): string?
	local run, left = -1, 0
	for i, tile in Vars.world.tiles do
		if left == 0 then
			run += 2
			left = want[run + 1]
		end
		left -= 1
		local name = vectors.names[want[run] + 1]
		if of(tile).name ~= name then
			return `tile {i} ({tile.x}, {tile.y}) is {of(tile).name}, Java {name}`
		end
	end
	assert.equal({ run + 1, left }, { #want, 0 })
	return nil
end

-- What making a menu logs at the level debug.
local lines: { string } = {}

local function run(list: any, want: any, failures: { string })
	local where = `seed {want.seed}`
	local function note(what: string, failure: string?)
		if failure ~= nil then
			table.insert(failures, `{where}, {what}: {failure}`)
		end
	end

	Vars.mobile = want.mobile
	Mathf.rand = Rand.new(want.seed)
	local frame = frames.new(list)
	list:begin()
	Draw.reset()
	Draw.blend()
	Draw.z(0)
	local menu = MenuRenderer.new()
	-- How it leaves the batch.
	Fill.rect(10, 20, 30, 40)
	list:finish()
	assert.equal(Mathf.rand:nextInt(), want.next, `{where}: how many numbers it asked for`)
	frame.buffers[menu.shadows:getTexture()] = "menu"

	local tiles = Vars.world.tiles
	assert.equal({ tiles.width, tiles.height }, { want.width, want.height })
	assert.equal(Vars.world:isGenerating(), false)
	note(
		"floors",
		sameTiles(want.floors, function(tile)
			return tile:floor()
		end)
	)
	note(
		"walls",
		sameTiles(want.walls, function(tile)
			return tile:block()
		end)
	)
	note(
		"ores",
		sameTiles(want.ores, function(tile)
			return tile:overlay()
		end)
	)
	assert.equal(menu.flyerType.name, want.flyer)
	assert.equal(menu.flyers, want.flyers)

	-- The shadows: a black pixel for each wall, which the harness checks Java's to be.
	local opened: { any }, pixels: { any }, walls: { any } = {}, {}, {}
	for _, event in frames.events(frame) do
		table.insert(if event[1] == "r" and event[7] == 1 then pixels else opened, event)
	end
	local black = 0xFE000000
	for _, tile in tiles do
		if tile:block() ~= Blocks.air then
			table.insert(walls, { "p", tile.x, tile.y, black, 0 } :: { any })
		end
	end
	assert.equal(#walls, want.pixels)
	table.insert(failures, frames.difference(`{where}, opened`, opened, want.opened))
	table.insert(failures, frames.difference(`{where}, shadows`, pixels, walls))

	local kept = { menu.cacheFloor, menu.cacheWall }
	for i, cache in kept do
		assert.equal(want.lists[i].list, `menu {(want.seed - 40) // 7} {i - 1}`)
		note(`list {i}`, frames.contents(vectors.names, cache.list, want.lists[i]))
	end

	local flyer = menu.flyerType
	flyer:loadIcon()
	flyer:load()
	flyer.sample.id = 5
	for f, now in want.frames do
		Time.delta, Time.time, Time.globalTime = f32(now.delta), f32(now.time), f32(now.time)
		Core.graphics = {
			getWidth = function()
				return now.width
			end,
			getHeight = function()
				return now.height
			end,
		}
		frame.projection, frame.noted = nil, { 0, 0, 0, 0 }
		list:begin()
		Draw.reset()
		Draw.z(0)
		Draw.color(1, 0.5, 0, 0.5)
		Draw.proj():setOrtho(0, 0, 100, 50)
		menu:render()
		-- How it leaves the batch.
		Fill.rect(10, 20, 30, 40)
		list:finish()
		local events = frames.events(frame, function(source: any): { any }?
			assert.equal(source.disposed, false)
			return { "list", (table.find(kept, source) :: number) - 1 }
		end)
		table.insert(failures, frames.difference(`{where}, frame {f}`, events, now.drawn))
	end

	menu:dispose()
	assert.equal({ kept[1].disposed, kept[2].disposed }, { true, true })
end

return keep({ Core, Vars, Time, Mathf, Log }, {
	["the menu's world, its lists and its frames are Java's"] = function()
		Vars.init()
		Vars.headless = true
		Vars.content:createBaseContent()
		Vars.content:init()
		Vars.state = GameState.new()
		local list = drawn.setupRenderer()
		Core.atlas = Sprites.atlas()
		local scl = Draw.sclField
		Draw.sclField = 1 / Core.atlas:find("scale_marker").width
		Vars.world = World.new()
		-- UnitType still calls team() (#175 has it read the field), so this is both. There is no fog to ask it about.
		Vars.player = {
			team = setmetatable({}, {
				__index = Team.sharded,
				__call = function()
					return Team.sharded
				end,
			}),
		}
		for _, name in vectors.names do
			local block = Vars.content:block(name)
			if block ~= nil then
				block:loadIcon()
				block:load()
			end
		end
		local failures: { string } = {}
		-- Making a menu is no game's change of a tile.
		local changes = 0
		local _, registered = listeners.capture(function()
			for _, class in { EventType.TileChangeEvent, EventType.TilePreChangeEvent, EventType.WorldLoadEvent } do
				Events.on(class, function()
					changes += 1
				end)
			end
		end)
		listeners.add(registered)
		table.clear(lines)
		Log.level = Log.LogLevel.debug
		Log.logger = function(_level: any, text: string)
			table.insert(lines, text)
		end
		local ok, err = xpcall(function()
			for _, want in vectors.runs do
				run(list, want, failures)
			end
		end, debug.traceback)
		listeners.remove(registered)
		Draw.sclField = scl
		drawn.teardownRenderer()
		assert.equal(ok, true, tostring(err))
		assert.equal(failures, {})
		assert.equal(#lines, #vectors.runs)
		for _, line in lines do
			assert.equal(string.match(line, "^Time to generate menu: [%d%.]+$") ~= nil, true, line)
		end
		assert.equal(changes, 0)
	end,
})
