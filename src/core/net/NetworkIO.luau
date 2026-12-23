--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/net/NetworkIO.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: partial: the assets a player lacks; no world yet, and no server list.

-- What a server sends a player who joins, in Java's bytes: the assets of the map's data packs, then the world.
--
-- Not yet ported: writeWorld and loadWorld, which are a save's (io/SaveIO). writeServerData and readServerData are what
-- a server answers a ping with, which is transport, and aren't here.
local DataAssetCache = require("../mod/DataAssetCache")
local DataInputStream = require("../java/DataInputStream")
local DataOutputStream = require("../java/DataOutputStream")
local Seq = require("../arc/struct/Seq")

local NetworkIO = {}

local function notPorted(what: string): never
	error(`NetworkIO: not yet ported ({what})`, 3)
end

function NetworkIO.writeWorld(_player: any, _os: any)
	notPorted("writeWorld: SaveIO")
end

function NetworkIO.loadWorld(_is: any)
	notPorted("loadWorld: SaveIO")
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
