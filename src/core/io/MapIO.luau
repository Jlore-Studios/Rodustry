--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/io/MapIO.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: readPreviewContentHeader is SaveVersion.readMapper; generatePreview tells its overloads apart; a host may rest between the columns of its picture (Threads.rest).

-- Reads and writes map files.
local Blocks: any = require("../content/Blocks")
local CachedTile = require("../world/CachedTile")
local Color = require("../arc/graphics/Color")
local ColorMapper = require("../world/ColorMapper")
local CoreBlock: any = require("../world/blocks/storage/CoreBlock")
local CounterInputStream = require("../arc/util/io/CounterInputStream")
local DataInputStream = require("../java/DataInputStream")
local InflaterInputStream = require("../java/InflaterInputStream")
local Map = require("../maps/Map")
local Num = require("../java/Num")
local OverlayFloor: any = require("../world/blocks/environment/OverlayFloor")
local Pixmap: any = require("../arc/graphics/Pixmap")
local SaveIO = require("./SaveIO")
local SaveOptions = require("./SaveOptions")
local SaveReadState = require("./SaveReadState")
local StringMap = require("../arc/struct/StringMap")
local Team = require("../game/Team")
local Threads = require("../arc/util/Threads")
local Throwable = require("../java/Throwable")
local Vars = require("../Vars")
local Version = require("../core/Version")
local WorldContext = require("../world/WorldContext")

local MapIO = {}

local pngHeader = { 0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A }

function MapIO.isImage(file: any): boolean
	-- Fi's own errors aren't IOExceptions, so a file that isn't there raises, as Java's does.
	local stream = file:read(32)
	local ok, image = pcall(function(): boolean
		for _, i1 in pngHeader do
			if stream:read() ~= i1 then
				return false
			end
		end
		return true
	end)
	stream:close()
	return ok and image
end

-- Runs body on the stream of a map's file, after its header, with the version that reads the rest.
local function reading(file: any, body: (ver: any, version: number, stream: any, counter: any) -> any): any
	local counter = CounterInputStream.new(InflaterInputStream.new(file:read(Vars.bufferSize)))
	local stream = DataInputStream.new(counter)
	local ok, result = pcall(function(): any
		local ver = SaveIO.readVersion(stream)
		return body(ver, ver.version, stream, counter)
	end)
	stream:close()
	if not ok then
		error(result, 0)
	end
	return result
end

function MapIO.createMap(file: any, custom: boolean): Map.Map
	return reading(file, function(ver: any, version: number, stream: any, counter: any): Map.Map
		local tags: any = StringMap.new()
		ver:readRegion("meta", stream, counter, function(in_: any)
			tags:putAll(ver:readStringMap(in_))
		end)
		return Map.new(file, tags:getInt("width"), tags:getInt("height"), tags, custom, version, Version.build)
	end)
end

-- embed: if true (the default), assets will be embedded in the map - this is needed for external export.
function MapIO.writeMap(file: any, map: Map.Map, embed: boolean?)
	local options = SaveOptions.new()
	options.extraTags = map.tags
	options.embedAssets = embed ~= false
	options.rests = true
	local ok, err = pcall(SaveIO.write :: any, file, options)
	if not ok then
		local cause = Throwable.of(err)
		error(Throwable.new("java.io.IOException", cause:toString(), cause), 0)
	end
end

-- Loads a map into the world, or into cons, a world context.
function MapIO.loadMap(map: Map.Map, cons: any?)
	SaveIO.load(map.file, cons)
end

-- An anonymous CachedTile whose setBlock draws the block: it doesn't call super's, as that affects the current world.
local function previewTile(floors: any, walls: any): any
	-- What Color.black is, and half of it.
	local black = 255
	local shade = Color.rgba8888(0, 0, 0, 0.5)

	local tile: any = CachedTile.new()
	function tile.setBlock(self: any, type: any)
		self.blockField = type
		self.build = type:newBuilding():init(self, self:team(), false, 0)
		local c = MapIO.colorFor(type, Blocks.air, Blocks.air, self:team())
		if c ~= black then
			walls:setRaw(self.x, floors.height - 1 - self.y, c)
			floors:set(self.x, floors.height - 1 - self.y + 1, shade)
		end
	end
	return tile
end

-- generatePreview(map): the picture of a map's file, whose teams and spawns this counts too.
local function generateMapPreview(map: any): any
	map.spawns = 0
	map.teams:clear()

	local ok, result = pcall(reading, map.file, function(ver: any, version: number, stream: any, counter: any): any
		local content: any = Vars.content
		local world: any = Vars.world
		ver:readRegion("meta", stream, counter, function(in_: any)
			ver:readStringMap(in_)
		end)

		local floors = Pixmap.new(map.width, map.height)
		local walls = Pixmap.new(map.width, map.height)
		local width, height = map.width, map.height
		local floorIds: { [number]: number } = table.create(width * height, 0)
		local overlays: { [number]: boolean } = table.create(width * height, false)
		local tile = previewTile(floors, walls)
		-- Java asks for the tile's place in the world there is, which isn't this map's, and can be out of its bounds.
		local function overlay(index: number): boolean
			if index < 0 or index >= width * height then
				error(`ArrayIndexOutOfBoundsException: Index {index} out of bounds for length {width * height}`, 0)
			end
			return overlays[index + 1]
		end

		-- version 12 has content patches here, version 11 has them after the content header
		if version >= 12 then
			ver:skipChunk(stream)
		end
		-- reads content header while refusing to fire patch loaded event
		ver:readRegion("content", stream, counter, function(in_: any)
			content:setTemporaryMapper(ver.readMapper(in_))
		end)
		if version == 11 then
			ver:skipChunk(stream)
		end

		local context: any = {
			getSector = WorldContext.getSector,
			isMap = WorldContext.isMap,
		}
		function context.resize(_width: number, _height: number) end
		function context.isGenerating(): boolean
			return false
		end
		function context.begin()
			world:setGenerating(true)
		end
		function context.finish()
			world:setGenerating(false)
		end
		function context.onReadBuilding()
			-- read team colors
			local build = tile.build
			if build ~= nil then
				local c = build.team.color:rgba8888()
				local size = tile:block().size
				local offset = Num.idiv(-(size - 1), 2)
				for dx = 0, size - 1 do
					for dy = 0, size - 1 do
						local drawx, drawy = tile.x + dx + offset, tile.y + dy + offset
						walls:set(drawx, floors.height - 1 - drawy, c)
					end
				end

				if CoreBlock.instanceOf(build.block) then
					map.teams:add(build.team.id)
				end
			end
		end
		function context.tile(index: number): any
			tile.x = index % width
			tile.y = index // width
			return tile
		end
		function context.create(x: number, y: number, floorID: number, overlayID: number, _wallID: number): any
			floors:set(
				x,
				floors.height - 1 - y,
				MapIO.colorFor(Blocks.air, content:block(floorID), content:block(overlayID), Team.derelict)
			)

			if content:block(overlayID) == Blocks.spawn then
				map.spawns += 1
			end
			floorIds[x + y * width + 1] = floorID
			overlays[x + y * width + 1] = overlayID ~= 0
			return tile
		end
		function context.onReadTileData()
			local block = tile:block()
			local floor = content:block(floorIds[tile.x + tile.y * width + 1])

			if not block:synthetic() and block ~= Blocks.air then
				local color = block:minimapColor(tile)
				if color ~= 0 then
					walls:set(tile.x, walls.height - 1 - tile.y, color)
				end
			elseif not overlay(tile:array()) and block == Blocks.air then
				local color = floor:minimapColor(tile)
				if color ~= 0 then
					floors:set(tile.x, floors.height - 1 - tile.y, color)
				end
			end
		end

		ver:readRegion("preview_map", stream, counter, function(in_: any)
			local state = SaveReadState.new(context)
			state.preview = true
			ver:readMap(in_, state)
		end)

		floors:draw(walls, true)
		walls:dispose()
		return floors
	end)
	Vars.content:setTemporaryMapper(nil)
	if not ok then
		error(result, 0)
	end
	return result
end

-- generatePreview(tiles): the picture of tiles that are loaded.
local function generateTilesPreview(tiles: any): any
	local pixmap = Pixmap.new(tiles.width, tiles.height)
	for x = 0, pixmap.width - 1 do
		Threads.rest()
		for y = 0, pixmap.height - 1 do
			local tile = tiles:getn(x, y)
			local block = tile:block()
			local color = 0
			if not block:synthetic() and block ~= Blocks.air then
				color = block:minimapColor(tile)
			elseif tile:overlay() == Blocks.air and block == Blocks.air then
				color = tile:floor():minimapColor(tile)
			end
			if color == 0 then
				color = MapIO.colorFor(block, tile:floor(), tile:overlay(), tile:team())
			end
			pixmap:set(x, pixmap.height - 1 - y, color)
		end
	end
	return pixmap
end

function MapIO.generatePreview(of: any): any
	return if Map.instanceOf(of) then generateMapPreview(of) else generateTilesPreview(of)
end

function MapIO.colorFor(wall: any, floor: any, overlay: any, team: any): number
	if wall:synthetic() then
		return team.color:rgba()
	end
	if overlay.wallOre then
		return overlay.mapColor:rgba()
	elseif wall.solid then
		return wall.mapColor:rgba()
	elseif not overlay.useColor then
		return floor.mapColor:rgba()
	elseif not OverlayFloor.instanceOf(overlay) then
		return Pixmap.blend(bit32.bor(bit32.band(overlay.mapColor:rgba(), 0xffffff00), 128), floor.mapColor:rgba())
	end
	return overlay.mapColor:rgba()
end

function MapIO.writeImage(tiles: any): any
	local pix = Pixmap.new(tiles.width, tiles.height)
	for _, tile in tiles do
		-- while synthetic blocks are possible, most of their data is lost, so in order to avoid questions like
		-- "why is there air under my drill" and "why are all my conveyors facing right", they are disabled
		local block = tile:block()
		local color = if block.hasColor and not block:hasBuilding()
			then block.mapColor:rgba()
			else tile:floor().mapColor:rgba()
		pix:set(tile.x, tiles.height - 1 - tile.y, color)
	end
	return pix
end

function MapIO.readImage(pixmap: any, tiles: any)
	for _, tile in tiles do
		local color = pixmap:get(tile.x, pixmap.height - 1 - tile.y)
		local block = ColorMapper.get(color)

		-- ignore buildings; reading images is only intended for environment tiles
		if not block:hasBuilding() then
			if block:isOverlay() then
				tile:setOverlay(block:asFloor())
			elseif block:isFloor() then
				tile:setFloor(block:asFloor())
			elseif block:isMultiblock() then
				tile:setBlock(block, Team.derelict, 0)
			else
				tile:setBlock(block)
			end
		end
	end

	for _, tile in tiles do
		-- default to stone floor
		if tile:floor() == Blocks.air then
			tile:setFloor(Blocks.stone)
		end
	end
end

return MapIO
