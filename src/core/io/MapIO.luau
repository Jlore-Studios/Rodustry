--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/io/MapIO.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: partial: no images yet: previews, writeImage and readImage wait for Pixmap.

-- Reads and writes map files.
--
-- Partial (port/status.json): generatePreview, writeImage and readImage need Pixmap, and error "not yet ported".
local CounterInputStream = require("../arc/util/io/CounterInputStream")
local DataInputStream = require("../java/DataInputStream")
local InflaterInputStream = require("../java/InflaterInputStream")
local Map = require("../maps/Map")
local SaveIO = require("./SaveIO")
local SaveOptions = require("./SaveOptions")
local StringMap = require("../arc/struct/StringMap")
local Throwable = require("../java/Throwable")
local Vars = require("../Vars")
local Version = require("../core/Version")

local MapIO = {}

local pngHeader = { 0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A }

local function notPorted(what: string): never
	error(`MapIO: not yet ported ({what})`, 2)
end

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

-- generatePreview(map) reads a map's file, generatePreview(tiles) draws tiles that are loaded.
function MapIO.generatePreview(_of: any): any
	return notPorted("Pixmap")
end

-- Pixmap.blend, of the overlay at half its alpha over the floor.
local function blend(_src: number, _dst: number): number
	return notPorted("Pixmap.blend")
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
	end
	local OverlayFloor = (require :: any)("../world/blocks/environment/OverlayFloor")
	if not (require :: any)("../java/Obj").instanceOf(overlay, OverlayFloor) then
		return blend(bit32.bor(bit32.band(overlay.mapColor:rgba(), 0xffffff00), 128), floor.mapColor:rgba())
	end
	return overlay.mapColor:rgba()
end

function MapIO.writeImage(_tiles: any): any
	return notPorted("Pixmap")
end

function MapIO.readImage(_pixmap: any, _tiles: any)
	notPorted("Pixmap")
end

return MapIO
