--!strict
-- Rodustry: original file (GPL-3.0).
-- What tools/extract/VectorsSaves.java's files() notes of a save, for the specs of the save format: regions(save) is
-- the header and the version, the meta's tags, and each other region's size and SHA-256. scene(seed) makes the world
-- VectorsSaves.scene does.

local fs = require("@lune/fs")
local serde = require("@lune/serde")

local Blocks = require("../src/core/content/Blocks")
local ByteArrayInputStream = require("../src/core/java/ByteArrayInputStream")
local ByteArrayOutputStream = require("../src/core/java/ByteArrayOutputStream")
local DataInputStream = require("../src/core/java/DataInputStream")
local Core = require("../src/core/arc/Core")
local EntityGroup = require("../src/core/entities/EntityGroup")
local Fi = require("../src/core/arc/files/Fi")
local FileSystem = require("../src/core/java/FileSystem")
local Fires = require("../src/core/entities/Fires")
local Items = require("../src/core/content/Items")
local InflaterInputStream = require("../src/core/java/InflaterInputStream")
local JavaArray = require("../src/core/java/JavaArray")
local JavaNumber = require("../src/core/java/JavaNumber")
local Liquids = require("../src/core/content/Liquids")
local Lightning = require("../src/core/entities/Lightning")
local Logic = require("../src/core/core/Logic")
local MapObjectives = require("../src/core/game/MapObjectives") :: any
local Mathf = require("../src/core/arc/math/Mathf")
local MockFiles = require("../src/core/arc/mock/MockFiles")
local Num = require("../src/core/java/Num")
local Planets = require("../src/core/content/Planets")
local Point2 = require("../src/core/arc/math/geom/Point2")
local Puddles = require("../src/core/entities/Puddles")
local Rand = require("../src/core/arc/math/Rand")
local SaveIO = require("../src/core/io/SaveIO")
local SaveOptions = require("../src/core/io/SaveOptions")
local StatusEffects = require("../src/core/content/StatusEffects")
local StringMap = require("../src/core/arc/struct/StringMap")
local Team = require("../src/core/game/Team")
local Teams = require("../src/core/game/Teams")
local Throwable = require("../src/core/java/Throwable")
local Tile = require("../src/core/world/Tile")
local UnitTypes = require("../src/core/content/UnitTypes") :: any
local Vars = require("../src/core/Vars") :: any
local Version = require("../src/core/core/Version")
local Weathers = require("../src/core/content/Weathers") :: any
local assert = require("./assert")
local json = require("../tools/json")
local keep = require("./keep")
local latest = require("./latest")

local savefiles = {}

-- What Vars.init() and the content made, kept between tests: making the content takes seconds.
local made: any = nil

-- Each test in a headless game with the content loaded, whose files are its own.
function savefiles.inGame(tests: { [string]: () -> () }): { [string]: () -> () }
	local wrapped = {}
	for name, test in tests do
		wrapped[name] = function()
			FileSystem.current = FileSystem.memory()
			Vars.headless = true
			-- What the game posts for its next frame, which never comes here, as in VectorsSaves.
			Core.app = { post = function() end } :: any
			if made == nil or not latest(made.content) then
				Vars.init()
				Vars.content:createBaseContent()
				Vars.content:init()
				made = table.clone(Vars)
			end
			for field, value in made do
				Vars[field] = value
			end
			-- The game's own maps are in maps/ too (savefiles.assets).
			Vars.customMapDirectory = Fi.new("data/maps")
			Vars.initWorld()
			Vars.logic = Logic.new()
			-- Upstream's tests run from a build that isn't a release.
			Version.build = -1
			local ok, err = pcall(test)
			-- What is in the world leaves it while the world is still there.
			local cleared, why = pcall(Vars.logic.reset, Vars.logic)
			if not ok or not cleared then
				error(if ok then why else err, 0)
			end
		end
	end
	-- Lightning, as a played map moves its next seed on.
	return keep({ Core, Vars, Version, EntityGroup, FileSystem, Lightning }, wrapped)
end

-- The game's own files, copied from upstream's when they are asked for.
function savefiles.assets(): any
	local files = MockFiles.new()
	local internal = files.internal
	function files.internal(self: any, path: string): any
		local source = `upstream/mindustry/core/assets/{path}`
		if not Fi.new(path):exists() and fs.isFile(source) then
			Fi.new(path):writeBytes(buffer.fromstring(fs.readFile(source)), false)
		end
		return internal(self, path)
	end
	return files
end

-- What loading depends on besides the save: random numbers, and the next entity's ID.
function savefiles.begin(seed: number)
	Mathf.rand:setSeed(seed)
	EntityGroup.lastId = 0
end

local function sha(text: string): string
	return serde.hash("sha256", text)
end

-- The sets and maps by content, whose order is of the content's identity hashes in Java: their items sorted.
local ORDERLESS = {
	"blockLimits",
	"bannedBlocks",
	"bannedUnits",
	"revealedBlocks",
	"researched",
	"placedBlockCount",
	"destroyedBlockCount",
	"coreItemCount",
}

function savefiles.ordered(text: string): string
	for _, name in ORDERLESS do
		-- A set is {values:[...]}, a map {...}.
		for _, open in { "{values:%[", "{" } do
			text = string.gsub(
				text,
				`({name}:{open})([^%[%]\{\}]*)([%]\}])`,
				function(before: any, items: any, close: any)
					local list = string.split(items, ",")
					table.sort(list)
					return before .. table.concat(list, ",") .. close
				end
			)
		end
	end
	return text
end

-- What the game writes now, inflated.
function savefiles.write(options: any?): buffer
	local out = ByteArrayOutputStream.new()
	SaveIO.write(out, if options == nil then SaveOptions.new() else options)
	return out:toByteArray()
end

function savefiles.regions(save: buffer): { any }
	local input = DataInputStream.new(ByteArrayInputStream.new(save))
	local function region(): buffer
		local bytes = buffer.create(input:readInt())
		input:readFully(bytes)
		return bytes
	end
	local parts: { any } = { input:readInt(), input:readInt() }
	local tags = DataInputStream.new(ByteArrayInputStream.new(region()))
	local pairs_ = {}
	for _ = 1, tags:readShort() do
		local key = tags:readUTF()
		local value = savefiles.ordered(tags:readUTF())
		if key == "saved" then
			value = ""
		end
		table.insert(pairs_, key)
		table.insert(pairs_, if utf8.len(value) :: number <= 64 then value else sha(value))
	end
	table.insert(parts, pairs_)
	while input:available() > 0 do
		local bytes = buffer.tostring(region())
		if #parts == 3 then
			-- A patch from before patches had names gets a random one in Java.
			bytes = string.gsub(bytes, "patch%-" .. string.rep("[0-9a-f-]", 36), "patch-")
		end
		table.insert(parts, { #bytes, sha(bytes) } :: any)
	end
	return parts
end

savefiles.REGIONS = { "header", "version", "meta", "patches", "content", "map", "entities", "markers", "custom" }

function savefiles.vectors(name: string): any
	return json.decode(fs.readFile(`data/upstream/vectors/save-{name}.json`))
end

-- What written() gives here is what it gives in Java. The first region that isn't says so.
function savefiles.same(ours: any, java: any, label: string)
	if type(ours) == "table" and type(java) == "table" then
		for i, region in savefiles.REGIONS do
			assert.equal(ours[i], java[i], `{label}: {region}`)
		end
	end
	assert.equal(ours, java, label)
end

-- An exception and its causes, as VectorsSaves.causes writes them.
function savefiles.causes(err: any): string
	local parts = {}
	local at: any = Throwable.of(err)
	while at ~= nil do
		-- The JVM's own exceptions, without their messages, as there.
		local name = string.match(at.className, "^java%.lang%.(%a+)$")
		if
			name == "ArrayIndexOutOfBoundsException"
			or name == "NullPointerException"
			or name == "ClassCastException"
		then
			table.insert(parts, at.className)
		else
			table.insert(parts, `{at.className}: {at.message or "null"}`)
		end
		at = at.cause
	end
	return table.concat(parts, " < ")
end

-- Causes without the two things the port has another way: Reads raises an IOException without the RuntimeException Java
-- puts around it (its header), and what is null in Java is nil here, with Luau's own message.
function savefiles.plainCauses(causes: string): string
	local plain = string.gsub(causes, "java%.lang%.RuntimeException: java%.io%.[%w: ]- < java%.io%.", "java.io.")
	plain = string.gsub(
		plain,
		"java%.lang%.RuntimeException: [^<]-:%d+: attempt to index nil with '[^']*'$",
		"java.lang.NullPointerException"
	)
	return plain
end

-- The regions of what the game writes now, or what writing it throws.
function savefiles.written(options: any?): (any, buffer?)
	local ok, save = pcall(savefiles.write, options)
	if not ok then
		return savefiles.causes(save), nil
	end
	return savefiles.regions(save), save
end

-- Loads what write() gave.
function savefiles.load(save: buffer)
	SaveIO.load(ByteArrayInputStream.new(save), Vars.world.context)
end

local function inflate(bytes: any): buffer
	local input: any = InflaterInputStream.new(bytes)
	local parts = {}
	local chunk = buffer.create(65536)
	while true do
		local count = input:read(chunk)
		if count == -1 then
			return buffer.fromstring(table.concat(parts))
		end
		table.insert(parts, buffer.readstring(chunk, 0, count))
	end
end

-- One of upstream's files of a save, inflated.
function savefiles.inflated(path: string): buffer
	return inflate(ByteArrayInputStream.new(buffer.fromstring(fs.readFile(`upstream/mindustry/{path}`))))
end

-- VectorsSaves.inflated: one of the game's own files.
function savefiles.inflatedFile(file: any): buffer
	return inflate(ByteArrayInputStream.new(file:readBytes()))
end

-- VectorsSaves.tagged: a save's bytes with other tags in its meta. false leaves one out.
function savefiles.tagged(save: buffer, tags: { [string]: string | false }): buffer
	local input = DataInputStream.new(ByteArrayInputStream.new(save))
	input:readInt()
	local version = input:readInt()
	input:readInt()
	local parts = {}
	local seen: { [string]: boolean } = {}
	local count = 0
	local function put(key: string, value: string | false)
		if value ~= false then
			count += 1
			table.insert(parts, string.pack(">s2s2", key, value :: string))
		end
	end
	for _ = 1, input:readShort() do
		local key = input:readUTF()
		local value: string | false = input:readUTF()
		seen[key] = true
		if tags[key] ~= nil then
			value = tags[key]
		end
		put(key, value)
	end
	for key in tags do
		assert.equal(seen[key], true, `a tag to change, {key}`)
	end
	local meta = buffer.fromstring(string.pack(">I2", count) .. table.concat(parts))
	return savefiles.remade(save, version, { [0] = meta })
end

-- VectorsSaves.remade: a save's bytes with another version, and with some of its regions, by their place from 0,
-- replaced.
function savefiles.remade(save: buffer, version: number, regions: { [number]: buffer }): buffer
	local parts = { buffer.readstring(save, 0, 4), string.pack(">i4", version) }
	local input = DataInputStream.new(ByteArrayInputStream.new(save))
	input:readInt()
	input:readInt()
	local i = 0
	while input:available() > 0 do
		local region = buffer.create(input:readInt())
		input:readFully(region)
		region = regions[i] or region
		table.insert(parts, string.pack(">i4", buffer.len(region)))
		table.insert(parts, buffer.tostring(region))
		i += 1
	end
	return buffer.fromstring(table.concat(parts))
end

-- The names of a folder's files, in order.
function savefiles.names(folder: any): string
	local list = {}
	for _, file in folder:list() do
		table.insert(list, file:name())
	end
	table.sort(list)
	return table.concat(list, ",")
end

-- VectorsSaves.step: what a step gives, or what it raises, is what Java's row of the same place gives. finish checks that
-- no row is left.
function savefiles.steps(vectors: string): ((name: string, body: () -> any) -> (), () -> ())
	local rows = savefiles.vectors(vectors)
	local at = 0
	local function step(name: string, body: () -> any)
		at += 1
		assert.equal(name, rows[at][1], `step {at}`)
		local ok, result = pcall(body)
		if not ok then
			result = savefiles.causes(result)
		end
		-- Java names the system's exception for a missing file as the cause, and that a file can't be read as the cause of
		-- one that isn't copied. Fi's errors here have none (its header).
		local want = string.gsub(rows[at][2], " < java%.io%.FileNotFoundException.*$", "")
		want =
			string.gsub(want, "(Error copying [^<]+) < arc%.util%.ArcRuntimeException: Error reading file: .*$", "%1")
		-- What is wrong with bytes that aren't deflated is in Zlib's own words (InflaterInputStream's header).
		local function plain(text: string): string
			return (string.gsub(text, "ZipException: [%a ]+", "ZipException"))
		end
		assert.equal(plain(tostring(result)), plain(want), name)
	end
	return step, function()
		assert.equal(at, #rows, "steps")
	end
end

-- VectorsSaves.image: a picture's size, and the SHA-256 of its pixels. It is disposed.
function savefiles.image(pixmap: any): string
	local result = `{pixmap.width}x{pixmap.height} {sha(buffer.tostring(pixmap:getPixels()))}`
	pixmap:dispose()
	return result
end

-- VectorsSaves.teams: a map's teams, in order.
function savefiles.teams(map: any): string
	local teams = {}
	local iterator = map.teams:iterator()
	while iterator.hasNext do
		table.insert(teams, iterator:next())
	end
	table.sort(teams)
	return table.concat(teams, " ")
end

-- VectorsSaves.scene(seed), line by line. Returns how it is saved.
function savefiles.scene(seed: number): any
	local sceneBlocks: { any } = {
		Blocks.duo,
		Blocks.router,
		Blocks.mender,
		Blocks.battery,
		Blocks.container,
		Blocks.switchBlock,
		Blocks.coreShard,
		Blocks.solarPanel,
	}
	local sceneUnits: { any } = {
		UnitTypes.dagger,
		UnitTypes.flare,
		UnitTypes.mono,
		UnitTypes.mega,
		UnitTypes.nova,
		UnitTypes.risso,
		UnitTypes.toxopid,
		UnitTypes.elude,
		UnitTypes.alpha,
		UnitTypes.stell,
		UnitTypes.crawler,
	}
	local r = Rand.new(seed)
	local function one(list: { any }): any
		return list[r:randomInt(0, #list - 1) + 1]
	end
	Vars.logic:reset()
	savefiles.begin(seed)
	local width, height = r:randomInt(20, 50), r:randomInt(20, 50)
	local floors: { any } = { Blocks.stone, Blocks.water, Blocks.sand, Blocks.space }
	local overlays: { any } = { Blocks.air, Blocks.oreCopper, Blocks.oreLead, Blocks.spawn }
	local walls: { any } = { Blocks.air, Blocks.air, Blocks.air, Blocks.stoneWall, Blocks.boulder }

	local state = Vars.state
	state.rules.fog = seed % 2 == 0
	state.rules.staticFog = seed % 4 ~= 0
	state.rules.planet = if seed % 3 == 0 then Planets.erekir else Planets.serpulo
	state.rules.waveSpacing = r:randomInt(1, 9000)
	state.rules.tags:put("seed", tostring(seed))
	state.rules.spawns = Vars.waves:get():copy()
	state.rules.objectives:add({
		MapObjectives.ItemObjective.new(Items.lead, r:randomInt(1, 90)),
		MapObjectives.FlagObjective.new("flag", "text"),
	})

	Vars.world:loadGenerator(width, height, function(tiles: any)
		local floor, overlay, wall = floors[1], overlays[1], walls[1]
		for y = 0, height - 1 do
			for x = 0, width - 1 do
				if r:randomInt(0, 9) == 0 then
					floor = one(floors)
				end
				if r:randomInt(0, 5) == 0 then
					overlay = one(overlays)
				end
				if r:randomInt(0, 3) == 0 then
					wall = one(walls)
				end
				tiles:set(x, y, Tile.new(x, y, floor, overlay, wall))
			end
		end
	end)

	for _ = 1, 25 do
		local block = one(sceneBlocks)
		local x = r:randomInt(4, width - 5)
		local tile = Vars.world:tile(x, r:randomInt(4, height - 5))
		local team = Team.all[r:randomInt(0, 3) + 1]
		tile:setBlock(block, team, r:randomInt(0, 3))
		tile.build.health = r:randomInt(1, 40)
		if tile.build.items ~= nil then
			tile.build.items:add(Items.copper, r:randomInt(1, 9))
		end
	end
	for _ = 1, 12 do
		local x = r:randomInt(0, width - 1)
		local tile = Vars.world:tile(x, r:randomInt(0, height - 1))
		tile.data = r:randomInt(-128, 127)
		tile.floorData = r:randomInt(-128, 127)
		tile.overlayData = r:randomInt(-128, 127)
		tile.extraData = r:nextInt()
	end

	local configs: { any } = {
		false, -- Java's null
		5,
		"text",
		Point2.new(3, -4),
		Items.lead,
		UnitTypes.dagger,
		true,
		JavaNumber.float(2.5),
		JavaArray.of("int", { 1, 2 }),
		Team.crux,
	}
	for _ = 1, 20 do
		local team = Team.all[r:randomInt(0, 4) + 1]
		local x = r:randomInt(0, width - 1)
		local y = r:randomInt(0, height - 1)
		local rotation = r:randomInt(0, 3)
		local block = one(sceneBlocks)
		local config = one(configs)
		if config == false then
			config = nil
		end
		team:data().plans:addLast(Teams.BlockPlan.new(x, y, rotation, block, config))
	end

	for _ = 1, 14 do
		local type_ = one(sceneUnits)
		local unit = type_:create(Team.all[r:randomInt(1, 4) + 1])
		local x = r:randomInt(0, width * 8)
		unit:set(x, r:randomInt(0, height * 8))
		unit.rotation = r:randomInt(0, 359)
		unit.health = r:randomInt(1, 60)
		if r:nextInt(2) == 0 then
			unit:apply(StatusEffects.burning, r:randomInt(20, 90))
		end
		if r:nextInt(2) == 0 then
			unit:apply(StatusEffects.boss)
		end
		if r:nextInt(2) == 0 then
			unit:addItem(Items.scrap, r:randomInt(1, 5))
		end
		if r:nextInt(2) == 0 then
			unit.flag = r:randomInt(1, 1000)
		end
		unit:add()
	end
	for _ = 1, 5 do
		local x = r:randomInt(0, width - 1)
		Fires.create(Vars.world:tile(x, r:randomInt(0, height - 1)))
	end
	for _ = 1, 5 do
		local x = r:randomInt(0, width - 1)
		local tile = Vars.world:tile(x, r:randomInt(0, height - 1))
		Puddles.deposit(tile, Liquids.slag, r:randomInt(1, 50))
	end
	Weathers.rain:create(0.5, r:randomInt(100, 900))
	Weathers.sporestorm:create()

	state.wave = r:randomInt(2, 99)
	state.wavetime = Num.f32(r:randomInt(1, 9999) / 7)
	state.tick = r:randomInt(1, 999999) / 3
	state.stats.enemyUnitsDestroyed = r:randomInt(1, 50)
	state.stats.placedBlockCount:put(Blocks.duo, 4)
	state.mapLocales:put("en", StringMap.of("greeting", `Hello, {seed}`))
	for i = 0, 3 do
		local id = r:randomInt(-5, 500)
		local x = r:randomInt(0, 99)
		state.markers:add(id, MapObjectives.TextMarker.new(`marker {i}`, x, r:randomInt(0, 99)))
	end

	local options = SaveOptions.new()
	if r:nextInt(2) == 0 then
		options.extraTags = StringMap.of("name", "scene", "wave", "overwritten", "author", "nobody")
	end
	return options
end

return savefiles
