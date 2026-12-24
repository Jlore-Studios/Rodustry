--!strict
-- Rodustry: original file (GPL-3.0).
-- What VectorsSavesWorlds.java does with a world that is sent, for NetworkIO.spec and tests/playedmaps.luau.
local serde = require("@lune/serde")
local assert = require("./assert")
local savefiles = require("./savefiles")
local ByteArrayInputStream = require("../src/core/java/ByteArrayInputStream")
local ByteArrayOutputStream = require("../src/core/java/ByteArrayOutputStream")
local DataAssetCache = require("../src/core/mod/DataAssetCache")
local DataInputStream = require("../src/core/java/DataInputStream")
local DataOutputStream = require("../src/core/java/DataOutputStream")
local Fi = require("../src/core/arc/files/Fi")
local JavaString = require("../src/core/java/JavaString")
local NetClient = require("../src/core/core/NetClient") :: any
local NetworkIO = require("../src/core/net/NetworkIO")
local Player = require("../src/core/entities/Player") :: any
local SaveIO = require("../src/core/io/SaveIO")
local Vars: any = require("../src/core/Vars")
local WorldPack = require("../src/net/WorldPack")

local sentworlds = {}

-- What a server sends a player. And that it comes back whole from the form in which a client with deltas gets it.
function sentworlds.sent(player: any): buffer
	local marks: { number } = {}
	local bytes: any = ByteArrayOutputStream.new()
	local closed = false
	function bytes.close()
		closed = true
	end
	NetworkIO.writeWorld(player, bytes, function()
		table.insert(marks, bytes:size())
	end)
	assert.equal(closed, true, "the stream is closed")
	local world = bytes:toByteArray()
	local names = WorldPack.names()
	local packed = WorldPack.pack(world, marks, function(id: number): number
		return Vars.content:block(id).size
	end, WorldPack.id(names))
	assert.truthy(packed, "the map is as writeMap writes it")
	assert.truthy(buffer.len(packed :: buffer) < buffer.len(world) - buffer.len(names), "without the names")
	assert.equal(buffer.tostring(WorldPack.unpack(packed :: buffer, names)) == buffer.tostring(world), true, "packed")
	return world
end

local function digest(bytes: buffer): { any }
	return { buffer.len(bytes), serde.hash("sha256", bytes) } :: { any }
end

-- The data patches, the rules and the rest, each as its size and SHA-256.
function sentworlds.parts(world: buffer): { any }
	local patches = ByteArrayOutputStream.new();
	(SaveIO.getSaveWriter() :: any):writeDataPatches(DataOutputStream.new(patches), false)
	local input = DataInputStream.new(ByteArrayInputStream.new(world))
	local first = buffer.create(patches:size())
	input:readFully(first)
	local rules = savefiles.ordered(input:readUTF())
	local rest = buffer.create(input:available())
	input:readFully(rest)
	return {
		digest(first),
		digest(buffer.fromstring(JavaString.getBytes(rules))),
		digest(rest),
	}
end

-- A server's own files, which it knows by their hash.
function sentworlds.cache()
	Vars.assetCacheDirectory = Fi.new("assets-by-hash")
	Vars.assetCache = DataAssetCache.new()
end

-- A client that loads it.
function sentworlds.load(seed: number, world: buffer)
	savefiles.begin(seed)
	Vars.netClient = NetClient.new()
	Vars.player = Player.create()
	Vars.player.textFadeTime = 1
	Vars.player.lastPreviewPlanGroup = 5
	NetworkIO.loadWorld(ByteArrayInputStream.new(world))
end

return sentworlds
