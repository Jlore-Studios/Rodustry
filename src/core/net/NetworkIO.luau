--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/net/NetworkIO.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: partial: no server list.

-- What a server sends a player who joins, in Java's bytes: the assets of the map's data packs, then the world.
--
-- Not yet ported: writeServerData and readServerData, which are what a server answers a ping with. That is transport, and
-- isn't here.
local ContentType = require("../ctype/ContentType")
local DataAssetCache = require("../mod/DataAssetCache")
local DataInputStream = require("../java/DataInputStream")
local DataOutputStream = require("../java/DataOutputStream")
local GlobalVars = require("../logic/GlobalVars")
local Groups: any = require("../gen/Groups")
local JsonIO = require("../io/JsonIO")
local Map = require("../maps/Map")
local MapLocales = require("../type/MapLocales")
local Obj = require("../java/Obj")
local Reads = require("../arc/util/io/Reads")
local Rules = require("../game/Rules")
local SaveIO = require("../io/SaveIO")
local SaveReadState = require("../io/SaveReadState")
local Seq = require("../arc/struct/Seq")
local Throwable = require("../java/Throwable")
local Time = require("../arc/util/Time")
local UnlockableContent = require("../ctype/UnlockableContent")
local Vars: any = require("../Vars")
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

function NetworkIO.writeWorld(player: any, os: any)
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

		writer:writeContentHeader(stream)
		writer:writeMap(stream)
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

		state.rules = JsonIO.read(Rules, stream:readUTF())
		state.mapLocales = JsonIO.read(MapLocales, stream:readUTF())
		state.map = Map.new(writer:readStringMap(stream))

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
		writer:readMap(stream, saveState)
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

return NetworkIO
