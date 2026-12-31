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
local Threads = require("../core/arc/util/Threads")
local Throwable = require("../core/java/Throwable")
local Vars: any = require("../core/Vars")
local Zlib = require("../core/java/Zlib")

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

-- What a filter of a map's file may be given, where that is how often it goes around for each tile: as much as upstream's
-- editor gives (the sliders of NoiseFilter and OreMedianFilter), and any other text can be in a file. A billion octaves
-- take a server years, in one go.
local MOST: { { field: string, most: number } } = { { field = "octaves", most = 10 }, { field = "radius", most = 12 } }

local function checkFilters(map: any)
	for _, one in map:filters() do
		local filter: any = one
		for _, limit in MOST do
			local value = filter[limit.field]
			-- NaN isn't at most anything.
			if type(value) == "number" and not (value <= limit.most) then
				fail(`its {filter:simpleName()} filter has {limit.field} = {value}, and {limit.most} is the most`)
			end
		end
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
	local context = Vars.world:filterContext(map)
	local apply = context.applyFilters
	-- Once the map's own content is there, which they may name.
	function context.applyFilters()
		checkFilters(map)
		apply()
	end
	read("the map", data, context)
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

-- How many units a map's waves may bring within a minute, and how many waves are looked at: at two minutes each, ten hours.
-- Units that live make each update longer, and by more than their number: 3000 took 0.7 seconds, 5000 took 3.5 and 10000
-- took 19, where Roblox stops a script that goes ten without a pause. A map of Mindustry's has some 1000 at most.
Files.MOST_UNITS, Files.WAVES = 3000, 300
local MINUTE = 60 * 60

-- How many waves can come within a minute, by Logic.update: one a tick if there is no time between them, whatever the
-- other rules say, and else one, where they wait for the enemies or for a player's word.
local function wavesTogether(rules: any): number
	if not (rules.waveSpacing > 0) then
		return MINUTE
	elseif rules.waitEnemies or not rules.waveTimer then
		return 1
	end
	return math.clamp(math.ceil(MINUTE / rules.waveSpacing), 1, MINUTE)
end

-- The editor's dialogs take any number of units for a group of the waves, and as many come at each spawn. A server that
-- updates too many stands still for everyone, so such a map is refused as it starts.
function Files.checkWaves(rules: any)
	if not rules.waves then
		return
	end
	local places: { number } = {}
	for i, group in rules.spawns do
		local count = 0
		local function each()
			count += 1
		end
		if group.type == nil then
			continue
		elseif group.type.flying then
			Vars.spawner:eachFlyerSpawn(group.spawn, each)
		else
			Vars.spawner:eachGroundSpawn(group.spawn, each)
		end
		places[i] = count
	end
	local together = wavesTogether(rules)
	local waves: { number } = {}
	local units = 0
	for wave = 1, math.max(Files.WAVES, together) do
		Threads.rest()
		local came = 0
		for i, group in rules.spawns do
			came += (places[i] or 0) * math.max(0, group:getSpawned(wave - 1))
		end
		waves[wave] = came
		units += came - (waves[wave - together] or 0)
		if units > Files.MOST_UNITS then
			fail(
				`by its wave {wave}, the map's waves bring {units} units within a minute, and {Files.MOST_UNITS} is the `
					.. "most a server takes"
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

-- save() in two halves: this writes the world, and what it returns makes that small, which needs nothing of the game.
-- given: with what was written ahead, if anything was (SaveAhead).
function Files.capture(given: any?): () -> buffer
	local options = if given == nil then SaveOptions.new() else given
	options.embedAssets = true
	local raw = SaveIO.capture(options)
	return function(): buffer
		return Zlib.deflate(raw)
	end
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
