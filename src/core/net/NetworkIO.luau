--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/net/NetworkIO.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: writeString takes its default length written out.

-- What a server sends, in Java's bytes: to a player who joins, the assets of the map's data packs, then the world; and to
-- anyone who asks, what it is (writeServerData, in a ByteBuffer).
local Administration = require("./Administration")
local ByteBuffer = require("../java/ByteBuffer")
local ContentType = require("../ctype/ContentType")
local Core: any = require("../arc/Core")
local DataAssetCache = require("../mod/DataAssetCache")
local DataInputStream = require("../java/DataInputStream")
local DataOutputStream = require("../java/DataOutputStream")
local Gamemode: any = require("../game/Gamemode")
local GlobalVars = require("../logic/GlobalVars")
local Groups: any = require("../gen/Groups")
local Host = require("./Host")
local JavaString = require("../java/JavaString")
local JsonIO = require("../io/JsonIO")
local MapBytes = require("../io/MapBytes")
local Map = require("../maps/Map")
local MapLocales = require("../type/MapLocales")
local Obj = require("../java/Obj")
local Reads = require("../arc/util/io/Reads")
local Rules = require("../game/Rules")
local SaveIO = require("../io/SaveIO")
local SaveReadState = require("../io/SaveReadState")
local Seq = require("../arc/struct/Seq")
local Threads = require("../arc/util/Threads")
local Throwable = require("../java/Throwable")
local Time = require("../arc/util/Time")
local UnlockableContent = require("../ctype/UnlockableContent")
local Vars: any = require("../Vars")
local Version = require("../core/Version")
local Writes = require("../arc/util/io/Writes")

local NetworkIO = {}

-- try(stream){ body }catch(IOException e){ throw new RuntimeException(e); }
local function using(stream: any, body: () -> ())
	local ok, thrown = (pcall :: any)(body)
	stream:close()
	if not ok then
		if Throwable.isIOException(thrown) then
			local cause = Throwable.of(thrown)
			error(Throwable.new("java.lang.RuntimeException", cause:toString(), cause), 0)
		end
		error(thrown, 0)
	end
end

-- mark isn't upstream's: a host that sends the map in another form (src/net/WorldPack) hears when the content's names, just
-- before it, begin, when it does and when it ends.
function NetworkIO.writeWorld(player: any, os: any, mark: (() -> ())?)
	local stream = DataOutputStream.new(os)
	using(stream, function()
		local state = Vars.state
		-- write all researched content to rules if hosting
		if state:isCampaign() then
			state.rules.researched:clear()
			for _, type in ContentType.all do
				for _, c in Vars.content:getBy(type) do
					if Obj.instanceOf(c, UnlockableContent) and c:isUnlocked() and c.techNode ~= nil then
						state.rules.researched:add(c)
					end
				end
			end
		end

		local writer: any = SaveIO.getSaveWriter()

		-- data patches must be first, as rules can involve patched content
		writer:writeDataPatches(stream, false)

		stream:writeUTF(JsonIO.write(state.rules))
		stream:writeUTF(JsonIO.write(state.mapLocales))
		writer:writeStringMap(stream, state.map.tags)

		stream:writeInt(state.wave)
		stream:writeFloat(state.wavetime)
		stream:writeDouble(state.tick)
		stream:writeLong(GlobalVars.rand.seed0hi, GlobalVars.rand.seed0lo)
		stream:writeLong(GlobalVars.rand.seed1hi, GlobalVars.rand.seed1lo)

		stream:writeInt(player.id)
		player:write(Writes.new(stream))

		if mark ~= nil then
			mark()
		end
		writer:writeContentHeader(stream)
		if mark ~= nil then
			mark()
		end
		MapBytes.keep()
		writer:writeMap(stream)
		if mark ~= nil then
			mark()
		end
		-- these three calls mimic what writeEntities has, except with a custom filter, which is a bit fragile
		writer:writeEntityMapping(stream)
		writer:writeTeamBlocks(stream)
		writer:writeWorldEntities(
			stream,
			if state.rules.fog
				then function(u: any): boolean
					return not u:inFogTo(player.team)
				end
				else nil
		)

		writer:writeMarkers(stream)
		writer:writeCustomChunks(stream, true)
	end)
end

function NetworkIO.loadWorld(is: any)
	local stream = DataInputStream.new(is)
	local ok, thrown = (pcall :: any)(using, stream, function()
		local state, player, world = Vars.state, Vars.player, Vars.world
		local writer: any = SaveIO.getSaveWriter()
		Time.clear()
		writer:readDataPatches(stream, SaveReadState.new(world.context))
		Threads.rest(true)

		state.rules = JsonIO.read(Rules, stream:readUTF())
		state.mapLocales = JsonIO.read(MapLocales, stream:readUTF())
		state.map = Map.new(writer:readStringMap(stream))
		Threads.rest()

		state.wave = stream:readInt()
		state.wavetime = stream:readFloat()
		state.tick = stream:readDouble()
		local seed0hi, seed0lo = stream:readLong()
		local seed1hi, seed1lo = stream:readLong()
		GlobalVars.rand:setState(seed0hi, seed0lo, seed1hi, seed1lo)

		local read = Reads.new(stream)

		Groups.clear()
		local id = stream:readInt()
		player:reset()
		player:read(read)
		player.id = id
		player:add()

		local saveState = SaveReadState.new(world.context)

		writer:readContentHeader(stream)
		Threads.rest()
		writer:readMap(stream, saveState)
		Threads.rest()
		writer:readEntities(stream, saveState)
		writer:readMarkers(stream)
		writer:readCustomChunks(stream)

		local function known(e: any)
			Vars.netClient:addRemovedEntity(e.id)
		end
		Groups.all:each(known)
		Groups.unit:each(known)
	end)
	Vars.content:setTemporaryMapper(nil)
	if not ok then
		error(thrown, 0)
	end
end

function NetworkIO.writeRequiredAssets(os: any, assets: Seq.Seq)
	local stream = DataOutputStream.new(os)
	stream:writeInt(assets.size)
	for _, asset in assets do
		if asset.byteHash == nil then
			error(`RuntimeException: Invalid asset (missing hash): {asset.path}`, 0)
		end
		stream:write(asset.byteHash)
	end
	stream:close()
end

-- The hashes of the assets, as names in the cache.
function NetworkIO.readRequiredAssets(is: any): Seq.Seq
	local result = Seq.new()
	local bytes = buffer.create(32)
	local stream = DataInputStream.new(is)
	for _ = 1, stream:readInt() do
		stream:readFully(bytes)
		result:add(DataAssetCache.encodeHash(bytes))
	end
	stream:close()
	return result
end

function NetworkIO.writeAssets(os: any, assets: Seq.Seq)
	local stream = DataOutputStream.new(os)
	stream:writeInt(assets.size)
	for _, asset in assets do
		local bytes: buffer = asset:getCacheFileNoNull():readBytes()
		stream:writeInt(buffer.len(bytes))
		stream:write(bytes)
	end
	stream:close()
end

function NetworkIO.loadAssets(is: any)
	local assetCache = (require :: any)("../Vars").assetCache
	local stream = DataInputStream.new(is)
	for _ = 1, stream:readInt() do
		local bytes = buffer.create(stream:readInt())
		stream:readFully(bytes)
		assetCache:add(bytes)
	end
	stream:close()
end

function NetworkIO.packTexture(os: any, name: string, pngData: buffer)
	local stream = DataOutputStream.new(os)
	stream:writeUTF(name)
	stream:writeInt(buffer.len(pngData))
	stream:write(pngData)
	stream:close()
end

local function writeString(into: ByteBuffer.ByteBuffer, string: string, maxlen: number)
	local bytes = JavaString.getBytes(string)
	--todo truncating this way may lead to wierd encoding errors at the ends of strings...
	if #bytes > maxlen then
		bytes = bytes:sub(1, maxlen)
	end

	into:put(#bytes)
	into:put(buffer.fromstring(bytes))
end

local function readString(from: ByteBuffer.ByteBuffer): string
	local length = from:get() % 256
	local bytes = buffer.create(length)
	from:get(bytes)
	return JavaString.fromBytes(buffer.tostring(bytes))
end

function NetworkIO.writeServerData(): ByteBuffer.ByteBuffer
	local state, Config = Vars.state, Administration.Config
	local name = if Vars.headless then Config.serverName:string() else Vars.player.name
	local description = if Vars.headless and Config.desc:string() ~= "off" then Config.desc:string() else ""
	local map = state.map:name()

	local out = ByteBuffer.allocate(500)

	writeString(out, name, 100)
	writeString(out, map, 64)

	out:putInt(Core.settings:getInt("totalPlayers", Groups.player:size()))
	out:putInt(state.wave)
	out:putInt(Version.build)
	writeString(out, Version.type, 32)

	out:put(state.rules:mode().ordinal)
	out:putInt(Vars.netServer.admins:getPlayerLimit())

	writeString(out, description, 100)
	writeString(out, if state.rules.modeName == nil then "" else state.rules.modeName, 50)
	out:putShort(Core.settings:getInt("port", Vars.port))
	return out
end

function NetworkIO.readServerData(ping: number, hostAddress: string?, from: ByteBuffer.ByteBuffer): Host.Host
	local host = readString(from)
	local map = readString(from)

	local players = from:getInt()
	local wave = from:getInt()
	local version = from:getInt()
	local vertype = readString(from)

	local mode = from:get()
	local all = Gamemode.all
	if mode < 0 then
		error(`ArrayIndexOutOfBoundsException: Index {mode} out of bounds for length {#all}`, 0)
	end
	local gamemode = all[(if mode < #all then mode else 0) + 1]
	local limit = from:getInt()

	local description = readString(from)
	local modeName = readString(from)
	local port = from:getShort()
	local hostPort = if port ~= 0 then port else Vars.port

	return Host.new(
		ping,
		host,
		hostAddress,
		hostPort,
		map,
		wave,
		players,
		version,
		vertype,
		gamemode,
		limit,
		description,
		if modeName == "" then nil else modeName
	)
end

return NetworkIO
