--!strict
--!native
-- Rodustry: derived from Mindustry core/src/mindustry/io/SaveVersion.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: a game without settings or mods writes neither; a version's fields come from construct(); a map is read by runs of tiles and written in pieces.

-- How a save is laid out: what the newest version writes, and what the older ones share when they read.
--
-- The translation:
-- - A context's functions close over what they fill, and take no self (WorldContext's header): context.tile(i).
-- - Java's end() is a context's finish().
-- - The meta region's numbers are written as Java's string concatenation writes their types: tick is a double and
--   wavetime a float, so a whole one ends in ".0".
-- - writeMeta flushes the research tree only where the host has made Core.settings, which is what it flushes to; and it
--   writes no mods where Vars.mods is nil, as upstream does with none.
-- - The meta region's saved and playtime are longs in the file and plain numbers here, as Time's milliseconds are.
-- - A temporary content mapper is ContentLoader.setTemporaryMapper's: by type from 1, { n = length, [id + 1] = content }.
local BlockPlan = require("../game/Teams").BlockPlan
local Blocks = require("../content/Blocks")
local BuildingComp = require("../entities/comp/BuildingComp")
local ByteArrayOutputStream = require("../java/ByteArrayOutputStream")
local Class = require("../java/Class")
local ContentType = require("../ctype/ContentType")
local Core = require("../arc/Core")
local DataAssetType = require("../mod/data/DataAssetType")
local DataOutputStream = require("../java/DataOutputStream")
local DataPatcher = require("../mod/DataPatcher")
local EntityGroup = require("../entities/EntityGroup")
local EntityMapping = require("../gen/EntityMapping")
local Env = require("../world/meta/Env")
local EventType = require("../game/EventType")
local Events = require("../arc/Events")
local GameStats = require("../game/GameStats")
local Groups = require("../gen/Groups")
local IntSet = require("../arc/struct/IntSet")
local JsonIO = require("./JsonIO")
local JsonReader = require("../arc/util/serialization/JsonReader")
local Log = require("../arc/util/Log")
local Long = require("../java/Long")
local MapLocales = require("../type/MapLocales")
local MappableContent = require("../ctype/MappableContent")
local Num = require("../java/Num")
local Obj = require("../java/Obj")
local OrderedMap = require("../arc/struct/OrderedMap")
local Planets = require("../content/Planets")
local Point2 = require("../arc/math/geom/Point2")
local Reads = require("../arc/util/io/Reads")
local ReusableByteOutStream = require("../arc/util/io/ReusableByteOutStream")
local Rules = require("../game/Rules")
local SaveAhead = require("./SaveAhead")
local SaveFileReader = require("./SaveFileReader")
local SaveMeta = require("./SaveMeta")
local Seq = require("../arc/struct/Seq")
local StringMap = require("../arc/struct/StringMap")
local Threads = require("../arc/util/Threads")
local Team = require("../game/Team")
local TechTree = require("../content/TechTree")
local Throwable = require("../java/Throwable")
local Time = require("../arc/util/Time")
local Tmp = require("../arc/util/Tmp")
local TypeIO = require("./TypeIO")
local Vars = require("../Vars")
local Vec2 = require("../arc/math/geom/Vec2")
local Version = require("../core/Version")
local Writes = require("../arc/util/io/Writes")

local band, bor = bit32.band, bit32.bor
local writeAllTo = BuildingComp.writeAllTo

local SaveVersion = setmetatable({}, SaveFileReader)
SaveVersion.__index = SaveVersion

export type SaveVersion = any

local STRING_ARRAY = Class.forName("[Ljava.lang.String;")
local INT_SEQ_ARRAY = Class.forName("[Larc.struct.IntSeq;")

SaveVersion.customChunks = OrderedMap.new()

local function ioException(message: string, cause: any?): never
	error(Throwable.new("java.io.IOException", message, if cause == nil then nil else Throwable.of(cause)), 0)
end

-- Java's try { body } finally { last }.
local function finally(body: () -> ...any, last: () -> ())
	local ok, err = pcall(body)
	last()
	if not ok then
		error(err, 0)
	end
end

-- Registers a custom save chunk reader/writer by name. This is mostly used for mods that need to save extra data.
-- name: a mod-specific, unique name for identifying this chunk. Prefixing is recommended.
function SaveVersion.addCustomChunk(name: string, chunk: any)
	SaveVersion.customChunks:put(name, SaveFileReader.customChunk(chunk))
end

-- The constructor, for a version's class to run on its own instance.
function SaveVersion.construct(self: SaveVersion, version: number)
	self.version = version
end

-- later: whether its rules are read once somebody asks for them (SaveMeta).
function SaveVersion.getMeta(self: SaveVersion, stream: any, later: boolean?): any
	stream:readInt() -- length of data, doesn't matter here
	local map = self:readStringMap(stream)
	local function rules(): any
		return JsonIO.read(Rules, map:get("rules", "{}"))
	end
	return SaveMeta.new(
		map:getInt("version"),
		Long.toNumber(map:getLong("saved")),
		Long.toNumber(map:getLong("playtime")),
		map:getInt("build"),
		map:get("mapname"),
		map:getInt("wave"),
		if later then rules else rules(),
		map
	)
end

function SaveVersion.read(self: SaveVersion, stream: any, counter: any, saveState: any)
	self:readRegion("meta", stream, counter, function(in_: any)
		self:readMeta(in_, saveState)
	end)
	if self.version >= 12 then
		self:readRegion("patches", stream, counter, function(in_: any)
			self:readDataPatches(in_, saveState)
		end)
	end

	finally(function()
		self:readRegion("content", stream, counter, function(in_: any)
			self:readContentHeader(in_)
		end)
		self:readRegion("map", stream, counter, function(in_: any)
			self:readMap(in_, saveState)
		end)
		self:readRegion("entities", stream, counter, function(in_: any)
			self:readEntities(in_, saveState)
		end)
		if self.version >= 8 then
			self:readRegion("markers", stream, counter, function(in_: any)
				self:readMarkers(in_)
			end)
		end
		self:readRegion("custom", stream, counter, function(in_: any)
			self:readCustomChunks(in_)
		end)
	end, function()
		Vars.content:setTemporaryMapper(nil)
	end)
end

function SaveVersion.write(self: SaveVersion, stream: any, options: any)
	self:writeRegion("meta", stream, function(out: any)
		self:writeMeta(out, options.extraTags, options.ahead)
	end)
	self:writeRegion("patches", stream, function(out: any)
		self:writeDataPatches(out, options.embedAssets)
	end)
	self:writeRegion("content", stream, function(out: any)
		self:writeContentHeader(out)
	end)
	self:writeRegion("map", stream, function(out: any)
		self:writeMap(out, options.rests, if options.ahead == nil then nil else options.ahead.map)
	end)
	self:writeRegion("entities", stream, function(out: any)
		self:writeEntities(out)
	end)
	self:writeRegion("markers", stream, function(out: any)
		self:writeMarkers(out)
	end)
	self:writeRegion("custom", stream, function(out: any)
		self:writeCustomChunks(out, false)
	end)
end

function SaveVersion.writeCustomChunks(self: SaveVersion, stream: any, net: boolean)
	local customChunks = SaveVersion.customChunks
	local chunks = customChunks:orderedKeys():select(function(s: string): boolean
		return customChunks:get(s):shouldWrite() and (not net or customChunks:get(s):writeNet())
	end)
	stream:writeInt(chunks.size)
	for _, chunkName in chunks do
		local chunk = customChunks:get(chunkName)
		stream:writeUTF(chunkName)

		self:writeChunk(stream, function(writes: any)
			chunk:write(writes.output)
		end)
	end
end

function SaveVersion.readCustomChunks(self: SaveVersion, stream: any)
	local amount = stream:readInt()
	for _ = 1, amount do
		local name = stream:readUTF()
		local chunk = SaveVersion.customChunks:get(name)
		if chunk ~= nil then
			self:readChunk(stream, function(in_: any, length: number)
				chunk:read(in_, length)
			end)
		else
			self:skipChunk(stream)
		end
	end
end

-- ahead: what was written ahead (SaveAhead), if anything was.
function SaveVersion.writeMeta(self: SaveVersion, stream: any, tags: any?, ahead: any?)
	local state, world, control, player = Vars.state, Vars.world, Vars.control, Vars.player
	local headless = Vars.headless

	-- prepare campaign data for writing
	if state:isCampaign() then
		state.rules.sector.info:prepare(state.rules.sector)
		state.rules.sector:saveInfo()
	end

	-- flush tech node progress
	if Core.settings ~= nil then
		for _, node in TechTree.all do
			node:save()
		end
	end

	local result = StringMap.new()
	if tags ~= nil then
		result:putAll(tags)
	end

	local mods = if Vars.mods == nil then {} else Vars.mods:getModStrings():toArray()
	local sector = state.rules.sector

	self:writeStringMap(
		stream,
		result:merge(StringMap.of(
			"saved",
			Time.millis(),
			"playtime",
			if headless then 0 else control.saves:getTotalPlaytime(),
			"build",
			Version.build,
			"mapname",
			state.map:name(),
			"wave",
			state.wave,
			"tick",
			Num.doubleToString(state.tick),
			"wavetime",
			Num.floatToString(state.wavetime),
			"stats",
			JsonIO.write(state.stats),
			"rules",
			SaveAhead.rulesOf(ahead),
			"sectorPreset",
			-- empty string is a placeholder for null (null is possible but may be finicky)
			if sector ~= nil and sector.preset ~= nil then sector.preset.name else "",
			"locales",
			JsonIO.write(state.mapLocales),
			"mods",
			JsonIO.write(mods, STRING_ARRAY),
			"controlGroups",
			if headless or control == nil then "null" else JsonIO.write(control.input.controlGroups, INT_SEQ_ARRAY),
			"width",
			world:width(),
			"height",
			world:height(),
			"viewpos",
			Tmp.v1:set(if player == nil then Vec2.ZERO else player):toString(),
			"controlledType",
			if headless or control.input.controlledType == nil then "null" else control.input.controlledType.name,
			"nocores",
			state.rules.defaultTeam:cores():isEmpty(),
			"playerteam",
			if player == nil then state.rules.defaultTeam.id else player.team.id,
			"hasExternalAssets",
			state.data:getAllExternalAssets().size > 0
		))
	)
end

function SaveVersion.readMeta(self: SaveVersion, stream: any, saveState: any)
	local state = Vars.state
	local map = self:readStringMap(stream)

	state.wave = map:getInt("wave")
	state.wavetime = map:getFloat("wavetime", state.rules.waveSpacing)
	state.tick = map:getFloat("tick")
	state.stats = JsonIO.read(GameStats, map:get("stats", "{}"))
	state.mapLocales = JsonIO.read(MapLocales, map:get("locales", "{}"))

	saveState.ruleString = map:get("rules", "{}")

	-- for versions >= 13, rules are parsed after data patches are loaded
	if self.version < 13 then
		self:readRules(saveState)
	end

	if not Vars.headless then
		local control, player = Vars.control, Vars.player
		Tmp.v1:tryFromString(map:get("viewpos"))
		Core.camera.position:set(Tmp.v1)
		player:set(Tmp.v1)

		control.input.controlledType = Vars.content:getByName(ContentType.unit, map:get("controlledType", "<none>"))
		local team = Team.get(map:getInt("playerteam", state.rules.defaultTeam.id))
		if not Vars.net:client() and team ~= Team.derelict then
			player:setTeam(team)
		end

		local groups = JsonIO.read(INT_SEQ_ARRAY, map:get("controlGroups", "null"))
		-- With nulls among them, an array has its length as n (Json, InputHandler).
		local held = control.input.controlGroups
		if groups ~= nil and (groups.n or #groups) == (held.n or #held) then
			control.input.controlGroups = groups
		end
	end

	local worldmap = Vars.maps:byName(map:get("mapname", "\\\\\\"))
	state.map = if worldmap == nil
		then (require :: any)("../maps/Map").new(
			StringMap.of("name", map:get("mapname", "Unknown"), "width", 1, "height", 1)
		)
		else worldmap
end

function SaveVersion.readRules(_self: SaveVersion, saveState: any)
	if saveState.ruleString == nil then
		return -- in NetworkIO, rules are null, not read here
	end
	local state = Vars.state
	state.rules = JsonIO.read(Rules, saveState.ruleString)
	local rules: any = state.rules

	if rules.spawns:isEmpty() then
		rules.spawns = Vars.waves:get()
	end

	local sector = saveState.context.getSector()
	if sector ~= nil then
		rules.sector = sector
		sector.planet:applyRules(rules)
	end

	-- replace the default serpulo env with erekir
	if rules.planet == Planets.serpulo and rules:hasEnv(Env.scorching) then
		rules.planet = Planets.erekir
	end
end

-- What writeMap writes goes to the stream in pieces of about so many bytes: a map is hundreds of thousands of values of a byte or two.
local PIECE = 65536

-- A host may rest after each so many of a map's runs of tiles or its buildings.
local RUNS = 32

-- rests: whether a host may rest meanwhile (SaveOptions). ahead: what was written ahead, for a map that is kept (MapBytes).
function SaveVersion.writeMap(_self: SaveVersion, stream: any, rests: boolean?, ahead: any?)
	local world = Vars.world
	local width, height = world:width(), world:height()
	-- Java's geti(i) is array[i + 1]. Both loops look at each tile, so they read the ids where tile:floorID() does.
	local array: { any } = world.tiles.array
	local len = width * height
	local writeu8, writeu32, room = buffer.writeu8, buffer.writeu32, ByteArrayOutputStream.room

	-- write world size
	stream:writeShort(width)
	stream:writeShort(height)

	-- The same, for a world whose map is kept.
	local kept = world.tiles.kept
	if kept ~= nil then
		kept:write(stream, rests, ahead)
		return
	end

	-- After a look at PIECE there is always room for what a tile has.
	local output = ReusableByteOutStream.new(PIECE * 2)
	local writes = Writes.new(DataOutputStream.new(output))
	local function flush()
		stream:write(output:getBytes(), 0, output:size())
		output:reset()
	end

	-- floor + overlay
	local i, runs = 0, 0
	while i < len do
		if rests and runs % RUNS == 0 then
			Threads.rest()
		end
		runs += 1
		local tile = array[i + 1]
		local floor, overlay = tile.floorField, tile.overlayField
		local floorID, overlayID = floor.id, overlay.id
		local consecutives = 0

		local j = i + 1
		while j < len and consecutives < 255 do
			local nextTile = array[j + 1]

			if nextTile.floorField ~= floor or nextTile.overlayField ~= overlay then
				break
			end

			consecutives += 1
			j += 1
		end

		if output.count >= PIECE then
			flush()
		end
		local at = output.count
		local out = output.buf
		output.count = at + 5
		-- two shorts and a byte
		writeu32(out, at, bit32.byteswap(floorID * 65536 + overlayID))
		writeu8(out, at + 4, consecutives)
		i += consecutives + 1
	end

	-- blocks
	i, runs = 0, 0
	while i < len do
		if rests and runs % RUNS == 0 then
			Threads.rest()
		end
		runs += 1
		local tile = array[i + 1]
		local block = tile.blockField
		local blockID = block.id

		-- tile:shouldSaveData()
		local savedata = tile.floorField.saveData or tile.overlayField.saveData or block.saveData
		local build = tile.build

		if output.count >= PIECE then
			flush()
		end
		local at = output.count
		local out = output.buf
		output.count = at + 3
		writeu8(out, at, blockID // 256)
		writeu8(out, at + 1, blockID)

		-- in the old version, the second bit was set to indicate presence of data, but that approach was flawed - it
		-- didn't allow buildings + data on the same tile
		-- so now the third bit is used instead
		-- make note of whether there was an entity or custom tile data here
		writeu8(out, at + 2, bor(if build ~= nil then 1 else 0, if savedata then 4 else 0))

		if savedata then
			-- the new 'extra data' format writes 7 bytes of data instead of 1
			output.count = at + 10
			writeu8(out, at + 3, tile.data)
			writeu8(out, at + 4, tile.floorData)
			writeu8(out, at + 5, tile.overlayData)
			writeu32(out, at + 6, bit32.byteswap(tile.extraData))
		end
		at = output.count

		-- only write the entity for multiblocks once - in the center
		if build ~= nil then
			local isCenter = build.tile == tile
			output.count = at + 1
			writeu8(out, at, if isCenter then 1 else 0)
			if isCenter then
				-- a chunk (writeChunk), whose length is known once it is written
				local start = room(output, 4) + 4
				writeAllTo(build, writes, output)
				writeu32(output.buf, start - 4, bit32.byteswap(output.count - start))
			end
		elseif not savedata then -- don't write consecutive blocks when there is custom data
			-- write consecutive non-entity blocks
			local consecutives = 0

			local j = i + 1
			local floor = tile.floorField
			while j < len and consecutives < 255 do
				local nextTile = array[j + 1]
				if nextTile.blockField ~= block then
					break
				end

				-- nextTile:shouldSaveData(), but for its block's: that is this tile's too, which has none.
				local nextFloor = nextTile.floorField
				if nextFloor ~= floor then
					if nextFloor.saveData then
						break
					end
					floor = nextFloor
				end
				if nextTile.overlayField.saveData then
					break
				end

				consecutives += 1
				j += 1
			end

			output.count = at + 1
			writeu8(out, at, consecutives)
			i += consecutives
		end
		i += 1
	end
	flush()
end

-- The floors, which every version writes alike: a floor, an overlay and how many tiles after it have the same. Creates
-- the tiles. Upstream has this loop in each readMap.
function SaveVersion.readFloors(stream: any, context: any, width: number, height: number)
	local content = Vars.content
	local len = width * height
	local i, runs = 0, 0
	while i < len do
		if runs % RUNS == 0 then
			Threads.rest()
		end
		runs += 1
		local floorid = stream:readShort()
		local oreid = stream:readShort()
		local consecutives = stream:readUnsignedByte()
		if content:block(floorid) == Blocks.air then
			floorid = Blocks.stone.id
		end

		if context.createRun ~= nil then
			context.createRun(i, consecutives + 1, floorid, oreid)
		else
			context.create(i % width, i // width, floorid, oreid, 0)

			for j = i + 1, i + consecutives do
				context.create(j % width, j // width, floorid, oreid, 0)
			end
		end

		i += consecutives + 1
	end
end

-- What a readMap does around its reading: the size, begin() and finish() unless the context is generating already, and
-- the floors.
function SaveVersion.readTiles(stream: any, context: any, readBlocks: (width: number, height: number) -> ())
	local width = stream:readUnsignedShort()
	local height = stream:readUnsignedShort()

	local generating = context.isGenerating()

	if not generating then
		context.begin()
	end
	finally(function()
		context.resize(width, height)

		-- read floor and create tiles first
		SaveVersion.readFloors(stream, context, width, height)

		-- read blocks
		readBlocks(width, height)
	end, function()
		if not generating then
			context.finish()
		end
	end)
end

function SaveVersion.blockError(block: any, err: any): never
	return ioException(`Failed to read tile entity of block: {Obj.toString(block)}`, err)
end

function SaveVersion.readMap(self: SaveVersion, stream: any, saveState: any)
	local context = saveState.context
	local content: any = Vars.content

	SaveVersion.readTiles(stream, context, function(width: number, height: number)
		local i, runs = 0, 0
		while i < width * height do
			if runs % RUNS == 0 then
				Threads.rest()
			end
			runs += 1
			local block = content:block(stream:readShort())
			local tile = context.tile(i)
			if block == nil then
				block = Blocks.air
			end
			local isCenter = true
			local packedCheck = stream:readByte()
			local hadEntity = band(packedCheck, 1) ~= 0
			-- data check (bit 3): 7 bytes (3x block-specific bytes + 1x 4-byte extra data int)
			local hadData = band(packedCheck, 4) ~= 0

			local data, floorData, overlayData = 0, 0, 0
			local extraData = 0

			if hadData then
				data = stream:readByte()
				floorData = stream:readByte()
				overlayData = stream:readByte()
				extraData = stream:readInt()
			end

			if hadEntity then
				isCenter = stream:readBoolean()
			end

			-- set block only if this is the center; otherwise, it's handled elsewhere
			if isCenter then
				tile:setBlock(block)
				if tile.build ~= nil then
					if not saveState.preview then
						saveState.allBuildings:add(tile.build)
					end
					tile.build.enabled = true
				end
			end

			-- must be assigned after setBlock, because that can reset data
			if hadData then
				tile.data = data
				tile.floorData = floorData
				tile.overlayData = overlayData
				tile.extraData = extraData
				context.onReadTileData()
			end

			if hadEntity then
				if isCenter then -- only read entity for center blocks
					if block:hasBuilding() then
						local ok, err = pcall(self.readChunkReads, self, stream, function(in_: any, _len: number)
							local revision = in_:b()
							tile.build:readAll(in_, revision)
						end)
						if not ok then
							SaveVersion.blockError(block, err)
						end
					else
						-- skip the entity region, as the entity and its IO code are now gone
						self:skipChunk(stream)
					end

					context.onReadBuilding()
				end
			elseif not hadData then -- never read consecutive blocks if there's data
				local consecutives = stream:readUnsignedByte()

				if context.setRun ~= nil and consecutives > 0 then
					context.setRun(i + 1, consecutives, block)
				else
					for j = i + 1, i + consecutives do
						context.tile(j):setBlock(block)
					end
				end

				i += consecutives
			end
			i += 1
		end
	end)
end

function SaveVersion.writeTeamBlocks(_self: SaveVersion, stream: any)
	-- write team data with entities.
	local data = Vars.state.teams:getActive():copy()
	if not data:contains(Team.sharded:data()) then
		data:add(Team.sharded:data())
	end

	local writes = Writes.new(stream)

	stream:writeInt(data.size)
	for _, team in data do
		stream:writeInt(team.team.id)
		stream:writeInt(team.plans.size)
		for _, block in team.plans do
			stream:writeShort(block.x)
			stream:writeShort(block.y)
			stream:writeShort(block.rotation)
			stream:writeShort(block.block.id)
			TypeIO.writeObject(writes, block.config)
		end
	end
end

local function writeEntity(self: SaveVersion, entity: any, stream: any)
	self:writeChunk(stream, function(out: any)
		out:b(entity:classId())
		out:i(entity.id)
		entity:beforeWrite()
		entity:write(out)
	end)
end

function SaveVersion.writeWorldEntities(self: SaveVersion, stream: any, unitFilter: ((any) -> boolean)?)
	-- units are not included in Groups.all
	stream:writeInt(Groups.all:count(function(e: any): boolean
		return e:serialize()
	end) + (if unitFilter == nil then Groups.unit:size() else Groups.unit:count(unitFilter)))

	for _, entity in Groups.all do
		if not entity:serialize() then
			continue
		end

		writeEntity(self, entity, stream)
	end

	for _, entity in Groups.unit do
		if unitFilter ~= nil and not unitFilter(entity) then
			continue
		end

		writeEntity(self, entity, stream)
	end
end

function SaveVersion.writeEntityMapping(_self: SaveVersion, stream: any)
	stream:writeShort(EntityMapping.customIdMap.size)
	for _, entry in EntityMapping.customIdMap:entries() do
		stream:writeShort(entry.key)
		stream:writeUTF(entry.value)
	end
end

function SaveVersion.writeEntities(self: SaveVersion, stream: any)
	self:writeEntityMapping(stream)
	self:writeTeamBlocks(stream)
	self:writeWorldEntities(stream)
end

function SaveVersion.writeMarkers(_self: SaveVersion, stream: any)
	Vars.state.markers:write(stream)
end

function SaveVersion.readMarkers(_self: SaveVersion, stream: any)
	Vars.state.markers:read(stream)
end

function SaveVersion.readTeamBlocks(_self: SaveVersion, stream: any)
	local teamc = stream:readInt()

	local reads = Reads.new(stream)

	for _ = 1, teamc do
		local team = Team.get(stream:readInt())
		local data = team:data()
		local blocks = stream:readInt()
		data.plans:clear()
		data.plans:ensureCapacity(math.min(blocks, 1000))
		local set = IntSet.new()

		for _ = 1, blocks do
			local x, y, rot, bid = stream:readShort(), stream:readShort(), stream:readShort(), stream:readShort()
			local obj = TypeIO.readObject(reads)
			-- cannot have two in the same position
			if set:add(Point2.pack(x, y)) then
				data.plans:addLast(BlockPlan.new(x, y, rot, Vars.content:block(bid), obj))
			end
		end
	end
end

-- mapping is EntityMapping.idMap or a copy: a constructor by class id, from 0.
function SaveVersion.readWorldEntities(self: SaveVersion, stream: any, mapping: any, saveState: any)
	local used = IntSet.new()
	local reassign = Seq.new()

	local amount = stream:readInt()
	for _ = 1, amount do
		self:readChunkReads(stream, function(in_: any, len: number)
			local typeid = in_:ub()
			if mapping[typeid] == nil then
				in_:skip(len - 1)
				return
			end

			local id = in_:i()

			local entity = mapping[typeid]()
			EntityGroup.checkNextId(id)
			entity.id = id
			entity:read(in_)
			if used:add(id) then
				entity:add()
			else
				Log.warn("Duplicate entity ID in save: @ (@)", { id, entity })
				reassign:add(entity)
			end
		end)
	end

	for _, ent in reassign do
		ent.id = EntityGroup.nextId()
		ent:add()
	end

	local function afterReadAll(e: any)
		e:afterReadAll()
	end
	Groups.all:each(afterReadAll)
	Groups.unit:each(afterReadAll)
	saveState.allBuildings:each(afterReadAll)
end

function SaveVersion.readEntityMapping(_self: SaveVersion, stream: any): any
	-- copy entityMapping for further mutation; will be used in readWorldEntities
	local entityMapping = table.clone(EntityMapping.idMap)

	local amount = stream:readShort()
	for _ = 1, amount do
		-- everything that corresponded to this ID in this save goes by this name
		-- so replace the prov in the current mapping with the one found with this name
		local id = stream:readShort()
		local name = stream:readUTF()
		if id < 0 or id > 255 then
			error(`ArrayIndexOutOfBoundsException: Index {id} out of bounds for length 256`, 0)
		end
		entityMapping[id] = EntityMapping.map(name) :: any
	end

	return entityMapping
end

function SaveVersion.readEntities(self: SaveVersion, stream: any, saveState: any)
	local mapping = self:readEntityMapping(stream)
	self:readTeamBlocks(stream)
	self:readWorldEntities(stream, mapping, saveState)
end

-- Tells the listeners of the assets a save holds, then loads them.
function SaveVersion.loadAssets(assets: any)
	Events.fire(EventType.DataPatchLoadEvent.new(assets))

	Vars.state.data:load(assets)
end

function SaveVersion.readDataPatches(self: SaveVersion, stream: any, saveState: any)
	stream:readInt() -- version - ignored for now

	-- the requiredPlanets filter needs this, since the rules aren't read yet
	if Vars.headless then
		pcall(function()
			local json: any = JsonReader.new():parse(saveState.ruleString)
			local planet = Vars.content:planet(json:getString("planet", Planets.serpulo.name))
			Vars.state.rules.planet = if planet == nil then Planets.serpulo else planet
		end)
	end

	local total = stream:readInt()
	if total < 0 then
		error(`NegativeArraySizeException: {total}`, 0)
	end
	local assets = Seq.new()

	for _ = 1, total do
		local typeId = stream:readByte()
		if typeId < 0 or typeId >= #DataAssetType.all then
			ioException(
				`Invalid asset type ID: {typeId}. You are likely loading trying to load a save from a newer version of the game, possibly a beta.`
			)
		end

		local path = stream:readUTF()
		local embedded = stream:readBoolean()
		local type = DataAssetType.all[typeId + 1]
		local asset = type:create()

		asset:setPath(path)

		if embedded then
			asset:read(stream)
		else
			local hash = buffer.create(32)
			stream:readFully(hash)
			asset:setHash(hash)

			if not asset:isCached() then
				Log.warn("Asset @: cache file not found.", { asset.path })
			end
		end

		assets:add(asset)
	end

	SaveVersion.loadAssets(assets)

	-- now that patches are loaded, the rules can actually be read
	self:readRules(saveState)
end

function SaveVersion.writeDataPatches(_self: SaveVersion, stream: any, forceEmbed: boolean)
	stream:writeInt(DataPatcher.patchFormatVersion)

	local assets = Vars.state.data:getAllAssets()
	stream:writeInt(assets.size)

	for _, asset in assets do
		local embed = forceEmbed or asset:isAlwaysEmbedded() or asset.byteHash == nil

		stream:writeByte(asset:getType().ordinal)
		stream:writeUTF(asset.path)
		stream:writeBoolean(embed)

		if embed then
			-- most embedded assets (images, audio) write byte[] values directly from their cache file. game patches and
			-- content write raw string data.
			asset:write(stream)
		else
			-- if it's cached successfully, just write the 32-byte SHA256
			stream:write(asset.byteHash)
		end
	end
end

-- The content a header names, for ContentLoader.setTemporaryMapper. MapIO reads a preview's header with it too.
function SaveVersion.readMapper(stream: any): any
	local mapped = stream:readUnsignedByte()

	local map = {}
	for i = 1, #ContentType.all do
		map[i] = { n = 0 } :: any
	end

	for _ = 1, mapped do
		local ordinal = stream:readByte()
		local type = ContentType.all[ordinal + 1]
		if type == nil then
			error(`ArrayIndexOutOfBoundsException: Index {ordinal} out of bounds for length {#ContentType.all}`, 0)
		end
		local total = stream:readShort()
		if total < 0 then
			error(`NegativeArraySizeException: {total}`, 0)
		end
		local names = { n = total } :: any
		map[type.ordinal + 1] = names

		for j = 1, total do
			local name = stream:readUTF()
			-- fallback only for blocks
			names[j] = Vars.content:getByName(
				type,
				if type == ContentType.block then SaveFileReader.mapFallback(name) else name
			)
		end
	end
	return map
end

function SaveVersion.readContentHeader(self: SaveVersion, stream: any)
	Vars.content:setTemporaryMapper(SaveVersion.readMapper(stream))

	-- HACK: versions below 11 don't read the patch chunk, which means the event for reading patches is never triggered.
	-- manually fire the event here for older versions.
	if self.version < 11 then
		SaveVersion.loadAssets(Seq.new())
	end
end

function SaveVersion.writeContentHeader(_self: SaveVersion, stream: any)
	local map = Vars.content:getContentMap()

	local function isMappable(arr: any): boolean
		return arr.size > 0 and Obj.instanceOf(arr:first(), MappableContent)
	end

	local mappable = 0
	for _, arr in map do
		if isMappable(arr) then
			mappable += 1
		end
	end

	stream:writeByte(mappable)
	for _, arr in map do
		if isMappable(arr) then
			stream:writeByte(arr:first():getContentType().ordinal)
			stream:writeShort(arr.size)
			for _, c in arr do
				stream:writeUTF(c.name)
			end
		end
	end
end

return SaveVersion
