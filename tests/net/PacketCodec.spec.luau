--!strict
-- Rodustry: original file (GPL-3.0).
-- src/net/PacketCodec.luau against Java's packets (data/upstream/vectors/api-packets.json, from
-- tools/extract/VectorsApiPackets.java): their ids, who may be sent them, and the bytes of each, as a server and as a
-- client writes it, with a value of every type and with nulls. What is read is written again to the same bytes.
local fs = require("@lune/fs")
local json = require("../../tools/json")
local assert = require("../assert")
local BuildPlan = require("../../src/core/entities/units/BuildPlan")
local CallData = require("../../src/core/gen/CallData")
local Color = require("../../src/core/arc/graphics/Color")
local Groups: any = require("../../src/core/gen/Groups")
local IntSeq = require("../../src/core/arc/struct/IntSeq")
local Net = require("../../src/core/net/Net")
local NetClient = require("../../src/core/core/NetClient") :: any
local Num = require("../../src/core/java/Num")
local PacketCodec = require("../../src/net/PacketCodec")
local Packets = require("../../src/core/net/Packets") :: any
local Player = require("../../src/core/entities/Player") :: any
local Point2 = require("../../src/core/arc/math/geom/Point2")
local Queue = require("../../src/core/arc/struct/Queue")
local Remote = require("../../src/core/gen/Remote")
local savefiles = require("../savefiles")
local Sounds = require("../../src/core/gen/Sounds")
local Team = require("../../src/core/game/Team") :: any
local TypeIO = require("../../src/core/io/TypeIO") :: any
local UiBuilder = require("../../src/core/ui/builder/UiBuilder") :: any
local Units = require("../../src/core/entities/Units") :: any
local Vars: any = require("../../src/core/Vars")
local Vec2 = require("../../src/core/arc/math/geom/Vec2")

local function rows(): any
	return json.decode(fs.readFile("data/upstream/vectors/api-packets.json"))
end

local function content(module: string): any
	return (require :: any)(`../../src/core/content/{module}`)
end

local function hex(bytes: buffer, from: number): string
	local out = table.create(buffer.len(bytes) - from)
	for i = from, buffer.len(bytes) - 1 do
		table.insert(out, string.format("%02x", buffer.readu8(bytes, i)))
	end
	return table.concat(out)
end

local function unhex(id: number, text: string): buffer
	local bytes = buffer.create(#text // 2 + 1)
	buffer.writeu8(bytes, 0, id)
	for i = 1, #text // 2 do
		buffer.writeu8(bytes, i, tonumber(text:sub(i * 2 - 1, i * 2), 16) :: number)
	end
	return bytes
end

-- The value of the i-th parameter, from 0, by its type: VectorsApiPackets.sample.
local player: any
local SAMPLES: { [string]: (name: string, i: number) -> any }
SAMPLES = {
	boolean = function(_, i)
		return i % 2 == 1
	end,
	byte = function(_, i)
		return (i * 37 - 5 + 128) % 256 - 128
	end,
	short = function(_, i)
		return i * 1003 - 7
	end,
	int = function(_, i)
		return i * 70001 - 9
	end,
	long = function(name, i)
		if name == "time" then
			return 1700000000123
		end
		return if i % 2 == 0 then { 0x01020304, 0x85060708 } else { 0xfefdfcfb, 0x7af9f8f8 }
	end,
	float = function(_, i)
		return Num.f32(Num.f32(i * Num.f32(1.7)) - Num.f32(0.3))
	end,
	double = function(_, i)
		return i * 1.7 - 0.3
	end,
	String = function(name, i)
		return `{name} é {i}`
	end,
	Player = function()
		return player
	end,
	Unit = function()
		return Groups.unit:index(0)
	end,
	Building = function()
		return Groups.build:index(0)
	end,
	Tile = function()
		return Vars.world:tile(3, 4)
	end,
	Block = function()
		return content("Blocks").duo
	end,
	Team = function()
		return Team.crux
	end,
	Item = function()
		return content("Items").lead
	end,
	Liquid = function()
		return content("Liquids").slag
	end,
	Effect = function()
		return content("Fx").hitBulletSmall
	end,
	Color = function()
		return Color.new(0.25, 0.5, 0.75, 1)
	end,
	Sound = function()
		return Sounds.shoot
	end,
	["int[]"] = function()
		return { 1, -2, 300000 }
	end,
	["short[]"] = function()
		return { 1, -2, 30000 }
	end,
	["byte[]"] = function()
		return buffer.fromstring("\1\254\127\0")
	end,
	["String[][]"] = function()
		return { { "a", "bé" }, {}, { "c" } }
	end,
	["ItemStack[]"] = function()
		local Items = content("Items")
		return { { item = Items.copper, amount = 5 }, { item = Items.sand, amount = 70000 } }
	end,
	["LiquidStack[]"] = function()
		return { { liquid = content("Liquids").water, amount = 1.5 } }
	end,
	Vec2 = function()
		return Vec2.new(1.5, -2.25)
	end,
	IntSeq = function()
		return IntSeq.with(5, -6)
	end,
	Rules = function()
		local rules = (require :: any)("../../src/core/game/Rules").new()
		rules.waveSpacing, rules.pvp = 123, true
		return rules
	end,
	MapObjectives = function()
		local MapObjectives = (require :: any)("../../src/core/game/MapObjectives")
		local objectives = MapObjectives.new()
		objectives:add({ MapObjectives.ItemObjective.new(content("Items").lead, 40) })
		return objectives
	end,
	["MapObjectives.ObjectiveMarker"] = function()
		return (require :: any)("../../src/core/game/MapObjectives").ShapeMarker.new(8, 16, 3, 45)
	end,
	LMarkerControl = function()
		return (require :: any)("../../src/core/logic/LMarkerControl").pos
	end,
	["Packets.KickReason"] = function()
		return Packets.KickReason.vote
	end,
	["Packets.AdminAction"] = function()
		return Packets.AdminAction.trace
	end,
	UnitType = function()
		return content("UnitTypes").mono
	end,
	UnitCommand = function()
		return (require :: any)("../../src/core/ai/UnitCommand").rebuildCommand
	end,
	UnitStance = function()
		return (require :: any)("../../src/core/ai/UnitStance").holdFire
	end,
	["Units.UnitSyncContainer"] = function()
		return Units.UnitSyncContainer.new(Groups.unit:index(0))
	end,
	Weather = function()
		return content("Weathers").snow
	end,
	BulletType = function()
		return Vars.content:getByID((require :: any)("../../src/core/ctype/ContentType").bullet, 3)
	end,
	Content = function()
		return content("Blocks").router
	end,
	["Administration.TraceInfo"] = function()
		return (require :: any)("../../src/core/net/Administration").TraceInfo.new(
			"1.2.3.4",
			"id",
			"en",
			true,
			false,
			7,
			8,
			{ "1.2.3.4" },
			{ "a", "b" }
		)
	end,
	MenuResult = function()
		local result = (require :: any)("../../src/core/ui/builder/MenuResult").new("ok")
		result.tokenHi, result.tokenLo = 0x01020304, 0x85060708
		result.values:put("slider", 1.5)
		return result
	end,
	["UiBuilder.NodeBuilder<?>"] = function()
		return UiBuilder.label("text"):id("one")
	end,
	["TypeIO.ClientBuildPlans"] = function()
		local plans = TypeIO.ClientBuildPlans.new()
		plans:add(BuildPlan.new(4, 5, 1, content("Blocks").conveyor))
		return plans
	end,
	["Queue<BuildPlan>"] = function()
		local plans = Queue.new()
		plans:add(BuildPlan.new(4, 5, 1, content("Blocks").sorter, content("Items").sand))
		plans:add(BuildPlan.new(6, 7))
		return plans
	end,
	Object = function(_, i)
		return ({ content("Items").sand, "text", 5, Point2.new(1, -2) } :: { any })[i % 5 + 1]
	end,
}
SAMPLES.Itemsc = SAMPLES.Unit

local NULLABLE =
	{ String = true, Unit = true, Building = true, Tile = true, Object = true, Player = true } :: { [string]: boolean }

-- A scene with a player, and Vars.net as a server's or a client's.
local role = { server = false }
local function scene()
	Vars.net = Net.new()
	Vars.net.server = function(): boolean
		return role.server
	end
	Vars.net.client = function(): boolean
		return not role.server
	end
	savefiles.scene(2)
	Vars.netClient = NetClient.new()
	player = Player.create()
	player.name = "someone"
	player:setTeam(Team.sharded)
	player:add()
end

-- Java's rows, and each one's call: fn(id, row, call, overload, its parameters as { type, name }).
local function eachCall(fn: (number, any, string, number, { { string } }) -> ())
	local seen = 0
	for i, row in rows() do
		local class, digits = string.match(row[1], "^(%w+)CallPacket(%d*)$")
		if class == nil then
			continue
		end
		local call = string.lower(string.sub(class, 1, 1)) .. string.sub(class, 2)
		local overload = tonumber(digits) or 1
		for _, data in CallData[call] do
			if data.packet == overload then
				local params = {}
				for k, param in data.params do
					params[k] = string.split(param, " ")
				end
				fn(i - 1, row, call, overload, params)
				seen += 1
				break
			end
		end
	end
	assert.equal(seen, 166)
end

local function filled(call: string, overload: number, params: { { string } }, nulls: boolean): any
	local packet: any = { call = call, overload = overload }
	for i, param in params do
		if not (nulls and NULLABLE[param[1]]) then
			local sample = SAMPLES[param[1]] or error(`no sample of {param[1]}`)
			packet[param[2]] = sample(param[2], i - 1)
		end
	end
	return packet
end

return savefiles.inGame({
	["the ids, the priorities and who may be sent each are Java's"] = function()
		local names = PacketCodec.names()
		for i, row in rows() do
			assert.equal(names[i], row[1])
		end
		eachCall(function(_, row, call, overload)
			local packet = { call = call, overload = overload }
			assert.equal(
				{ Remote.allow(packet, true), Remote.allow(packet, false), Remote.priority(packet) } :: { any },
				{ row[2], row[3], row[4] } :: { any },
				row[1]
			)
		end)
	end,

	["each packet's bytes are Java's, and what is read of them is written the same"] = function()
		scene()
		local wrong: { string } = {}
		eachCall(function(id, row, call, overload, params)
			for k = 5, #row do
				local server = k % 2 == 1
				role.server = server
				local label = `{row[1]}, {if server then "a server" else "a client"}{if k > 6 then ", nulls" else ""}`
				local ok, bytes: any = pcall(PacketCodec.write, filled(call, overload, params, k > 6), server)
				if not ok or buffer.readu8(bytes, 0) ~= id or hex(bytes, 1) ~= row[k] then
					table.insert(wrong, `{label}: {if ok then hex(bytes, 1) else bytes}, Java's {row[k]}`)
					continue
				end
				-- The other side reads it, if it may.
				if not row[if server then 3 else 2] then
					assert.equal(PacketCodec.read(bytes, server), nil, label)
					continue
				end
				role.server = not server
				local packet = PacketCodec.read(bytes, server)
				local read, thrown: any = pcall(packet.handled, packet)
				role.server = server
				if packet.sound ~= nil or call == "unitSpawn" then
					-- Only a game that has loaded its sounds knows them by id, and a synced unit goes into the world.
					assert.truthy(rawequal(packet.sound or Sounds.none, Sounds.none), label)
					continue
				end
				local again: any = thrown
				if read then
					read, again = pcall(PacketCodec.write, packet, server)
				end
				if not read or hex(again, 1) ~= row[k] then
					table.insert(wrong, `{label}: read and written {if read then hex(again, 1) else again}, {row[k]}`)
				end
			end
		end)
		assert.none(wrong, "packets")
	end,

	["a stream is its kind and its bytes, and only a server's"] = function()
		local data = PacketCodec.writeStream(Packets.WorldStream, buffer.fromstring("abc"))
		assert.equal(buffer.tostring(data), "\2abc")
		local packet = PacketCodec.read(data, true)
		assert.truthy(rawequal(packet.kind, Packets.WorldStream))
		assert.equal(packet.stream:read(), string.byte("a"))
		assert.equal(PacketCodec.read(data, false), nil)
	end,

	["bytes that are no packet are nil, and a packet cut short fails as it is handled"] = function()
		for _, bytes in { "", "\0", "\1", "\3", "\173", "\255" } do
			assert.equal(PacketCodec.read(buffer.fromstring(bytes), true), nil)
			assert.equal(PacketCodec.read(buffer.fromstring(bytes), false), nil)
		end
		local data = PacketCodec.write({ call = "ping", time = 5 }, false)
		local cut = buffer.create(buffer.len(data) - 1)
		buffer.copy(cut, 0, data, 0, buffer.len(cut))
		local packet = PacketCodec.read(cut, false)
		assert.equal(packet.call, "ping")
		assert.errors(function()
			packet:handled()
		end)
	end,
})
