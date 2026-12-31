--!strict
-- Rodustry: original file (GPL-3.0).
-- With BlockRenderer.later the trees of a world have only what is near the camera (Waiting). Beside a renderer that has all of it from the
-- start, as upstream's, it finds the same in each frame, wherever the camera goes and whatever changes in what waits and in what doesn't.
--
-- And what processBlocks keeps of the squares that are in sight (partOf) is what it would be if each block were asked, in the same order.
local assert = require("../../assert")
local BlockIndexer = require("../../../src/core/ai/BlockIndexer")
local BlockRenderer: any = require("../../../src/core/graphics/BlockRenderer")
local Core: any = require("../../../src/core/arc/Core")
local Draw: any = require("../../../src/core/arc/graphics/g2d/Draw")
local GameState: any = require("../../../src/core/core/GameState")
local Groups: any = require("../../../src/core/gen/Groups")
local PowerNode: any = require("../../../src/core/world/blocks/power/PowerNode")
local Rand = require("../../../src/core/arc/math/Rand")
local Rect = require("../../../src/core/arc/math/geom/Rect")
local Seq = require("../../../src/core/arc/struct/Seq")
local Sprites = require("../../../src/view/Sprites")
local Team: any = require("../../../src/core/game/Team")
local Vars: any = require("../../../src/core/Vars")
local World = require("../../../src/core/core/World")
local drawn = require("../../drawn")
local keep = require("../../keep")
local listeners = require("../../../tools/listeners")

local WIDTH, HEIGHT = 200, 150
-- Blocks of all sizes and reaches, cached or not, lit or not, and what no team has.
local BLOCKS = {
	"copper-wall",
	"copper-wall-large",
	"conveyor",
	"conduit",
	"mechanical-drill",
	"silicon-smelter",
	"battery",
	"power-node",
	"illuminator",
	"surge-tower",
	"phase-conveyor",
	"parallax",
	"force-projector",
	"impact-reactor",
	"boulder",
	"stone-wall",
}
local FLOORS = { "stone", "sand-floor", "hotrock", "magmarock", "slag", "deep-water" }

local function find(name: string): any
	return Vars.content:block(name)
end

-- Whether a world loaded now would have a light for the tile. Upstream's tree of floors keeps those that lost their light, or got a building
-- on them, until the next load: only a building's center tile is told of, and removeFloorIndex asks about the new floor. What waited comes
-- without those.
local function lit(blocks: any, tile: any): boolean
	return blocks:indexFloor(tile) or blocks:indexOverlay(tile) or (blocks:indexBlock(tile) and tile:block().emitLight)
end

-- What a frame has of the trees, and how often, whatever order it came in.
local function found(blocks: any): { [string]: number }
	local out: { [string]: number } = {}
	local function add(line: string)
		out[line] = (out[line] or 0) + 1
	end
	local function note(name: string, tile: any)
		add(`{name} {tile.x} {tile.y} {tile:block().name}`)
	end
	for _, tile in blocks.tileview do
		note("tile", tile)
	end
	for _, tile in blocks.lightview do
		if lit(blocks, tile) then
			note("light", tile)
		end
	end
	for _, build in blocks.tileExtraCachedView do
		note("cached", build.tile)
	end
	for _, build in blocks.tileWithConsumerView do
		note("consumer", build.tile)
	end
	blocks.chunksToDraw:each(function(at: number)
		add(`chunk {at}`)
	end)
	return out
end

-- Returns how much was found. A light may be upstream's twice, if its floor lost it and has one again.
local function compare(got: { [string]: number }, want: { [string]: number }, where: string): number
	local count = 0
	for line, times in want do
		local is = got[line] or 0
		local light = string.sub(line, 1, 5) == "light"
		assert.truthy(
			is == times or (light and is >= 1 and is < times),
			`{where}: {line} is there {is} times, not {times}`
		)
		count += 1
	end
	for line in got do
		assert.truthy(want[line] ~= nil, `{where}: {line} isn't upstream's`)
	end
	return count
end

-- What upstream's processBlocks finds, each block asked, in its order: the tiles drawn, the lights, those that are cached, consumers and chunks.
local function asked(blocks: any): { { any } }
	local bounds = Core.camera:bounds(Rect.new()):grow(16)
	local tiles, lights, extras, consumers, chunks = {}, {}, {}, {}, {}
	local links, shone, known = {}, {}, {}
	local function light(tile: any)
		table.insert(lights, tile)
	end
	blocks.floorTree:intersect(bounds, light)
	blocks.overlayTree:intersect(bounds, light)
	blocks.blockLightTree:intersect(bounds, function(tile: any)
		if tile:block().emitLight and (tile.build == nil or not shone[tile.build]) then
			if tile.build ~= nil then
				shone[tile.build] = true
			end
			light(tile)
		end
	end)
	local out = Seq.new()
	blocks.blockTree:intersect(bounds, function(tile: any)
		local build, block = tile.build, tile:block()
		if block.drawCached then
			local at = tile.x // 30 * 65536 + tile.y // 30
			if not known[at] then
				known[at] = true
				table.insert(chunks, at)
			end
		end
		if build ~= nil and block.hasConsumers and build.team == Vars.player.team then
			table.insert(consumers, build)
		end
		if not block.drawDynamic then
			if build ~= nil then
				table.insert(extras, build)
			end
			return
		end
		if build == nil or not links[build] then
			if build ~= nil then
				links[build] = true
			end
			table.insert(tiles, tile)
		end
		if build ~= nil and build.power ~= nil and build.power.links.size > 0 then
			for _, other in build:getPowerConnections(out) do
				if PowerNode.instanceOf(other.block) and not links[other] then
					links[other] = true
					table.insert(tiles, other.tile)
				end
			end
		end
	end)
	return { tiles, lights, extras, consumers, chunks }
end

-- Has the renderer look at what is in sight, whether the camera moved or not, and compares. Returns how many there are.
local function look(blocks: any, where: string): number
	blocks.lastCamX = -99
	blocks:processBlocks()
	local chunks = {}
	blocks.chunksToDraw:each(function(at: number)
		table.insert(chunks, bit32.rshift(at, 16) * 65536 + bit32.band(at, 0xffff))
	end)
	local count = 0
	local got =
		{ blocks.tileview, blocks.lightview, blocks.tileExtraCachedView, blocks.tileWithConsumerView, chunks } :: { any }
	for n, want in asked(blocks) do
		local list = if n == 5 then got[n] else got[n].items
		assert.equal(if n == 5 then #list else got[n].size, #want, `{where}, list {n}`)
		for i, one in want do
			assert.truthy(rawequal(list[i], one), `{where}, list {n}, {i}`)
		end
		count += #want
	end
	return count
end

-- What a chunk's list of cached blocks draws.
local function chunk(blocks: any, x: number, y: number): string
	blocks:cacheChunk(0, x, y)
	local cache = blocks.cacheChunks[x + 1][y + 1].caches[1]
	local out = {}
	for i = 0, cache.list.count - 1 do
		table.insert(out, `{cache.list:source(i).name} {table.concat({ cache.list:corner(i, 0) }, " ")}`)
	end
	table.sort(out)
	return table.concat(out, "\n")
end

local function scene(seed: number, run: (later: any, whole: any, rand: any, put: () -> ()) -> ())
	Vars.init()
	Vars.headless = true
	Vars.content:createBaseContent()
	Vars.content:init()
	Vars.state = GameState.new()
	local list = drawn.setupRenderer()
	Core.atlas = Sprites.atlas()
	local scl = Draw.sclField
	Draw.sclField = 1 / Core.atlas:find("scale_marker").width
	for _, name in BLOCKS do
		find(name):loadIcon()
		find(name):load()
	end
	local later: any, whole: any
	local _, registered = listeners.capture(function()
		Vars.indexer = BlockIndexer.new()
		Vars.world = World.new()
		later, whole = BlockRenderer.new(), BlockRenderer.new()
	end)
	-- What a tile tells the one it tells the other.
	for _, name in { "removeFloorIndex", "addFloorIndex", "removeOverlayIndex", "addOverlayIndex" } do
		local method = BlockRenderer[name]
		whole[name] = function(self: any, tile: any)
			method(self, tile)
			method(later, tile)
		end
	end
	local function nothing() end
	Vars.renderer.blocks = whole
	Vars.renderer.minimap = { updateAll = nothing, update = nothing, updatePixel = nothing }
	Vars.player = { team = Team.sharded }

	local rand = Rand.new(seed)
	local ok, err = xpcall(function()
		local tiles = Vars.world:resize(WIDTH, HEIGHT)
		Vars.world:beginMapLoad()
		tiles:fill()
		for _, tile in tiles do
			tile:setFloor(find(FLOORS[(tile.x // 9 + tile.y // 7) % #FLOORS + 1]):asFloor())
		end
		local function put()
			local tile = tiles:get(rand:randomInt(4, WIDTH - 5), rand:randomInt(4, HEIGHT - 5))
			local block = find(BLOCKS[rand:randomInt(#BLOCKS - 1) + 1])
			if block:hasBuilding() then
				tile:setBlock(block, Team.sharded, rand:randomInt(3))
			else
				tile:setBlock(block)
			end
		end
		for _ = 1, 5000 do
			put()
		end
		Vars.world:endMapLoad()
		listeners.add(registered)
		Vars.headless = false
		list:begin()
		Draw.reset()
		Draw.z(0)
		Core.camera:resize(320, 200)
		whole:reload()
		BlockRenderer.later = true
		later:reload()
		run(later, whole, rand, put)
		list:finish()
	end, debug.traceback)
	BlockRenderer.later = false
	listeners.remove(registered)
	Groups.clear()
	Draw.sclField = scl
	drawn.teardownRenderer()
	assert.equal(ok, true, tostring(err))
end

return keep({ Core, Vars }, {
	["what waits is there as soon as the camera could see it"] = function()
		scene(1, function(later, whole, rand, put)
			local all = later.waiting.count
			assert.truthy(all > 300, `{all} squares`)
			local camera, tiles = Core.camera, Vars.world.tiles
			local seen, jumps, ahead = 0, 0, 0
			local x, y = 400, 400
			for frame = 1, 400 do
				if frame % 40 == 0 then
					-- To anywhere, off the map too.
					x, y = rand:randomInt(-100, WIDTH * 8 + 100), rand:randomInt(-100, HEIGHT * 8 + 100)
					jumps += 1
				else
					x += 5
					y += 3
				end
				camera.position:set(x, y)
				camera:update()
				if frame % 3 == 0 then
					put()
				elseif frame % 7 == 0 then
					local tile = tiles:get(rand:randomInt(WIDTH - 1), rand:randomInt(HEIGHT - 1))
					tile:setBlock(find("air"))
				elseif frame % 11 == 0 then
					local tile = tiles:get(rand:randomInt(WIDTH - 1), rand:randomInt(HEIGHT - 1))
					tile:setFloor(find(FLOORS[rand:randomInt(#FLOORS - 1) + 1]):asFloor())
				end
				local before = later.waiting.count
				local moved = later.lastCamX ~= x // 8 or later.lastCamY ~= y // 8
				later:processBlocks()
				whole:processBlocks()
				if not moved and later.waiting.count < before then
					ahead += 1
				end
				seen += compare(found(later), found(whole), `frame {frame}`)
			end
			assert.truthy(seen > 50000 and jumps == 10, `{seen} found`)
			assert.truthy(ahead > 5, `{ahead} squares came while the camera stood`)
			assert.truthy(later.waiting.count > 0 and later.waiting.count < all, "some still wait")
			for cx = 0, 6 do
				for cy = 0, 4 do
					assert.equal(chunk(later, cx, cy), chunk(whole, cx, cy), `chunk {cx}, {cy}`)
				end
			end
			-- With all of it in sight, nothing waits, and each is there as often as in the other.
			camera:resize(WIDTH * 8, HEIGHT * 8)
			camera.position:set(WIDTH * 4, HEIGHT * 4)
			camera:update()
			later:processBlocks()
			whole:processBlocks()
			compare(found(later), found(whole), "all")
			assert.equal(later.waiting.count, 0)
			for _, name in { "blockTree", "blockCachedTree", "blockLightTree", "overlayTree" } do
				assert.equal(later[name].totalObjects, whole[name].totalObjects, name)
			end
			assert.truthy(later.floorTree.totalObjects <= whole.floorTree.totalObjects, "the floors")
		end)
	end,

	["what is kept of the squares in sight is what each block would say, in the same order"] = function()
		scene(4, function(_, whole, rand, put)
			local camera, tiles = Core.camera, Vars.world.tiles
			local nodes = {}
			local function link()
				-- Power nodes near each other, which may be on either side of the view's edge.
				table.clear(nodes)
				for _, tile in tiles do
					if tile.build ~= nil and tile.build.power ~= nil and tile:isCenter() then
						table.insert(nodes, tile.build)
					end
				end
				local a, b = nodes[rand:randomInt(#nodes - 1) + 1], nodes[rand:randomInt(#nodes - 1) + 1]
				if a ~= b then
					a.power.links:addUnique(b:pos())
					b.power.links:addUnique(a:pos())
				end
			end
			for _ = 1, 150 do
				link()
			end
			local seen, linked = 0, 0
			for frame = 1, 300 do
				local half = 60 + 50 * math.sin(frame / 6)
				camera:resize(half * 16, half * 10)
				camera.position:set(800 + 500 * math.sin(frame / 40), 600 + 300 * math.cos(frame / 30))
				camera:update()
				for _ = 1, rand:randomInt(3) do
					local tile = tiles:get(rand:randomInt(WIDTH - 1), rand:randomInt(HEIGHT - 1))
					local what = rand:randomInt(4)
					if what <= 1 then
						put()
					elseif what == 2 then
						tile:setBlock(find("air"))
					elseif what == 3 then
						tile:setFloor(find(FLOORS[rand:randomInt(#FLOORS - 1) + 1]):asFloor())
					elseif tile.build ~= nil then
						-- Nobody is told.
						tile.build.team = if tile.build.team == Team.sharded then Team.crux else Team.sharded
					end
				end
				if frame % 20 == 0 then
					link()
				end
				seen += look(whole, `frame {frame}`)
				for i = 1, whole.tileview.size do
					local build = whole.tileview.items[i].build
					linked += if build ~= nil and build.power ~= nil and build.power.links.size > 0 then 1 else 0
				end
			end
			assert.truthy(seen > 300000 and linked > 5000, `{seen} found, {linked} of them linked`)
		end)
	end,

	["as the camera moves, few of the blocks in sight are asked again"] = function()
		scene(5, function(_, whole)
			local camera = Core.camera
			local class = getmetatable(Vars.world.tiles:get(0, 0) :: any)
			local block, calls = class.block, 0
			-- How often a block is asked for with what is kept, and without.
			local function process(half: number): (number, number)
				camera:resize(half * 16, half * 10)
				camera.position:set(800, 600)
				camera:update()
				whole.lastCamX, calls = -99, 0
				whole:processBlocks()
				local kept = calls
				calls = 0
				asked(whole)
				return kept, calls
			end
			function class.block(self: any): any
				calls += 1
				return block(self)
			end
			local ok, why = pcall(function()
				process(100)
				local all, before = 0, 0
				for half = 40, 90, 2 do
					local count, each = process(half)
					all += count
					before += each
				end
				assert.truthy(before > 20000 and all < before * 0.5, `{all} times, and {before} if each is asked`)
			end)
			class.block = block
			assert.equal({ ok, why }, { true } :: any)
		end)
	end,

	["without BlockRenderer.later nothing waits"] = function()
		scene(2, function(_, whole)
			assert.equal(whole.waiting.count, 0)
			assert.truthy(whole.blockTree.totalObjects > 1000)
		end)
	end,

	["a place that is made ready comes in pieces, and then a frame there has nothing left to get"] = function()
		scene(3, function(later, whole)
			local camera, blockRenderer = Core.camera, BlockRenderer
			camera.position:set(1200, 800)
			camera:update()
			local all, pieces, most = later.waiting.count, 0, 0
			local cached, chunks, cacheChunk = 0, {}, blockRenderer.cacheChunk
			function blockRenderer.cacheChunk(self: any, i: number, x: number, y: number)
				cached += 1
				chunks[`{x} {y}`] = true
				return cacheChunk(self, i, x, y)
			end
			local ok, why = pcall(function()
				local before = all
				while later:cacheAhead() do
					pieces += 1
					if next(chunks) == nil then
						most = math.max(most, before - later.waiting.count)
					else
						-- A chunk's list has the squares at its sides too.
						local count = 0
						for _ in chunks do
							count += 1
						end
						assert.equal(count, 1, "one chunk in a piece")
						table.clear(chunks)
					end
					before = later.waiting.count
				end
				assert.truthy(pieces > 5 and most <= 8, `{pieces} pieces of {most} squares at most`)
				assert.truthy(before < all and before > 0, `{before} of {all} still wait`)
				assert.truthy(cached > 0, "none has cached blocks")
				cached = 0
				later:processBlocks()
				-- Each frame gets one square of what is farther off.
				assert.equal({ later.waiting.count, cached }, { before - 1, 0 })
				whole:processBlocks()
				compare(found(later), found(whole), "made ahead")
			end)
			blockRenderer.cacheChunk = cacheChunk
			assert.equal({ ok, why }, { true } :: any)
		end)
	end,
})
