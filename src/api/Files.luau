--!strict
-- Rodustry: original file (GPL-3.0).
-- Upstream's files for the public API's worlds (docs/API.md): Mindustry's maps and saves, which are one format (.msav), as
-- buffers. World.luau calls these inside a host.
--
-- A file can come from anyone, and what its tags say of it need not be so. So the size is checked as the tiles are read,
-- and whatever is wrong with a file is an error that says so.
local ByteArrayInputStream = require("../core/java/ByteArrayInputStream")
local ByteArrayOutputStream = require("../core/java/ByteArrayOutputStream")
local FastDeflaterOutputStream = require("../core/arc/util/io/FastDeflaterOutputStream")
local Fi = require("../core/arc/files/Fi")
local InflaterInputStream = require("../core/java/InflaterInputStream")
local MapIO = require("../core/io/MapIO")
local SaveIO = require("../core/io/SaveIO")
local SaveOptions = require("../core/io/SaveOptions")
local Throwable = require("../core/java/Throwable")
local Vars: any = require("../core/Vars")

local Files = {}

-- The longest side of a map in upstream's editor: MapResizeDialog.maxSize.
Files.MAX_SIZE = 800

-- What a map's file or a save says of itself. The texts are whoever's who made it, as they wrote them.
export type Info = {
	name: string?,
	author: string?,
	description: string?,
	width: number,
	height: number,
	-- of the save format, and the game's build that wrote it (-1 if it isn't said)
	version: number,
	build: number,
	-- the wave a save is at; a map's is what it starts with
	wave: number,
}

local function fail(message: string): never
	error(`World: {message}`, 0)
end

-- What was wrong in the end, under whatever wrapped it.
local function reason(err: any): string
	local thrown = Throwable.of(err)
	while thrown.cause ~= nil do
		thrown = thrown.cause
	end
	return thrown:getMessage() or thrown:toString()
end

-- A file that is these bytes, and is on no file system.
local BytesFi: any = setmetatable({}, Fi :: any)
BytesFi.__index = BytesFi

local function fileOf(data: buffer): any
	local file: any = setmetatable(Fi.new("map.msav") :: any, BytesFi)
	file.data = data
	return file
end

function BytesFi.read(self: any, _bufferSize: number?): any
	return ByteArrayInputStream.new(self.data)
end

function BytesFi.exists(_self: any): boolean
	return true
end

local function check(what: string, data: any)
	if type(data) ~= "buffer" then
		fail(`{what} is a buffer of a .msav file, not a {type(data)}`)
	end
end

-- Reads a file's world into Vars.world, by this context.
local function read(what: string, data: buffer, context: any)
	local world = Vars.world
	local resize = world.resize
	-- On this world only, for this file: the class's own is there again after.
	world.resize = function(self: any, width: number, height: number): any
		if width < 1 or height < 1 or width > Files.MAX_SIZE or height > Files.MAX_SIZE then
			fail(`it is {width} by {height}, and a map's sides are 1 to {Files.MAX_SIZE}`)
		end
		return resize(self, width, height)
	end
	local ok, err = pcall(SaveIO.load :: any, InflaterInputStream.new(ByteArrayInputStream.new(data)), context)
	world.resize = nil
	if not ok then
		fail(`{what} can't be read: {string.gsub(reason(err), "^World: ", "")}`)
	end
end

local function mapOf(what: string, data: any): any
	check(what, data)
	local ok, map = pcall(MapIO.createMap, fileOf(data), false)
	if not ok then
		fail(`{what} can't be read: {reason(map)}`)
	end
	return map
end

-- Loads a map's file as World.loadMap does on upstream's server, and returns its rules in this mode (a Gamemode).
function Files.loadMap(data: any, mode: any): any
	local map = mapOf("the map", data)
	read("the map", data, Vars.world:filterContext(map))
	Vars.state.map = map
	local cored = Vars.state.teams:getActive():containsBoolf(function(team: any): boolean
		return team:hasCore()
	end)
	Vars.world.invalidMap = not cored
	if not cored then
		fail("the map has no cores")
	end
	return map:applyRules(mode)
end

-- A team that builds its own bases takes them from the game's base parts, which a host may not have. Java's server always
-- has them, and errors in the middle of the game without.
function Files.checkBases(rules: any)
	if Vars.bases.parts.size > 0 then
		return
	end
	for _, data in Vars.state.teams:getActive() do
		if data:hasCore() and rules.teams:get(data.team).buildAi then
			fail(
				`the team {data.team.name} builds its own bases, and there are no base parts here: give the game's files `
					.. "basepartnames and baseparts/ to useFiles, or make it a world with the rule "
					.. `teams = \{ {data.team.name} = \{ buildAi = false } }`
			)
		end
	end
end

-- Loads a save, as the server's "load" command does. Its rules are the save's.
function Files.load(data: any)
	check("the save", data)
	read("the save", data, Vars.world.context)
	Vars.state.rules.sector = nil
end

-- The game now, as a file that Mindustry can read too.
function Files.save(): buffer
	local bytes = ByteArrayOutputStream.new(65536)
	-- Whole in itself: what a map or a pack brought is in it, and not named by its hash.
	local options = SaveOptions.new()
	options.embedAssets = true
	SaveIO.write(FastDeflaterOutputStream.new(bytes), options)
	return bytes:toByteArray()
end

function Files.info(data: any): Info
	local map = mapOf("the map", data)
	local tags = map.tags
	local function text(tag: string): string?
		local value = tags:get(tag)
		return if value == nil or value == "" then nil else value
	end
	return table.freeze({
		name = text("name") or text("mapname"),
		author = text("author"),
		description = text("description"),
		width = map.width,
		height = map.height,
		version = map.version,
		build = tags:getInt("build", -1),
		wave = tags:getInt("wave", 1),
	})
end

-- Whether upstream offers this map for a mode: it counts the teams with a core and the waves' spawns in the file.
function Files.suits(data: any, mode: any): boolean
	local map = mapOf("the map", data)
	local ok, err = pcall(MapIO.generatePreview, map)
	if not ok then
		fail(`the map can't be read: {reason(err)}`)
	end
	err:dispose()
	return mode:valid(map)
end

return table.freeze(Files)
