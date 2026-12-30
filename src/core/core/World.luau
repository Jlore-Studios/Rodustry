--!strict
--!native
-- Rodustry: derived from Mindustry core/src/mindustry/core/World.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-12. Changes: the inner contexts are tables of functions; a host may rest at each row of a map; a load finds a building's neighbors once.

-- The world grid and the queries over it.
--
-- Where the port differs from Java:
-- - A Java byte[] is a buffer: addDarkness works over two Luau buffers, read and written a byte at a time.
-- - Java's Math.round(float) in toTile rounds half up; a local rounds as Java's does.
-- - The inner Context is the context field's table of closures over the world, whose end() is finish(), and so is a
--   FilterContext, which filterContext(map) makes, with applyFilters() too. What extends it (FileMapGenerator) sets
--   functions of its own on it.
local Neighbors = require("../entities/Neighbors")
local Num = require("../java/Num")
local Angles = require("../arc/math/Angles")
local Events = require("../arc/Events")
local EventType = require("../game/EventType")
local Groups = require("../gen/Groups")
local Idle = require("../entities/Idle")
local Log = require("../arc/util/Log")
local MapException = require("../maps/MapException")
local Mathf = require("../arc/math/Mathf")
local Noise = require("../arc/util/noise/Noise")
local ObjectMap = require("../arc/struct/ObjectMap")
local ObjectSet = require("../arc/struct/ObjectSet")
local Point2 = require("../arc/math/geom/Point2")
local Rect = require("../arc/math/geom/Rect")
local Rules = require("../game/Rules")
local Structs = require("../arc/util/Structs")
local Threads = require("../arc/util/Threads")
local Throwable = require("../java/Throwable")
local Tile = require("../world/Tile")
local Tiles = require("../world/Tiles")
local Tmp = require("../arc/util/Tmp")
local WorldContext = require("../world/WorldContext")

-- Num.f32, here so that the compiler puts it in place of each call.
local function f32(x: number): number
	return vector.create(x, 0).x
end

local World = {}
World.__index = World

type Fields = {
	context: any,
	tiles: any,
	-- The number of times tiles have changed in this session. Used for blocks that need to poll world state, but
	-- not frequently.
	tileChanges: number,
	floorChanges: number,
	generating: boolean,
	invalidMap: boolean,
	customMapLoaders: any,
}

export type World = typeof(setmetatable({} :: Fields, World))

-- Vars, on first use: requiring it at load would run before the game state exists.
local varsModule: any = nil
local function vars(): any
	if varsModule == nil then
		varsModule = (require :: any)("../Vars")
	end
	return varsModule
end

local function tilesize(): number
	return vars().tilesize
end

local function darkRadius(): number
	return vars().darkRadius
end

-- Java's Math.round(float): the closest int, ties rounding up. Used for world-to-tile coordinates.
local function roundFloat(value: number): number
	return Num.toInt(math.floor(f32(value) + 0.5))
end

-- Blocks.air, or the content loader's air where the holder isn't wired (createBaseContent doesn't wire holders).
local blocksModule: any = nil
local function air(): any
	if blocksModule == nil then
		blocksModule = (require :: any)("../content/Blocks")
	end
	local Blocks = blocksModule
	if Blocks.air ~= nil then
		return Blocks.air
	end
	local content = vars().content
	if content == nil then
		return nil
	end
	return content:block("air")
end

-- The inner Context (and FilterContext's base), as a table of closures over the world.
local function checkIndex(index: number, tiles: any)
	local length = tiles.width * tiles.height
	if index < 0 or index >= length then
		error(`ArrayIndexOutOfBoundsException: Index {index} out of bounds for length {length}`, 0)
	end
end

local function makeContext(world: World, sector: any): any
	return {
		tile = function(index: number): any
			local tile = world.tiles:geti(index)
			if tile == nil then
				checkIndex(index, world.tiles)
			end
			return tile
		end,
		resize = function(width: number, height: number)
			world:resize(width, height)
		end,
		create = function(x: number, y: number, floorID: number, overlayID: number, wallID: number): any
			local tile = Tile.new(x, y, floorID, overlayID, wallID)
			checkIndex(y * world.tiles.width + x, world.tiles)
			world.tiles:set(x, y, tile)
			return tile
		end,
		-- Upstream's contexts have neither of these: create() and setBlock() for a run of tiles in the map's order. A context
		-- can be without them.
		createRun = function(from: number, count: number, floorID: number, overlayID: number)
			local tiles = world.tiles
			-- A run past the map's end fails there, with the tiles before it made.
			local fits = math.min(count, tiles.width * tiles.height - from)
			if not Tile.newRun(tiles.array, tiles.width, from, fits, floorID, overlayID, 0) then
				for i = from, from + fits - 1 do
					tiles:seti(i, Tile.new(i % tiles.width, i // tiles.width, floorID, overlayID, 0))
				end
			end
			checkIndex(from + count - 1, tiles)
		end,
		setRun = function(from: number, count: number, block: any)
			local tiles = world.tiles
			Tile.setRun(tiles.array, from, math.min(count, tiles.width * tiles.height - from), block)
			checkIndex(from + count - 1, tiles)
		end,
		isGenerating = function(): boolean
			return world:isGenerating()
		end,
		begin = function()
			world:beginMapLoad()
		end,
		finish = function()
			world:endMapLoad()
		end,
		getSector = function(): any
			return sector
		end,
		isMap = WorldContext.isMap,
		onReadBuilding = WorldContext.onReadBuilding,
		onReadTileData = WorldContext.onReadTileData,
	}
end

function World.new(): World
	local self = setmetatable(
		{
			context = nil,
			tiles = Tiles.new(0, 0),
			tileChanges = 1,
			floorChanges = 1,
			generating = false,
			-- Not upstream's: a number of its own while endMapLoad goes over the buildings, and 0 otherwise. No floor or ore
			-- changes then, so a building that looks at its own needs to do it once.
			invalidMap = false,
			customMapLoaders = ObjectMap.new(),
		} :: Fields,
		World
	)

	self.context = makeContext(self, nil)

	Events.on(EventType.TileChangeEvent, function()
		self.tileChanges += 1
	end)
	Events.on(EventType.TileFloorChangeEvent, function()
		self.floorChanges += 1
	end)

	Events.on(EventType.WorldLoadEvent, function()
		self.tileChanges = -1
		self.floorChanges = -1

		-- make each building check if it can update in the given map area
		for _, build in Groups.build do
			build:checkAllowUpdate()
		end
	end)
	return self
end

-- Adds a custom handler function for loading a custom map - usually a generated one.
function World.addMapLoader(self: World, map: any, loader: () -> ())
	self.customMapLoaders:put(map, loader)
end

function World.isInvalidMap(self: World): boolean
	return self.invalidMap
end

function World.solid(self: World, x: number, y: number): boolean
	local tile = self:tile(x, y)
	return tile == nil or tile:solid()
end

function World.passable(self: World, x: number, y: number): boolean
	local tile = self:tile(x, y)
	return tile ~= nil and tile:passable()
end

function World.wallSolid(self: World, x: number, y: number): boolean
	local tile = self:tile(x, y)
	return tile == nil or tile:block().solid
end

function World.wallSolidFull(self: World, x: number, y: number): boolean
	local tile = self:tile(x, y)
	return tile == nil or (tile:block().solid and tile:block().fillsTile)
end

function World.isAccessible(self: World, x: number, y: number): boolean
	return not self:wallSolid(x, y - 1)
		or not self:wallSolid(x, y + 1)
		or not self:wallSolid(x - 1, y)
		or not self:wallSolid(x + 1, y)
end

function World.width(self: World): number
	return self.tiles.width
end

function World.height(self: World): number
	return self.tiles.height
end

function World.unitWidth(self: World): number
	return self:width() * tilesize()
end

function World.unitHeight(self: World): number
	return self:height() * tilesize()
end

function World.floor(self: World, x: number, y: number): any
	local tile = self:tile(x, y)
	if tile ~= nil then
		return tile:floor()
	end
	return air():asFloor()
end

function World.floorWorld(self: World, x: number, y: number): any
	local tile = self:tileWorld(x, y)
	if tile ~= nil then
		return tile:floor()
	end
	return air():asFloor()
end

-- tile(x, y) reads the grid; tile(pos) unpacks a packed position first.
function World.tile(self: World, a: any, b: number?): any
	if b ~= nil then
		return self.tiles:get(a, b)
	end
	return self:tile(Point2.x(a), Point2.y(a))
end

function World.tileBuilding(self: World, x: number, y: number): any
	local tile = self.tiles:get(x, y)
	if tile == nil then
		return nil
	end
	if tile.build ~= nil then
		return tile.build.tile
	end
	return tile
end

-- build(x, y) reads the grid; build(pos) unpacks a packed position first.
function World.build(self: World, a: any, b: number?): any
	local tile = if b ~= nil then self.tiles:get(a, b) else self:tile(a)
	if tile == nil then
		return nil
	end
	return tile.build
end

function World.rawTile(self: World, x: number, y: number): any
	return self.tiles:getn(x, y)
end

function World.tileWorld(self: World, x: number, y: number): any
	return self:tile(roundFloat(x / tilesize()), roundFloat(y / tilesize()))
end

-- buildWorld(x, y) reads the grid; buildWorld(position) reads the position's world coordinates first.
function World.buildWorld(self: World, a: any, b: number?): any
	if type(a) == "table" then
		return self:buildWorld(a:getX(), a:getY())
	end
	return self:build(roundFloat(a / tilesize()), roundFloat(b :: number / tilesize()))
end

-- Convert from world to logic tile coordinates. Whole numbers are at centers of tiles.
function World.conv(coord: number): number
	return coord / tilesize()
end

-- Convert from tile to world coordinates.
function World.unconv(coord: number): number
	return coord * tilesize()
end

function World.toTile(coord: number): number
	return roundFloat(coord / tilesize())
end

function World.packArray(self: World, x: number, y: number): number
	return x + y * self.tiles.width
end

function World.clearBuildings(self: World): ()
	for _, tile in self.tiles do
		if tile ~= nil and tile.build ~= nil then
			tile.build:remove()
		end
	end
end

-- Resizes the tile array to the specified size and returns the resulting tile array. Only use for loading saves!
function World.resize(self: World, width: number, height: number): any
	self:clearBuildings()

	if self.tiles.width ~= width or self.tiles.height ~= height then
		self.tiles = Tiles.new(width, height)
	end

	return self.tiles
end

-- Call to signify the beginning of map loading. TileEvents will not be fired until endMapLoad().
function World.beginMapLoad(self: World)
	self.generating = true
	-- Whoever makes a map tells nobody of its tiles, and may take this one's.
	self.tiles.kept = nil
	-- In case the last one failed.
	Idle.making(false)
	Events.fire(EventType.WorldLoadBeginEvent.new())
end

-- Call to signify the end of map loading. Updates tile proximities and sets up physics for the world. A
-- WorldLoadEvent will be fired.
function World.endMapLoad(self: World)
	Events.fire(EventType.WorldLoadEndEvent.new())

	local LegacyBlock = (require :: any)("../world/blocks/legacy/LegacyBlock")
	-- Which blocks are legacy ones, asked once each: most tiles are one of a few.
	local legacy: { [any]: boolean } = {}
	-- The buildings whose neighbors are known, and who has to hear of each again: a building is met at each of its tiles.
	local known: { [any]: { any } | false } = {}
	Idle.making(true)
	for _, tile in self.tiles do
		if tile.x == 0 then
			Threads.rest()
		end
		-- remove legacy blocks; they need to stop existing
		local block = tile:block()
		local isLegacy = legacy[block]
		if isLegacy == nil then
			isLegacy = LegacyBlock.instanceOf(block)
			legacy[block] = isLegacy
		end
		if isLegacy then
			tile:block():removeSelf(tile)
			table.clear(known)
			continue
		end

		local build = tile.build
		if build ~= nil then
			local rest = known[build]
			if rest == nil then
				build:updateProximity()
				known[build] = Neighbors.rest(build) or false
			elseif rest then
				build:repeatProximity(rest)
			end
		end
	end

	Idle.making(false)
	Threads.rest()
	self:addDarkness(self.tiles)

	local bounds = vars().finalWorldBounds
	Groups.resize(
		-bounds,
		-bounds,
		self.tiles.width * tilesize() + bounds * 2,
		self.tiles.height * tilesize() + bounds * 2
	)

	self.generating = false
	Threads.rest()
	Events.fire(EventType.WorldLoadEvent.new())
end

function World.getQuadBounds(self: World, input: any): any
	local bounds = vars().finalWorldBounds
	return input:set(-bounds, -bounds, self:width() * tilesize() + bounds * 2, self:height() * tilesize() + bounds * 2)
end

function World.setGenerating(self: World, gen: boolean)
	self.generating = gen
end

function World.isGenerating(self: World): boolean
	return self.generating
end

function World.loadGenerator(self: World, width: number, height: number, generator: (any) -> ())
	self:beginMapLoad()

	self:resize(width, height)
	generator(self.tiles)

	self:endMapLoad()
end

local function setSectorRules(self: World, sector: any, saveInfo: boolean)
	local Vars = vars()
	local state = Vars.state
	local preset, planet = sector.preset, sector.planet
	local Map = (require :: any)("../maps/Map")
	local StringMap = (require :: any)("../arc/struct/StringMap")
	state.map = Map.new(
		StringMap.of(
			"name",
			if preset == nil then `{planet.localizedName}; Sector {sector.id}` else preset.localizedName
		)
	)
	state.rules.sector = sector

	planet.generator:addWeather(sector, state.rules)

	local content = ObjectSet.new()

	-- resources can be outside area
	local border = state.rules.limitMapArea
	state.rules.limitMapArea = false

	local counted: { [number]: boolean } = {}
	for _, tile in self.tiles do
		if tile.x == 0 then
			Threads.rest()
		end
		-- A map has few different tiles, and one like another that counted adds nothing. This is all of a tile that counts
		-- below, so its darkness is asked for the first of a kind that is light enough.
		local kind = tile:floor().id + tile:overlay().id * 65536 + tile:block().id * 4294967296
		if counted[kind] or self:getDarkness(tile.x, tile.y) >= 3 then
			continue
		end
		counted[kind] = true

		local static = tile:block():isStatic()
		local liquid = tile:floor().liquidDrop
		if tile:floor().itemDrop ~= nil and not static then
			content:add(tile:floor().itemDrop)
		end
		if tile:overlay().itemDrop ~= nil and not static then
			content:add(tile:overlay().itemDrop)
		end
		if tile:wallDrop() ~= nil then
			content:add(tile:wallDrop())
		end
		if liquid ~= nil and not static then
			content:add(liquid)
		end
	end
	state.rules.limitMapArea = border

	state.rules.cloudColor = planet.landCloudColor
	state.rules.env = planet.defaultEnv
	state.rules.planet = planet
	planet:applyRules(state.rules, not saveInfo)
	sector.info.resources = content:toSeq()
	sector.info.resources:sort(Structs.comps(
		Structs.comparingInt(function(c: any): number
			return c:getContentType().ordinal
		end),
		Structs.comparingInt(function(c: any): number
			return c.id
		end)
	))

	if saveInfo then
		sector:saveInfo()
	end
end

function World.loadSector(self: World, sector: any, params: any?)
	local with = params or (require :: any)("../world/WorldParams").new()
	setSectorRules(self, sector, with.saveInfo)

	local size = sector:getSize()
	self:loadGenerator(size, size, function(tiles: any)
		if sector.preset ~= nil then
			sector.preset.generator:generate(tiles, with)
			sector.preset.rules(vars().state.rules) -- apply extra rules
		elseif sector.planet.generator ~= nil then
			sector.planet.generator:generateTilesSector(tiles, sector, with)
		else
			error(
				`RuntimeException: Sector {sector.id} on planet {sector.planet.name} has no generator or preset defined. `
					.. "Provide a planet generator or preset map.",
				0
			)
		end
		-- just in case
		vars().state.rules.sector = sector
	end)

	-- a preset's map makes a new state as it loads
	local state = vars().state

	if with.saveInfo and state.rules.waves then
		sector.info.waves = state.rules.waves
	end

	-- postgenerate for bases
	if sector.preset == nil and sector.planet.generator ~= nil then
		sector.planet.generator:postGenerate(self.tiles)
	end

	-- reset rules
	setSectorRules(self, sector, with.saveInfo)

	local core = state.rules.defaultTeam:core()
	if core ~= nil then
		sector.info.spawnPosition = core:pos()
	end
end

-- World context that applies filters after generation end.
function World.filterContext(self: World, map: any): any
	local context = makeContext(self, nil)
	local finish = context.finish

	function context.applyFilters()
		local filters = map:filters()

		if not filters:isEmpty() then
			-- input for filter queries
			local GenerateFilter = (require :: any)("../maps/filters/GenerateFilter")
			local input = GenerateFilter.GenerateInput.new()

			input:begin(self:width(), self:height(), function(x: number, y: number): any
				return self.tiles:getn(x, y)
			end)
			GenerateFilter.applyAll(filters, self.tiles, input)
		end
	end

	function context.finish()
		context.applyFilters()

		finish()
	end

	function context.isMap(): boolean
		return true
	end

	return context
end

local function hasCore(data: any): boolean
	return data:hasCore()
end

function World.loadMap(self: World, map: any, checkRules: any?)
	local Core = (require :: any)("../arc/Core")
	local GameState = (require :: any)("./GameState")
	local Vars = vars()
	local rules: any = if checkRules == nil then Rules.new() else checkRules

	local function toMenu()
		Core.app:post(function()
			Vars.state:set(GameState.State.menu)
		end)
	end

	-- load using custom loader if possible
	if self.customMapLoaders:containsKey(map) then
		self.customMapLoaders:get(map)()
		return
	end

	local ok, err = pcall(function()
		(require :: any)("../io/SaveIO").load(map.file, self:filterContext(map))
	end)
	if not ok then
		Log.errThrowable(Throwable.of(err))
		if not Vars.headless then
			Vars.ui:showErrorMessage("@map.invalid")
			toMenu()
			self.invalidMap = true
		end
		self.generating = false
		return
	end

	local state = Vars.state
	state.map = map

	self.invalidMap = false

	if not Vars.headless then
		if state.teams:cores(rules.defaultTeam).size == 0 and not rules.pvp then
			self.invalidMap = true
			Vars.ui:showErrorMessage(Core.bundle:format("map.nospawn", { rules.defaultTeam:coloredName() }))
		elseif rules.pvp then -- pvp maps need two cores to be valid
			if state.teams:getActive():count(hasCore) < 2 then
				self.invalidMap = true
				Vars.ui:showErrorMessage("@map.nospawn.pvp")
			end
		elseif rules.attackMode then -- attack maps need two cores to be valid
			self.invalidMap = state.rules.waveTeam:data():noCores()
			if self.invalidMap then
				Vars.ui:showErrorMessage(Core.bundle:format("map.nospawn.attack", { rules.waveTeam:coloredName() }))
			end
		end
	else
		self.invalidMap = not state.teams:getActive():containsBoolf(hasCore)

		if self.invalidMap then
			error(MapException.new(map, "Map has no cores!"), 0)
		end
	end

	if self.invalidMap then
		toMenu()
	end
end

-- Of a tile that isn't darkened.
local NONE = 255

-- Upstream asks each tile up to four times whether it's darkened, and each of its neighbors through the tiles. Here it is
-- asked once, for nothing in here changes the answer, and a tile without darkness is done at once: it can't get less.
function World.addDarkness(_self: World, tiles: any)
	local radius = darkRadius()
	local width, height = tiles.width, tiles.height
	local n = width * height
	-- Of a darkened tile what it has in the end, which is radius unless a tile that isn't darkened is near. NONE for the others.
	local dark = buffer.create(n)
	buffer.fill(dark, 0, NONE)

	local Block = (require :: any)("../world/Block")
	-- The darkened tiles, which are all that the loops below change, and where each half row's begin in the list: a host can rest that often, for a
	-- large map's rows are long.
	local list: { number } = {}
	local halves, half = height * 2, math.ceil(width / 2)
	local starts = table.create(halves + 1, 1)
	-- Of a block that answers as Block does and without its tile: whether it is darkened. "ask" for the others.
	local always: { [any]: boolean | "ask" } = {}
	local array = tiles.array
	for h = 0, halves - 1 do
		Threads.rest()
		starts[h + 1] = #list + 1
		local row = h // 2 * width
		for idx = row + h % 2 * half, row + (if h % 2 == 0 then half else width) - 1 do
			local tile = array[idx + 1]
			local is: any
			if getmetatable(tile) == Tile then
				local block = tile.blockField
				is = always[block]
				if is == nil then
					is = if block.isDarkened ~= Block.isDarkened
						then "ask"
						elseif not block.solid then false
						elseif not block:synthetic() and block.fillsTile then true
						else "ask"
					always[block] = is
				end
			else
				is = "ask"
			end
			if is == "ask" then
				is = tile:isDarkened()
			end
			if is then
				buffer.writeu8(dark, idx, radius)
				table.insert(list, idx)
			end
		end
	end
	starts[halves + 1] = #list + 1

	-- Upstream takes one from each tile that has more than one of its four neighbors, radius times over all of them. So one with a neighbor that
	-- isn't darkened ends with 0, the ones next to those with 1, and what is radius + 1 steps in and deeper keeps radius.
	local edge: { number } = {}
	for h = 0, halves - 1 do
		Threads.rest()
		local first = h // 2 * width
		local last = first + width - 1
		for at = starts[h + 1], starts[h + 2] - 1 do
			local idx = list[at]
			if
				(idx < last and buffer.readu8(dark, idx + 1) == NONE)
				or (idx > first and buffer.readu8(dark, idx - 1) == NONE)
				or (idx + width < n and buffer.readu8(dark, idx + width) == NONE)
				or (idx >= width and buffer.readu8(dark, idx - width) == NONE)
			then
				table.insert(edge, idx)
			end
		end
	end
	for _, idx in edge do
		buffer.writeu8(dark, idx, 0)
	end
	for steps = 1, radius - 1 do
		local inner: { number } = {}
		for i, idx in edge do
			if i % 256 == 0 then
				Threads.rest()
			end
			local x = idx % width
			if x + 1 < width and buffer.readu8(dark, idx + 1) == radius then
				buffer.writeu8(dark, idx + 1, steps)
				table.insert(inner, idx + 1)
			end
			if x > 0 and buffer.readu8(dark, idx - 1) == radius then
				buffer.writeu8(dark, idx - 1, steps)
				table.insert(inner, idx - 1)
			end
			if idx + width < n and buffer.readu8(dark, idx + width) == radius then
				buffer.writeu8(dark, idx + width, steps)
				table.insert(inner, idx + width)
			end
			if idx >= width and buffer.readu8(dark, idx - width) == radius then
				buffer.writeu8(dark, idx - width, steps)
				table.insert(inner, idx - width)
			end
		end
		edge = inner
	end

	for h = 0, halves - 1 do
		Threads.rest()
		local first = h // 2 * width
		local last = first + width - 1
		for at = starts[h + 1], starts[h + 2] - 1 do
			local idx = list[at]
			local data = buffer.readu8(dark, idx)
			-- 4 is upstream's, whatever the radius is.
			if
				data == radius
				and (idx == last or buffer.readu8(dark, idx + 1) == 4)
				and (idx == first or buffer.readu8(dark, idx - 1) == 4)
				and (idx + width >= n or buffer.readu8(dark, idx + width) == 4)
				and (idx < width or buffer.readu8(dark, idx - width) == 4)
			then
				data = radius + 1
			end
			Tile.shade(array[idx + 1], data)
		end
	end
end

function World.getWallDarkness(self: World, tile: any): number
	if tile:isDarkened() then
		local radius = darkRadius()
		local minDst = radius + 1
		for cx = tile.x - radius, tile.x + radius do
			for cy = tile.y - radius, tile.y + radius do
				if self.tiles:inInt(cx, cy) and not self:rawTile(cx, cy):isDarkened() then
					minDst = math.min(minDst, math.abs(cx - tile.x) + math.abs(cy - tile.y))
				end
			end
		end

		return math.max(minDst - 1, 0)
	end
	return 0
end

function World.checkMapArea(_self: World, x: number, y: number, w: number, h: number)
	for _, team in vars().state.teams.present do
		for _, build in team.buildings do
			-- reset map-area-based disabled blocks that were not in the previous map area
			if
				not build.enabled
				and build.block.autoResetEnabled
				and not Rect.contains(x, y, w, h, build.tile.x, build.tile.y)
			then
				Idle.changed(build)
				build.enabled = true
			end

			-- if the map area contracts, disable the block
			build:checkAllowUpdate()
		end
	end
end

-- More than the two noises below ever add: each is a mean of what four gradients of length 1 give, no further than a tile's diagonal.
local NOISE = 16

-- How far (x, y) is outside a sector's polygon in a world of this size, with upstream's noise: in getDarkness upstream. Each step is
-- rounded as Java's, but what is the same for all tiles is worked out once, and where the noise can't bring a tile outside, it is 0.
local function sectorEdge(sector: any, width: number, height: number): (x: number, y: number) -> number
	local circleBlend = 5
	-- quantized angle
	local offset = f32(sector.rect.rotation + 90)
	local radians = f32(offset * Mathf.degreesToRadians)
	local cos, sin = Mathf.cos(radians), Mathf.sin(radians)
	local middleX, middleY = Num.idiv(width, 2), Num.idiv(height, 2)
	-- polygon sides, depends on sector
	local sides = #sector.tile.corners
	local step = f32(360 / sides)
	-- raw line length to be translated
	local length = f32(sector:getSize() / 2)
	local edge = f32(length - circleBlend)
	-- By the angle that a side begins at: its beginning, its way and how long that is.
	local lines: { [number]: { number } } = {}
	return function(x: number, y: number): number
		local angle = f32(Angles.angle(x, y, middleX, middleY) + offset)
		-- prev and next angles of poly
		local prev = Mathf.round(angle, step)
		local line = lines[prev]
		if line == nil then
			local from, to = Tmp.v1:trns(prev, length), Tmp.v2:trns(f32(prev + step), length)
			local dx, dy = f32(to.x - from.x), f32(to.y - from.y)
			line = { from.x, from.y, dx, dy, f32(math.sqrt(f32(f32(dx * dx) + f32(dy * dy)))) }
			lines[prev] = line
		end
		local fromX, fromY, dx, dy = line[1], line[2], line[3], line[4]
		-- Vec2.rotate, and Intersector.distanceLinePoint
		local awayX, awayY = x - middleX, y - middleY
		local pointX = f32(f32(awayX * cos) - f32(awayY * sin))
		local pointY = f32(f32(awayX * sin) + f32(awayY * cos))
		local distance = f32(math.abs(f32(f32(f32(pointX - fromX) * dy) - f32(f32(pointY - fromY) * dx))) / line[5])
		local rawDst = f32(f32(distance / Mathf.sqrt3) - 1)
		if rawDst + NOISE < edge then
			return 0
		end

		-- noise
		rawDst = f32(rawDst + f32(Noise.noise(x, y, 11, 7) + Noise.noise(x, y, 22, 15)))

		return Num.toInt(f32(rawDst - edge))
	end
end
-- For the spec that holds it to the formula in World.java.
World.sectorEdge = sectorEdge

-- What sectorEdge gave for each tile of the sector asked for last. A sector's shape never changes, and a generator asks
-- for its tiles' darkness some eight times each.
local UNKNOWN = -2147483648
local edges: buffer? = nil
local edgesAt: ((x: number, y: number) -> number)? = nil
local edgesSector: any, edgesWidth, edgesHeight, edgesSize, edgesRotation = nil, 0, 0, 0, 0

local function edgesOf(sector: any, width: number, height: number): ((x: number, y: number) -> number, buffer)
	local known = edges
	local size, rotation = sector:getSize(), sector.rect.rotation
	if
		known == nil
		or edgesSector ~= sector
		or edgesWidth ~= width
		or edgesHeight ~= height
		or edgesSize ~= size
		or edgesRotation ~= rotation
	then
		known = buffer.create(width * height * 4)
		for at = 0, width * height - 1 do
			buffer.writei32(known :: buffer, at * 4, UNKNOWN)
		end
		edges, edgesSector, edgesWidth, edgesHeight = known, sector, width, height
		edgesSize, edgesRotation = size, rotation
		edgesAt = sectorEdge(sector, width, height)
	end
	return edgesAt :: any, known :: buffer
end

-- What a map's limits, which are its borders if rules.limitMapArea is off, and the sector's polygon make of (x, y).
-- `known` are the polygon's distances (edgesOf), or nil if it doesn't count.
local function edgeDark(
	x: number,
	y: number,
	width: number,
	height: number,
	left: number,
	bottom: number,
	right: number,
	top: number,
	border: boolean,
	edgeAt: ((x: number, y: number) -> number)?,
	known: buffer?
): number
	local dark = 0
	if border then
		local edgeBlend = 2
		local edgeDst = math.min(x - left, y - bottom, right - x, top - y)
		if edgeDst <= edgeBlend then
			dark = math.max(f32((edgeBlend - edgeDst) * f32(4 / edgeBlend)), dark)
		end
	end
	if edgeAt ~= nil and known ~= nil then
		local circleDst: number
		if x >= 0 and y >= 0 and x < width and y < height then
			local at = (x + y * width) * 4
			circleDst = buffer.readi32(known, at)
			if circleDst == UNKNOWN then
				circleDst = edgeAt(x, y)
				buffer.writei32(known, at, circleDst)
			end
		else
			circleDst = edgeAt(x, y)
		end
		if circleDst > 0 then
			dark = math.max(circleDst, dark)
		end
	end
	return dark
end

local function limits(self: World, rules: any): (number, number, number, number)
	if rules.limitMapArea then
		return rules.limitX, rules.limitY, rules.limitX + rules.limitWidth - 1, rules.limitY + rules.limitHeight - 1
	end
	return 0, 0, self.tiles.width - 1, self.tiles.height - 1
end

-- How far a tile is outside of the sector's polygon, if it makes tiles dark, and what is known of that (edgesOf).
local function polygon(self: World, state: any): (((x: number, y: number) -> number)?, buffer?)
	if not state:hasSector() then
		return nil, nil
	end
	local sector = state:getSector()
	if sector.preset ~= nil then
		return nil, nil
	end
	return edgesOf(sector, self.tiles.width, self.tiles.height)
end

-- getDarkness as a function of (x, y), but for what the tile there has itself: for a pass over many tiles, in which the
-- rules, the sector and the world's size stay as they are.
function World.edgeDarkness(self: World): (x: number, y: number) -> number
	local state = vars().state
	local width, height, border = self.tiles.width, self.tiles.height, state.rules.borderDarkness
	local left, bottom, right, top = limits(self, state.rules)
	local edgeAt, known = polygon(self, state)
	return function(x: number, y: number): number
		return edgeDark(x, y, width, height, left, bottom, right, top, border, edgeAt, known)
	end
end

-- TODO optimize; this is very slow and called too often!
function World.getDarkness(self: World, x: number, y: number): number
	local state = vars().state
	local left, bottom, right, top = limits(self, state.rules)
	local edgeAt, known = polygon(self, state)
	local width, height, border = self.tiles.width, self.tiles.height, state.rules.borderDarkness
	local dark = edgeDark(x, y, width, height, left, bottom, right, top, border, edgeAt, known)

	local tile = self:tile(x, y)
	if tile ~= nil and tile:isDarkened() then
		dark = math.max(dark, tile.data)
	end

	return dark
end

-- Whether the coordinates are inside the map's defined limit rect.
function World.isInMapArea(self: World, x: number, y: number): boolean
	local rules = vars().state.rules
	return self.tiles:inInt(x, y)
		and (
			not rules.limitMapArea
			or Rect.contains(rules.limitX, rules.limitY, rules.limitWidth, rules.limitHeight, x, y)
		)
end

function World.raycastEachWorld(x0: number, y0: number, x1: number, y1: number, cons: (number, number) -> boolean)
	World.raycastEach(World.toTile(x0), World.toTile(y0), World.toTile(x1), World.toTile(y1), cons)
end

function World.raycastEach(x1: number, y1: number, x2: number, y2: number, cons: (number, number) -> boolean)
	local x = x1
	local dx = math.abs(x2 - x)
	local sx = if x < x2 then 1 else -1
	local y = y1
	local dy = math.abs(y2 - y)
	local sy = if y < y2 then 1 else -1
	local err = dx - dy

	while true do
		if cons(x, y) then
			break
		end
		if x == x2 and y == y2 then
			break
		end

		local e2 = 2 * err
		if e2 > -dy then
			err -= dy
			x += sx
		end

		if e2 < dx then
			err += dx
			y += sy
		end
	end
end

function World.raycastEachNoDiagonalWorld(
	startX: number,
	startY: number,
	endX: number,
	endY: number,
	cons: (number, number) -> boolean
)
	World.raycastEachNoDiagonal(
		World.toTile(startX),
		World.toTile(startY),
		World.toTile(endX),
		World.toTile(endY),
		cons
	)
end

function World.raycastEachNoDiagonal(
	startX: number,
	startY: number,
	endX: number,
	endY: number,
	cons: (number, number) -> boolean
)
	local xDist = math.abs(endX - startX)
	local yDist = -math.abs(endY - startY)
	local xStep = if startX < endX then 1 else -1
	local yStep = if startY < endY then 1 else -1
	local error = xDist + yDist

	while true do
		if cons(startX, startY) or (startX == endX and startY == endY) then
			break
		end

		if 2 * error - yDist > xDist - 2 * error then
			error += yDist
			startX += xStep
		else
			error += xDist
			startY += yStep
		end
	end
end

function World.raycast(x1: number, y1: number, x2: number, y2: number, cons: (number, number) -> boolean): boolean
	local x = x1
	local dx = math.abs(x2 - x)
	local sx = if x < x2 then 1 else -1
	local y = y1
	local dy = math.abs(y2 - y)
	local sy = if y < y2 then 1 else -1
	local err = dx - dy

	while true do
		if cons(x, y) then
			return true
		end
		if x == x2 and y == y2 then
			return false
		end

		local e2 = 2 * err
		if e2 > -dy then
			err = err - dy
			x = x + sx
		end

		if e2 < dx then
			err = err + dx
			y = y + sy
		end
	end
end

function World.makeSectorContext(self: World, sector: any): any
	return makeContext(self, sector)
end

return World
