--!strict
-- Rodustry: original file (GPL-3.0).
-- NetworkIO's worlds against Java's: what a server writes for a player who joins, and what a client makes of it, on the
-- worlds tests/savefiles.luau makes from a seed. data/upstream/vectors/save-worlds.json, from
-- tools/extract/VectorsSavesWorlds.java. What it sends of the assets is NetServer.spec's.
local serde = require("@lune/serde")
local assert = require("../../assert")
local savefiles = require("../../savefiles")
local Administration = require("../../../src/core/net/Administration")
local Blocks = require("../../../src/core/content/Blocks") :: any
local BundleAsset = require("../../../src/core/mod/data/BundleAsset")
local ByteArrayInputStream = require("../../../src/core/java/ByteArrayInputStream")
local ByteArrayOutputStream = require("../../../src/core/java/ByteArrayOutputStream")
local ByteBuffer = require("../../../src/core/java/ByteBuffer")
local Core: any = require("../../../src/core/arc/Core")
local DataAssetCache = require("../../../src/core/mod/DataAssetCache")
local DataInputStream = require("../../../src/core/java/DataInputStream")
local DataOutputStream = require("../../../src/core/java/DataOutputStream")
local Fi = require("../../../src/core/arc/files/Fi")
local Gamemode = require("../../../src/core/game/Gamemode") :: any
local GlobalVars = require("../../../src/core/logic/GlobalVars")
local Groups: any = require("../../../src/core/gen/Groups")
local Host = require("../../../src/core/net/Host")
local JavaString = require("../../../src/core/java/JavaString")
local JsonIO = require("../../../src/core/io/JsonIO") :: any
local Long = require("../../../src/core/java/Long")
local Map = require("../../../src/core/maps/Map")
local NetClient = require("../../../src/core/core/NetClient") :: any
local NetworkIO = require("../../../src/core/net/NetworkIO")
local Num = require("../../../src/core/java/Num")
local Planets = require("../../../src/core/content/Planets") :: any
local Player = require("../../../src/core/entities/Player") :: any
local Rules = require("../../../src/core/game/Rules") :: any
local SaveIO = require("../../../src/core/io/SaveIO")
local SaveVersion = require("../../../src/core/io/SaveVersion") :: any
local Settings = require("../../../src/core/arc/Settings")
local StringMap = require("../../../src/core/arc/struct/StringMap")
local Team = require("../../../src/core/game/Team") :: any
local Time = require("../../../src/core/arc/util/Time")
local Vars: any = require("../../../src/core/Vars")
local Version = require("../../../src/core/core/Version")

local same = savefiles.same

local function sent(player: any): buffer
	local bytes: any = ByteArrayOutputStream.new()
	local closed = false
	function bytes.close()
		closed = true
	end
	NetworkIO.writeWorld(player, bytes)
	assert.equal(closed, true, "the stream is closed")
	return bytes:toByteArray()
end

local function digest(bytes: buffer): { any }
	return { buffer.len(bytes), serde.hash("sha256", bytes) } :: { any }
end

-- The data patches, the rules and the rest, each as its size and SHA-256.
local function parts(world: buffer): { any }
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
local function cache()
	Vars.assetCacheDirectory = Fi.new("assets-by-hash")
	Vars.assetCache = DataAssetCache.new()
end

-- A scene, with a player in it for whom the world is written.
local function scene(seed: number): any
	savefiles.scene(seed)
	-- a sector's world has the campaign's research with it, and only that
	if seed % 5 == 1 then
		Vars.state.rules.sector = Planets.serpulo.sectors:get(15)
		Vars.state.rules.researched:add(Blocks.stone)
	end
	-- an asset that is kept by its hash is sent as that
	if seed % 6 == 2 then
		local bundle = BundleAsset.new() :: any
		bundle:setPath("bundle.properties")
		bundle:updateData(buffer.fromstring(`world = {seed}\n`))
		Vars.state.data:getAllAssets():add(bundle)
	end
	local hi, lo = Long.fromNumber(seed * 1234567890123)
	local hi1, lo1 = Long.fromNumber(-seed - 1)
	GlobalVars.rand:setState(hi, lo, hi1, lo1)
	local player = Player.create()
	player.name = "Player é " .. seed
	player.color:set(seed / 31, 0.5, 0.25, 1)
	player.admin = seed % 3 == 0
	player:setTeam(Team.all[1 + seed % 4 + 1])
	player.mouseX = Num.f32(seed * Num.f32(1.7))
	player.shooting = seed % 2 == 1
	player:add()
	if seed % 4 < 2 then
		player:setUnit(Groups.unit:index(seed % Groups.unit:size()))
	end
	return player
end

local function load(seed: number, world: buffer)
	savefiles.begin(seed)
	Vars.netClient = NetClient.new()
	Vars.player = Player.create()
	Vars.player.textFadeTime = 1
	Vars.player.lastPreviewPlanGroup = 5
	NetworkIO.loadWorld(ByteArrayInputStream.new(world))
end

local function hex(bytes: buffer, count: number): string
	local out = table.create(count)
	for i = 0, count - 1 do
		out[i + 1] = string.format("%02x", buffer.readu8(bytes, i))
	end
	return table.concat(out)
end

local function unhex(text: string): buffer
	local bytes = buffer.create(#text // 2)
	for i = 0, #text // 2 - 1 do
		buffer.writeu8(bytes, i, tonumber(text:sub(i * 2 + 1, i * 2 + 2), 16) :: number)
	end
	return bytes
end

local FIELDS = {
	"ping",
	"name",
	"address",
	"port",
	"mapname",
	"wave",
	"players",
	"version",
	"versionType",
	"mode",
	"playerLimit",
	"description",
	"modeName",
}

-- What a client reads of an answer, or throws, against Java's.
local function answer(bytes: buffer, want: any, label: string)
	local ok, host: any = (pcall :: any)(
		NetworkIO.readServerData,
		buffer.len(bytes),
		"10.0.0.1",
		ByteBuffer.wrap(bytes)
	)
	if type(want) == "string" or not ok then
		assert.equal(if ok then "none" else savefiles.causes(host), want, label)
		return
	end
	for i, field in FIELDS do
		local value = if field == "mode" then host.mode.name else host[field]
		assert.equal(value, want[i], `{label}: {field}`)
	end
end

return savefiles.inGame({
	["a server says what it is as Java does, and a client reads it"] = function()
		local vectors = savefiles.vectors("worlds")
		assert.equal(#vectors.servers, 40)
		local headless, build, type_ = Vars.headless, Version.build, Version.type
		local before, settings = Core.settings, Settings.new()
		for i, row in vectors.servers do
			local label = `server {i - 1}`
			savefiles.begin(i - 1)
			Core.settings = settings
			Vars.netServer = { admins = Administration.new() }
			Version.build, Version.type = row.build, row.type
			Vars.state.rules = Rules.new()
			Gamemode[row.mode]:apply(Vars.state.rules)
			Vars.state.rules.modeName = row.modeName
			Vars.state.map = Map.new(StringMap.of("name", row.map))
			Vars.state.wave = row.wave
			Administration.Config.serverName:set(row.name)
			Administration.Config.desc:set(row.desc)
			Vars.netServer.admins:setPlayerLimit(row.limit)
			for key, value in { totalPlayers = row.total or false, port = row.port or false } :: { [string]: any } do
				if value then
					settings:put(key, value)
				else
					settings:remove(key)
				end
			end
			for _ = 1, row.players do
				Player.create():add()
			end
			Vars.player = Player.create()
			Vars.player.name = row.player
			Vars.headless = row.headless
			local ok, out: any = pcall(NetworkIO.writeServerData)
			Vars.headless, Version.build, Version.type = headless, build, type_
			Groups.clear()
			Vars.netServer, Vars.player = nil, nil
			Core.settings = before
			assert.equal(ok, true, `{label}: {out}`)
			assert.equal(buffer.len(out:array()), row.capacity, label)
			assert.equal(hex(out:array(), out:position()), row.bytes, label)
			answer(unhex(row.bytes), row.host, label)
		end
	end,

	["an answer that is damaged reads as in Java"] = function()
		local vectors = savefiles.vectors("worlds").answers
		assert.equal(#vectors, 160)
		for i, row in vectors do
			answer(unhex(row[1]), row[2], `answer {i}`)
		end
		local host = Host.newDefault(1, "a", "b", "c", 2, 3, 4, "d", Gamemode.pvp, 5, "e", nil)
		assert.equal({ host.port, host.mapname, host.wave } :: { any }, { Vars.port, "c", 2 } :: { any })
	end,

	["a server sends a world as Java does, and a client loads it as Java's does"] = function()
		local vectors = savefiles.vectors("worlds").worlds
		assert.equal(#vectors, 24)
		local before = Core.settings
		cache()
		local ran, read = 0, { sent = 0, here = 0 }
		SaveVersion.addCustomChunk("rodustry-sent", {
			write = function(_: any, stream: any)
				stream:writeInt(Vars.state.wave)
			end,
			read = function(_: any, stream: any)
				read.sent = stream:readInt()
			end,
		})
		SaveVersion.addCustomChunk("rodustry-local", {
			write = function(_: any, stream: any)
				stream:writeInt(-1)
			end,
			read = function(_: any, stream: any)
				read.here = stream:readInt()
			end,
			writeNet = function(): boolean
				return false
			end,
		})
		for i, row in vectors do
			local seed = i - 1
			local world = sent(scene(seed))
			assert.equal(parts(world), row.sent, `world {seed}: sent`)
			ran, read.sent, read.here = 0, 0, 0
			Time.run(0, function()
				ran += 1
			end)
			load(seed, world)
			Time.update()
			local bits = buffer.create(4)
			buffer.writef32(bits, 0, Vars.player.textFadeTime)
			assert.equal(
				`{ran} {read.sent} {read.here} {buffer.readi32(bits, 0)} {Vars.player.lastPreviewPlanGroup}`,
				row.rest,
				`world {seed}: the rest`
			)
			assert.equal(Vars.state.rules.sector ~= nil, seed % 5 == 1, `world {seed}: its sector`)
			-- Saving a sector's world keeps the sector's info in the settings.
			Core.settings = Settings.new()
			Core.settings:setJson(JsonIO.json)
			same(savefiles.written(), row.loaded, `world {seed}: loaded`)
			Core.settings = before
			local p = Vars.player
			local unit = p.unit
			buffer.writef32(bits, 0, p.mouseX)
			assert.equal(
				table.concat({
					p.id,
					p.name,
					p.color:toString(),
					tostring(p.admin),
					p.team.id,
					tostring(p.shooting),
					buffer.readi32(bits, 0),
					if unit == nil then "none" else `{unit.id} {unit.type:toString()}`,
					tostring(p:isAdded()),
				}, " "),
				row.player,
				`world {seed}: the player`
			)
			local used = 0
			for id = 0, 1999 do
				if Vars.netClient:isEntityUsed(id) then
					used += 1
				end
			end
			assert.equal(used, row.used, `world {seed}: the ids that are used`)
			assert.equal(parts(sent(p)), row.again, `world {seed}: sent again`)
			Vars.netClient, Vars.player = nil, nil
		end
		SaveVersion.customChunks:clear()
	end,

	["a world that is cut short throws as in Java"] = function()
		local vectors = savefiles.vectors("worlds").cut
		assert.equal(#vectors, 40)
		cache()
		for i, row in vectors do
			local world = sent(scene(row[1]))
			local short = buffer.create(row[2])
			buffer.copy(short, 0, world, 0, row[2])
			local ok, thrown = pcall(load, row[1], short)
			assert.equal(if ok then "null" else savefiles.causes(thrown), row[3], `{i}: world {row[1]}, {row[2]} bytes`)
			assert.equal(Vars.content.temporaryMapper, nil, `{i}: the mapper is gone`)
			Vars.netClient, Vars.player = nil, nil
		end
	end,
})
