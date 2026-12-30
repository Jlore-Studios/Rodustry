--!strict
-- Rodustry: original file (GPL-3.0).
-- The client's end of the game's network (roblox/client/host/Outbox and HostNet), against the server's: what the game's
-- client calls becomes an intent, and the API's world makes the very same call of it.

local assert = require("../assert")
local host = require("./host")
local keep = require("../keep")
local Api = require("../../src/api")
local Asks = require("../../src/view/Asks") :: any
local BuildPlan = require("../../src/core/entities/units/BuildPlan") :: any
local ByteArrayInputStream = require("../../src/core/java/ByteArrayInputStream") :: any
local ByteArrayOutputStream = require("../../src/core/java/ByteArrayOutputStream") :: any
local Call = require("../../src/core/gen/Call") :: any
local CallData = require("../../src/core/gen/CallData") :: any
local Core = require("../../src/core/arc/Core") :: any
local DataInputStream = require("../../src/core/java/DataInputStream") :: any
local DataOutputStream = require("../../src/core/java/DataOutputStream") :: any
local EntityDeltas = require("../../src/net/EntityDeltas") :: any
local EntityIO = require("../../src/core/entities/EntityIO") :: any
local Groups = require("../../src/core/gen/Groups") :: any
local Intake = require("../../src/net/Intake") :: any
local JavaArray = require("../../src/core/java/JavaArray") :: any
local Log = require("../../src/core/arc/util/Log") :: any
local MenuResult = require("../../src/core/ui/builder/MenuResult") :: any
local Net = require("../../src/core/net/Net") :: any
local Packets = require("../../src/core/net/Packets") :: any
local NetClient = require("../../src/core/core/NetClient") :: any
local NetworkIO = require("../../src/core/net/NetworkIO") :: any
local Num = require("../../src/core/java/Num")
local PacketCodec = require("../../src/net/PacketCodec") :: any
local Point2 = require("../../src/core/arc/math/geom/Point2") :: any
local Queue = require("../../src/core/arc/struct/Queue") :: any
local Reads = require("../../src/core/arc/util/io/Reads") :: any
local Remote = require("../../src/core/gen/Remote") :: any
local Team = require("../../src/core/game/Team") :: any
local Time = require("../../src/core/arc/util/Time") :: any
local TypeIO = require("../../src/core/io/TypeIO") :: any
local UnitTypes = require("../../src/core/content/UnitTypes") :: any
local Vars = require("../../src/core/Vars") :: any
local Version = require("../../src/core/core/Version") :: any
local Vec2 = require("../../src/core/arc/math/geom/Vec2") :: any
local Writes = require("../../src/core/arc/util/io/Writes") :: any

-- Whether the server says that it is making a world.
local making = false
-- Whether it has yet to say if the player may enter.
local held = false

type Setup = { world: any, client: any, sent: { any }, unit: any, roblox: any, say: (data: buffer) -> () }

-- What the server says is between two snapshots.
local interval = 200

-- A world with a player in it, "a", and the client's end, whose intents land in `sent`.
local function setup(body: (it: Setup) -> ())
	local world = Api.createWorld({
		map = {
			width = 50,
			height = 50,
			blocks = {
				{ block = "core-shard", x = 10, y = 10 },
				{ block = "sorter", x = 14, y = 10 },
				{ block = "conveyor", x = 16, y = 10 },
				{ block = "duo", x = 18, y = 10 },
			},
		},
	})
	local server = Vars.net
	local handle = Remote.handleServer
	local ok, err = xpcall(function()
		assert.equal({ world:join({ id = "a", name = "Ana" }) }, { true })
		world:step(1)
		local roblox = host.new()
		roblox.services.Players = {
			MaxPlayers = 12,
			GetPlayers = function(_self: any): { any }
				return { "one", "two" }
			end,
			LocalPlayer = {
				GetNetworkPing = function(): number
					return 0.0626
				end,
			},
		}
		local sent, about = {}, nil :: buffer?
		local provider = roblox.load("roblox/client/host/HostNet").new({
			enter = function(_self: any, as: any)
				table.insert(sent, { type = "enter", as = as })
			end,
			leave = function(_self: any)
				table.insert(sent, { type = "leave" })
			end,
			send = function(_self: any, intent: any)
				table.insert(sent, intent)
			end,
			about = function(_self: any): buffer?
				return about
			end,
			interval = function(_self: any): number
				return interval
			end,
			making = function(_self: any): boolean
				return making
			end,
			held = function(_self: any): boolean
				return held
			end,
		})
		body({
			say = function(data: buffer)
				about = data
			end,
			world = world,
			client = provider,
			sent = sent,
			unit = Groups.unit:getByID(world:players()[1].unit),
			roblox = roblox,
		})
	end, debug.traceback)
	Vars.net = server
	Remote.handleServer = handle
	world:close()
	if not ok then
		error(err, 0)
	end
end

-- Runs with the world's Vars as a client's.
local function asClient(it: Setup, run: () -> ())
	local server, player, netClient = Vars.net, Vars.player, Vars.netClient
	Vars.net = Net.new(it.client)
	Vars.player = it.unit:getPlayer()
	Vars.net:connect("", 0, function() end)
	local ok, err = pcall(run)
	Vars.net, Vars.player, Vars.netClient = server, player, netClient
	if not ok then
		error(err, 0)
	end
end

local function item(name: string): any
	return Vars.content:item(name)
end

local function queue(...: any): any
	local out = Queue.new()
	for _, plan in { ... } do
		out:add(plan)
	end
	return out
end

local function planText(plan: any): string
	local config = plan.config
	return `{plan.x} {plan.y} {plan.rotation} {plan.block and plan.block.name} {plan.breaking} {config}`
end

return keep({ Core, EntityIO, Time, Vars }, {
	["a player's own game can't be hosted"] = function()
		setup(function(it)
			assert.equal(Net.new(it.client):canHost(), false)
		end)
	end,

	["the server makes the call the client did"] = function()
		setup(function(it)
			local dagger = UnitTypes.dagger:spawn(Team.sharded, 100, 100)
			local crux = UnitTypes.dagger:spawn(Team.crux, 200, 200)
			it.world:step(60)
			local build, tile = Vars.world:build(14, 10), Vars.world:tile(3, 4)
			local move, stop = Vars.content:unitCommand("move"), Vars.content:unitStance("stop")
			local ana = it.unit:getPlayer()
			ana.admin = true
			local calls: { any } = {
				{ call = "adminRequest", other = ana, action = Packets.AdminAction.wave },
				{ call = "adminRequest", other = ana, action = Packets.AdminAction.switchTeam, params = Team.crux },
				{ call = "buildingControlSelect", build = build },
				{ call = "commandBuilding", buildings = { build:pos() }, target = Vec2.new(1.5, -2) },
				{ call = "deletePlans", positions = { Point2.pack(1, 2), Point2.pack(49, 4) } },
				{ call = "dropItem", angle = 12.5 },
				{ call = "pingLocation", x = 1.5, y = 2.5, text = "here" },
				{ call = "pingLocation", x = 1.5, y = 2.5 },
				{ call = "requestItem", build = build, item = item("copper"), amount = 7 },
				{ call = "rotateBlock", build = build, direction = false },
				{ call = "sendChatMessage", message = "héllo" },
				{ call = "setUnitCommand", unitIds = { dagger.id, crux.id }, command = move },
				{ call = "setUnitStance", unitIds = { dagger.id }, stance = stop, enable = false },
				{ call = "tileTap", tile = tile },
				{ call = "transferInventory", build = build },
				{ call = "unitClear" },
				{ call = "unitControl", unit = dagger },
				{ call = "unitControl", unit = Vars.world:build(18, 10):unit() },
				{
					call = "commandUnits",
					unitIds = { dagger.id },
					unitTarget = crux,
					queueCommand = true,
					finalBatch = true,
				},
				{
					call = "commandUnits",
					unitIds = { 1, 2 },
					buildTarget = build,
					queueCommand = false,
					finalBatch = true,
				},
			}
			for _, value in
				{
					"text",
					"",
					5,
					-3,
					true,
					false,
					item("sand"),
					Vars.content:liquid("water"),
					Vars.content:block("duo"),
					UnitTypes.flare,
					move,
					Point2.new(3, -4),
					buffer.fromstring("abc"),
				} :: { any }
			do
				table.insert(calls, { call = "tileConfig", build = build, value = value })
			end
			table.insert(calls, { call = "tileConfig", build = build })

			it.client.connected = true
			local named = {}
			for _, call in calls do
				named[call.call] = true
				local got: any = nil
				Remote.handleServer = function(packet: any)
					got = packet
					-- What the server would have answered, so that no refusal follows.
					Vars.net.provider.sent += 2
				end
				table.clear(it.sent)
				it.client:sendClient(call, true)
				assert.equal(#it.sent, 1, call.call)
				local ok, why = it.world:apply("a", it.sent[1])
				assert.truthy(ok, `{call.call}: {why}`)
				for key, value in call do
					local other = got[key]
					if type(value) == "buffer" then
						assert.equal(buffer.tostring(other), buffer.tostring(value))
					elseif getmetatable(value) == Point2 or getmetatable(value) == Vec2 then
						assert.truthy(getmetatable(other) == getmetatable(value))
						assert.equal({ other.x, other.y }, { value.x, value.y })
					elseif type(value) == "table" and getmetatable(value) == nil then
						assert.equal(other, value, `{call.call}.{key}`)
					else
						assert.truthy(rawequal(other, value), `{call.call}.{key}`)
					end
				end
				for key in got do
					assert.truthy(call[key] ~= nil, `{call.call} got a {key}`)
				end
			end
			-- The rest have cases of their own, need a unit that carries, or wait for the API.
			local apart = {
				"clientPlanSnapshot",
				"clientSnapshot",
				"menuBuilderChoose",
				"requestBuildPayload",
				"requestDropPayload",
				"requestUnitPayload",
			}
			for _, name in apart do
				assert.truthy(CallData[name] ~= nil and not named[name], name)
			end
		end)
	end,

	["points are a list, and what no block is set to is an error"] = function()
		setup(function(it)
			it.client.connected = true
			local build = Vars.world:build(14, 10)
			local function told(value: any): any
				it.client:sendClient({ call = "tileConfig", build = build, value = value }, true)
				return table.remove(it.sent).value
			end
			assert.equal(
				told({ Point2.new(1, 2), Point2.new(-1, 0) }),
				{ points = { { x = 1, y = 2 }, { x = -1, y = 0 } } }
			)
			assert.equal(told({}), { points = {} })
			-- as a power node says it: a Point2[], of none or of some
			assert.equal(told(JavaArray.of("Point2", {})), { points = {} })
			assert.equal(told(JavaArray.of("Point2", { Point2.new(3, 4) })), { points = { { x = 3, y = 4 } } })
			for _, bad in
				{ 1.5, Vec2.new(1, 2), { 1, 2 }, JavaArray.of("int", {}), Vars.content:weathers():first() } :: { any }
			do
				assert.errors(function()
					told(bad)
				end, "no intent has a config")
			end
		end)
	end,

	["a snapshot is the player's own, plans and all"] = function()
		setup(function(it)
			local plans = queue(
				BuildPlan.new(20, 20, 3, Vars.content:block("sorter"), item("lead")),
				BuildPlan.new(16, 10),
				BuildPlan.new(60, 10, 0, Vars.content:block("duo")),
				BuildPlan.new(22, 20, 5, Vars.content:block("conveyor"))
			)
			local packet: any = { call = "clientSnapshot", snapshotID = 4, unitID = 99, dead = true, plans = plans }
			for i, name in
				{
					"x",
					"y",
					"pointerX",
					"pointerY",
					"rotation",
					"baseRotation",
					"xVelocity",
					"yVelocity",
					"viewX",
					"viewY",
					"viewWidth",
					"viewHeight",
				}
			do
				packet[name] = i + 0.5
			end
			packet.mining, packet.selectedBlock = Vars.world:tile(5, 6), Vars.content:block("duo")
			packet.selectedRotation, packet.boosting, packet.shooting = 2, true, false
			packet.chatting, packet.building = true, false
			local got: any
			Remote.handleServer = function(taken: any)
				got = taken
			end
			it.client.connected = true
			it.client:sendClient(packet, false)
			assert.equal({ it.world:apply("a", it.sent[1]) }, { true })
			for _, param in CallData.clientSnapshot[1].params do
				local name = string.match(param, "%S+$") :: string
				if name == "unitID" then
					assert.equal(got.unitID, it.unit.id)
				elseif name == "dead" then
					assert.equal(got.dead, false)
				elseif name ~= "snapshotID" and name ~= "plans" then
					assert.truthy(rawequal(got[name], packet[name]), name)
				end
			end
			assert.equal(got.plans.size, 3)
			assert.equal(planText(got.plans:get(0)), planText(plans:get(0)))
			assert.equal(planText(got.plans:get(1)), planText(plans:get(1)))
			assert.equal({ got.plans:get(2).x, got.plans:get(2).rotation }, { 22, 1 })

			-- No more than TypeIO sends.
			local many = Queue.new()
			for i = 0, 29 do
				many:add(BuildPlan.new(i, 0, 0, Vars.content:block("duo")))
			end
			packet.plans = many
			it.client:sendClient(packet, false)
			assert.equal(#it.sent[2].plans, 20)
			assert.equal({ it.world:apply("a", it.sent[2]) }, { true })
		end)
	end,

	["the plans the others see go when they change"] = function()
		setup(function(it)
			it.client.connected = true
			local group = 0
			-- As NetClient has them, with the ping that comes after.
			local function shows(...: { any })
				group += 1
				for _, plans in { ... } do
					local seq = TypeIO.ClientBuildPlans.new()
					for _, plan in plans do
						seq:add(plan)
					end
					it.client:sendClient({ call = "clientPlanSnapshot", groupId = group, plans = seq }, false)
				end
				if #{ ... } == 0 then
					it.client:sendClient({ call = "clientPlanSnapshot", groupId = group }, false)
				end
				it.client:sendClient({ call = "requestWorld" }, true)
				local sent = table.clone(it.sent)
				table.clear(it.sent)
				for _, intent in sent do
					assert.equal({ it.world:apply("a", intent) }, { true })
				end
				return sent
			end
			local sorter, message = Vars.content:block("sorter"), Vars.content:block("message")
			local first = BuildPlan.new(3, 4, 0, sorter, item("lead"))
			assert.equal(#shows(), 0)
			assert.equal(
				shows({ first }, { BuildPlan.new(5, 4, 5, message, "words"), BuildPlan.new(-1, 4, 0, sorter) }),
				{
					{
						type = "clientPlanSnapshot",
						groupId = 2,
						plans = { { x = 3, y = 4, block = "sorter", rotation = 0, config = { item = "lead" } } },
					},
					{
						type = "clientPlanSnapshot",
						groupId = 2,
						plans = { { x = 5, y = 4, block = "message", rotation = 0 } },
					},
				} :: { any }
			)
			it.world:step(7)
			assert.equal(it.unit:getPlayer():getPreviewPlans().size, 2)
			assert.equal(#shows({ first }, { BuildPlan.new(5, 4, 5, message, "others") }), 0)
			first.config = item("sand")
			assert.equal(#shows({ first }, { BuildPlan.new(5, 4, 5, message) }), 2)
			assert.equal(#shows(), 1)
			assert.equal(#shows(), 0)
			it.world:step(7)
			assert.equal(it.unit:getPlayer():getPreviewPlans().size, 0)

			-- A new world hasn't heard of them.
			assert.equal(#shows({ first }), 1)
			it.client:sendClient({ call = "connectConfirm" }, true)
			table.clear(it.sent)
			assert.equal(#shows({ first }), 1)

			-- No more than the server has room for.
			local lots = {}
			for i = 1, 75 do
				lots[i] = BuildPlan.new(i % 50, i // 50, 0, sorter)
			end
			local sent = shows(lots, lots, lots, { first }, lots, lots)
			local counts = {}
			for i, intent in sent do
				counts[i] = #intent.plans
			end
			assert.equal(counts, { 75, 75, 75, 1, 74, 0 })
		end)
	end,

	["what was chosen in a menu comes as it was"] = function()
		setup(function(it)
			local got: any
			Remote.handleServer = function(packet: any)
				got = packet
			end
			it.client.connected = true
			local result = MenuResult.new("buy")
			result.tokenHi, result.tokenLo = 7, 4000000000
			result.values:put("name", "x")
			result.values:put("count", 2.5)
			result.values:put("on", false)
			it.client:sendClient({ call = "menuBuilderChoose", menuId = 3, results = result }, true)
			assert.equal({ it.world:apply("a", it.sent[1]) }, { true })
			assert.equal({ got.menuId, got.results:toString() }, { 3, result:toString() } :: { any })
			-- Closed.
			it.client:sendClient({ call = "menuBuilderChoose", menuId = 3, results = MenuResult.new() }, true)
			assert.equal({ it.world:apply("a", it.sent[2]) }, { true })
			assert.truthy(got.results:wasCancelled())
		end)
	end,

	["a command in batches is one"] = function()
		setup(function(it)
			it.client.connected = true
			local function batch(from: number, to: number, last: boolean)
				local ids = {}
				for id = from, to do
					table.insert(ids, id)
				end
				it.client:sendClient({
					call = "commandUnits",
					unitIds = ids,
					posTarget = Vec2.new(8, 16),
					queueCommand = false,
					finalBatch = last,
				}, true)
			end
			batch(1, 200, false)
			batch(201, 400, false)
			assert.equal(#it.sent, 0)
			batch(401, 450, true)
			assert.equal(#it.sent, 1)
			assert.equal({ #it.sent[1].unitIds, it.sent[1].unitIds[450] }, { 450, 450 })
			assert.equal(it.sent[1].posTarget, { x = 8, y = 16 })
			assert.equal({ it.world:apply("a", it.sent[1]) }, { true })
			-- The next one starts anew, and one of too many is cut.
			batch(1, 1500, true)
			assert.equal({ #it.sent, #it.sent[2].unitIds, #it.sent[3].unitIds }, { 3, 1000, 500 })
			assert.equal(it.sent[3].unitIds[1], 1001)
			assert.equal({ it.world:apply("a", it.sent[2]) }, { true })
		end)
	end,

	["the game's own calls reach the world"] = function()
		setup(function(it)
			local conveyor, sorter = Vars.world:build(16, 10), Vars.world:build(14, 10)
			assert.equal(conveyor.rotation, 0)
			local logger, warned = Log.logger, {}
			Log.logger = function(_level: any, text: string)
				table.insert(warned, text)
			end
			local ok, err = pcall(asClient, it, function()
				Call.rotateBlock(Vars.player, conveyor, true)
				Call.unitClear(Vars.player)
				Call.sendChatMessage("hi")
				Call.connectConfirm()
				Call.requestWorld()
				Call.requestBlockSnapshot(sorter:pos())
				Call.serverPacketReliable("a", "b")
				Call.serverPacketReliable("a", "b")
			end)
			Log.logger = logger
			if not ok then
				error(err, 0)
			end
			assert.equal(#warned, 1)
			local types = {}
			for _, intent in it.sent do
				table.insert(types, intent.type)
			end
			assert.equal(
				types,
				{ "rotateBlock", "unitClear", "sendChatMessage", "connectConfirm", "requestBlockSnapshot" }
			)
			assert.equal(it.sent[4], { type = "connectConfirm" })
			assert.equal(it.sent[5], { type = "requestBlockSnapshot", pos = { x = 14, y = 10 } })
			assert.equal({ it.world:apply("a", it.sent[1]) }, { true })
			assert.equal(conveyor.rotation, 1)
			assert.truthy(sorter:isValid())
		end)
	end,

	["what a client asks of the buildings that come to its view reaches the world"] = function()
		setup(function(it)
			local places = { 10 * Asks.ROW + 16 }
			asClient(it, function()
				Vars.net:send({ call = Asks.INTENT, intent = { type = Asks.INTENT, places = places } }, true)
			end)
			assert.equal(it.sent, { { type = "showBuildings", places = places } })
			-- of one with a client
			it.world:join({ id = "b", name = "Bo", client = true })
			it.world:apply("b", { type = "connectConfirm" })
			it.world:packets("b")
			assert.equal({ it.world:apply("b", it.sent[1]) }, { true })
			assert.equal(#it.world:packets("b"), 1)
		end)
	end,

	["it says which snapshots came, so that the next ones are only what has changed"] = function()
		setup(function(it)
			local world = it.world
			world:join({ id = "b", name = "Bo", client = true, deltas = true })
			world:packets("b")
			world:apply("b", { type = "connectConfirm" })
			local server, app = Vars.net, Core.app
			local posted: { () -> () }, handled, problems = {}, {}, {}
			local function frame()
				local runs = table.clone(posted)
				table.clear(posted)
				for _, run in runs do
					run()
				end
			end
			-- The snapshots of so many ticks, as the client gets them, but for those that are lost. Returns their bytes.
			local late: { buffer } = {}
			local function play(ticks: number, lost: boolean?): number
				Vars.net, Core.app = server, app
				local bytes = 0
				local packets = {}
				for _ = 1, ticks do
					world:step(1)
					for _, one in world:packets("b") do
						if not one.reliable and buffer.readu8(one.data, 0) == EntityDeltas.PACKET then
							table.insert(packets, one.data)
							bytes += buffer.len(one.data)
						end
					end
				end
				Vars.net = {
					handleClientReceived = function(_net: any, packet: any)
						table.insert(handled, packet)
					end,
					showError = function(_net: any, problem: any)
						table.insert(problems, problem:getMessage())
					end,
				}
				Core.app = {
					post = function(_app: any, run: () -> ())
						table.insert(posted, run)
					end,
				}
				for _, data in packets do
					if lost then
						table.insert(late, data)
					else
						it.client:receive(data)
					end
				end
				return bytes
			end
			local ok, err = pcall(function()
				Core.app = { post = function() end }
				it.client:connectClient("here", 1, function() end)
				local whole = play(13)
				assert.truthy(whole > 0)
				frame()
				assert.equal(#handled, 1)
				assert.equal(it.sent, {})
				frame()
				assert.equal(#it.sent, 1)
				assert.equal(it.sent[1].type, "packetsReceived")
				assert.equal(it.sent[1].ranges, { it.sent[1].ranges[1], it.sent[1].ranges[1] })
				-- Said once.
				frame()
				frame()
				assert.equal({ #it.sent, #posted }, { 1, 0 })

				-- The server is told, and the next one is a part of that.
				Vars.net, Core.app = server, app
				assert.equal({ world:apply("b", it.sent[1]) }, { true })
				local less = play(12)
				assert.truthy(less > 0 and less < whole / 2, `{less} of {whole}`)
				frame()
				frame()
				assert.equal({ #handled, #it.sent }, { 2, 2 })

				-- One that comes after many newer ones is of no use, and no fault.
				play(12, true)
				for _ = 1, 40 do
					play(12)
					frame()
					frame()
					Vars.net, Core.app = server, app
					world:apply("b", it.sent[#it.sent])
				end
				local count = #handled
				play(0)
				it.client:receive(late[1])
				frame()
				assert.equal(#handled, count)
				assert.equal(problems, {})
				-- One that is cut off is, and so is one of nothing.
				it.client:receive(buffer.fromstring("\255\0"))
				it.client:receive(buffer.create(0))
				frame()
				assert.equal(problems, { "mismatch", "mismatch" })
				frame()

				-- Those that come together are told of together, and what is no snapshot of changes isn't told of.
				local told = #it.sent
				play(36)
				assert.equal(#posted, 4)
				frame()
				frame()
				assert.equal(#it.sent, told + 1)
				it.client:receive(PacketCodec.write({ call = "worldDataBegin" }))
				assert.equal(#posted, 1)
				frame()
				-- A new connection has a reader of its own, and says what comes even if the last one was about to.
				play(12)
				assert.equal(#posted, 2)
				it.client:disconnectClient()
				it.client:connectClient("here", 1, function() end)
				table.clear(posted)
				play(12)
				assert.equal(#posted, 2)
			end)
			Vars.net, Core.app = server, app
			if not ok then
				error(err, 0)
			end
		end)
	end,

	["the server is there for as long as it says how the game stands, also where there is no entity"] = function()
		setup(function(it)
			local world = it.world
			world:join({ id = "b", name = "Bo", client = true })
			world:packets("b")
			world:apply("b", { type = "connectConfirm" })
			local states = {}
			world:step(60)
			for _, one in world:packets("b") do
				local packet = PacketCodec.read(one.data, true)
				if packet ~= nil and packet.call == "stateSnapshot" then
					table.insert(states, one.data)
				end
			end
			assert.truthy(#states > 0)
			local app, server, netClient, millis = Core.app, Vars.net, Vars.netClient, Time.millis()
			local posted: { () -> () } = {}
			local ok, err = pcall(function()
				it.client:connectClient("here", 1, function() end)
				Core.app = {
					post = function(_app: any, run: () -> ())
						table.insert(posted, run)
					end,
				}
				Vars.net = { handleClientReceived = function() end }
				-- What upstream's goes by (NetClient.update): it is out twenty seconds after this.
				Vars.netClient = { lastSnapshotTimestamp = millis }
				Time.setMillis(millis + 15000)
				it.client:receive(states[1])
				for _, run in posted do
					run()
				end
				assert.equal(Vars.netClient.lastSnapshotTimestamp, Time.millis())
				assert.truthy(Time.timeSinceMillis(millis) >= 15000)
			end)
			Core.app, Vars.net, Vars.netClient = app, server, netClient
			Time.setMillis(millis)
			if not ok then
				error(err, 0)
			end
		end)
	end,

	["a unit goes on evenly however its snapshots come"] = function()
		setup(function(it)
			local flare = UnitTypes.flare:spawn(Team.sharded, 0, 100)
			-- Three units a frame, and a snapshot every twelve frames: 200 ms.
			local SPEED, EVERY = 3, 12
			local function snapshot(x: number): buffer
				flare.x = x
				local out = ByteArrayOutputStream.new()
				local stream = DataOutputStream.new(out)
				stream:writeInt(flare.id)
				stream:writeByte(flare:classId())
				flare:beforeWrite()
				flare:writeSync(Writes.new(stream))
				return PacketCodec.write({ call = "entitySnapshot", amount = 1, data = out:toByteArray() })
			end
			-- Plays snapshots that come so many frames late, each. Returns the longest way of one frame, either way.
			local function longest(late: { number }): (number, number)
				local came: { [number]: { buffer } } = {}
				for i, frames in late do
					local at = i * EVERY + frames
					came[at] = came[at] or {}
					table.insert(came[at], snapshot(i * EVERY * SPEED))
				end
				flare.x, flare.lastUpdated, flare.updateSpacing = 0, 0, 0
				local app = Core.app
				local posted: { () -> () } = {}
				Core.app = {
					post = function(_app: any, run: () -> ())
						table.insert(posted, run)
					end,
				}
				local most, least = 0, 0
				asClient(it, function()
					-- Of what a client does as it connects, it needs only what reads snapshots.
					table.clear(posted)
					Vars.netClient = NetClient.new()
					Vars.net:setClientLoaded(true)
					for frame = 1, #late * EVERY do
						Time.globalTime += 1
						for _, data in came[frame] or {} do
							it.client:receive(data)
						end
						local runs = table.clone(posted)
						table.clear(posted)
						for _, run in runs do
							run()
						end
						local x = flare.x
						flare:interpolate()
						if frame > 4 * EVERY then
							most, least = math.max(most, flare.x - x), math.min(least, flare.x - x)
						end
					end
				end)
				Core.app = app
				return most, least
			end
			-- How far it goes in a frame at most where a second one comes in the same frame, a frame after it, two of them at once
			-- after a gap, and by turns early and late. Upstream's client goes 36, 42, 69 and 8.5.
			for _, one in
				{
					{ late = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 }, most = 3.4 },
					{ late = { 0, 0, 0, 0, EVERY, 0, 0, 0, 0, 0 }, most = 3.4 },
					{ late = { 0, 0, 0, 0, EVERY - 1, 0, 0, 0, 0, 0 }, most = 3.4 },
					{ late = { 0, 0, 0, 0, 2 * EVERY, EVERY, 0, 0, 0, 0 }, most = 6 },
					{ late = { 0, 0, 0, 0, 6, 0, 6, 0, 6, 0 }, most = 4.3 },
				}
			do
				local most, least = longest(one.late)
				assert.truthy(most > SPEED and most <= one.most, `{table.concat(one.late, " ")}: {most}`)
				-- And never back.
				assert.equal(least, 0)
			end
			-- It is what the server says that counts, which has them come less often when they are many. One that says nothing gets
			-- upstream's way.
			interval = 400
			local slower = longest({ 0, 0, 0, 0, 2 * EVERY, EVERY, 0, 0, 0, 0 })
			assert.truthy(slower <= 3.4, tostring(slower))
			interval = 0
			assert.near(longest({ 0, 0, 0, 0, EVERY, 0, 0, 0, 0, 0 }), 36, 0.1)
		end)
	end,

	["a crowd's snapshot is read over some frames, and what isn't about units goes ahead of it"] = function()
		setup(function(it)
			local server, app, delta, seconds = Vars.net, Core.app, Time.delta, Intake.SECONDS
			local posted: { () -> () }, handled, problems = {}, {} :: { any }, {}
			-- What a frame hands to the game: of a snapshot how many entities, of anything else its name.
			local function frame(): { any }
				local runs = table.clone(posted)
				table.clear(posted)
				table.clear(handled)
				for _, run in runs do
					run()
				end
				return table.clone(handled)
			end
			local writer = EntityDeltas.writer()
			-- A snapshot of entities whose bytes the client doesn't know, ten in each packet.
			local function snapshot(sync: number, first: number, last: number): { buffer }
				local starts, size = {}, 85
				local data = buffer.create((last - first + 1) * size)
				for id = first, last do
					local at = (id - first) * size
					table.insert(starts, at)
					buffer.writeu32(data, at, bit32.byteswap(id))
					buffer.fill(data, at + 4, sync, size - 4)
				end
				return writer:write(EntityDeltas.source(sync, data, starts))
			end
			local function send(packets: { buffer })
				for _, data in packets do
					it.client:receive(data)
				end
			end
			local function call(name: string)
				it.client:receive(PacketCodec.write({ call = name }))
			end
			local ok, err = pcall(function()
				Time.delta, Intake.SECONDS = 1, 0
				Vars.net = {
					handleClientReceived = function(_net: any, packet: any)
						if packet.call == "entitySnapshot" then
							table.insert(handled, if EntityIO.hurried then `{packet.amount} hurried` else packet.amount)
						else
							table.insert(handled, packet.call or "other")
						end
					end,
					showError = function(_net: any, problem: any)
						table.insert(problems, problem:getMessage())
					end,
				}
				Core.app = {
					post = function(_app: any, run: () -> ())
						table.insert(posted, run)
					end,
				}
				it.client:connectClient("here", 1, function() end)
				frame()
				table.clear(it.sent)

				-- 200 ms are twelve frames, and it has six of them.
				local packets = snapshot(1, 1, 80)
				local each = #packets
				assert.truthy(each >= 8 and each <= 10, tostring(each))
				send(packets)
				local frames, count = 0, 0
				while count < 80 do
					frames += 1
					local got = frame()
					assert.truthy(#got >= 1 and #got <= 2, `frame {frames}: {#got}`)
					for _, amount in got do
						count += amount
					end
					assert.equal(#it.sent, if count < 80 then 0 else 1)
				end
				assert.equal({ frames, count }, { 6, 80 })
				-- The server is told once, of all of them.
				frame()
				assert.equal(#it.sent, 1)
				assert.equal(#it.sent[1].ranges, 2)
				assert.equal({ #posted, #frame() }, { 0, 0 })

				-- A building that is gone doesn't wait. Where a unit came from does, for what came before it.
				send(snapshot(2, 101, 180))
				frame()
				call("worldDataBegin")
				local rest = frame()
				assert.equal(rest[#rest], "worldDataBegin")
				count = 0
				for i = 1, #rest - 1 do
					count += rest[i]
				end
				assert.truthy(count >= 60, tostring(count))
				frame()
				frame()
				assert.equal(#it.sent, 2)
				send(snapshot(3, 101, 180))
				frame()
				it.client:receive(PacketCodec.write({ call = "unitDestroy", uid = 5 }))
				local ahead = frame()
				assert.truthy(table.find(ahead, "unitDestroy") ~= nil and #ahead <= 3, `{#ahead}`)
				local rests = false
				while not rests do
					rests = #frame() == 0
				end

				-- A connection that stood still: the newest is read first, and of the older ones only what it hasn't.
				local told = #it.sent
				send(snapshot(4, 201, 210))
				send(snapshot(5, 201, 212))
				send(snapshot(6, 201, 209))
				local order = {}
				repeat
					local got = frame()
					table.move(got, 1, #got, #order + 1, order)
				until #posted == 0
				local all = 0
				for _, amount in order do
					all += tonumber(string.match(tostring(amount), "%d+")) :: number
				end
				assert.equal(order[1], "9 hurried")
				assert.equal(all, 12)
				assert.truthy(#it.sent > told)

				-- What waits as the connection ends isn't read.
				send(snapshot(7, 1, 80))
				frame()
				it.client:disconnectClient()
				assert.equal(frame(), { "other" })
				assert.equal(frame(), {})
				assert.equal(problems, {})
			end)
			Vars.net, Core.app, Time.delta, Intake.SECONDS = server, app, delta, seconds
			if not ok then
				error(err, 0)
			end
		end)
	end,

	["after a gap a unit takes as long for its way as before it"] = function()
		setup(function(it)
			local flare = UnitTypes.flare:spawn(Team.sharded, 0, 100)
			local function read(hurried: boolean)
				local out = ByteArrayOutputStream.new()
				flare:writeSync(Writes.new(DataOutputStream.new(out)))
				local input = DataInputStream.new(ByteArrayInputStream.new(out:toByteArray()))
				EntityIO.hurried = hurried
				flare:readSync(Reads.new(input))
				EntityIO.hurried = false
			end
			local least = EntityIO.leastSpacing
			EntityIO.leastSpacing = 100
			flare.lastUpdated = 0
			read(false)
			Time.globalTime += 12
			read(false)
			local usual = flare.updateSpacing
			Time.globalTime += 60
			read(true)
			local after = flare.updateSpacing
			Time.globalTime += 60
			read(false)
			EntityIO.leastSpacing = least
			assert.near(usual, 200, 1)
			assert.equal(after, usual)
			assert.near(flare.updateSpacing, 1000, 1)
			assert.truthy(it ~= nil)
		end)
	end,

	["a player waits as long as the server makes a world, and gives up on one that says nothing"] = function()
		setup(function(it)
			asClient(it, function()
				local resets = 0
				Vars.netClient = {
					resetTimeout = function()
						resets += 1
					end,
				}
				it.client:update()
				assert.equal(resets, 0)
				making = true
				it.client:update()
				making = false
				it.client:update()
				assert.equal(resets, 1)
				-- So does one that is held back, by the place or by an advertisement.
				held = true
				it.client:update()
				held = false
				it.client:update()
				assert.equal(resets, 2)
				it.client:disconnectClient()
				making, held = true, true
				it.client:update()
				making, held = false, false
				assert.equal(resets, 2)
			end)
		end)
	end,

	["what comes before it connects waits for it, and it asks once"] = function()
		setup(function(it)
			local client = Net.new(it.client)
			local server, player, mobile = Vars.net, Vars.player, Vars.mobile
			local app, netClient = Core.app, Vars.netClient
			local heard: { string } = {}
			client:handleClient(Packets.Connect, function()
				table.insert(heard, "connect")
			end)
			client:handleClient(Packets.WorldStream, function()
				table.insert(heard, "world")
			end)
			client:handleClient(Packets.Disconnect, function()
				table.insert(heard, "disconnect")
			end)
			local posted: { () -> () } = {}
			local function frame(): string
				local runs = table.clone(posted)
				table.clear(posted)
				for _, run in runs do
					run()
				end
				local out = table.concat(heard, ", ")
				table.clear(heard)
				return out
			end
			local ok, err = pcall(function()
				Vars.net, Vars.netClient = client, { pingField = 0, resetTimeout = function() end }
				Vars.player, Vars.mobile = it.unit:getPlayer(), true
				Core.app = {
					post = function(_self: any, run: () -> ())
						table.insert(posted, run)
					end,
				}
				local connect = Packets.ConnectPacket.new()
				connect.mobile, connect.color = true, Vars.player.color:rgba()
				local color = string.format("%06x", bit32.rshift(bit32.band(connect.color, 0xffffffff), 8))
				local asks = { mobile = true, color = color, names = Api.packetReader().names }
				local stream = PacketCodec.writeStream(Packets.WorldStream, buffer.create(0))

				it.client:ahead()
				it.client:ahead()
				assert.equal(it.sent, { { type = "enter", as = asks } })
				it.client:receive(stream)
				assert.equal(frame(), "", "nothing is connected yet")
				client:connect("here", 1, function() end)
				it.client:receive(stream)
				assert.equal(frame(), "connect", "the game hasn't said who it is")
				it.client:sendClient(connect, true)
				it.client:receive(stream)
				assert.equal(frame(), "world, world, world")
				assert.equal(#it.sent, 1)

				-- The next time it asks as it connects.
				client:disconnect()
				it.client:receive(stream)
				assert.equal(frame(), "disconnect")
				client:connect("here", 1, function() end)
				it.client:sendClient(connect, true)
				assert.equal({ it.sent[2].type, it.sent[3].type, #it.sent } :: { any }, { "leave", "enter", 3 })
				assert.equal(frame(), "connect")
				-- Who is connected has asked.
				it.client:ahead()
				assert.equal(#it.sent, 3)
				client:disconnect()
				frame()

				-- One that is given up before it was said who it is: the server is told, and what came is dropped.
				it.client:ahead()
				it.client:receive(stream)
				client:connect("here", 1, function() end)
				client:disconnect()
				assert.equal(it.sent[6].type, "leave")
				client:connect("here", 1, function() end)
				it.client:sendClient(connect, true)
				assert.equal(it.sent[7].type, "enter")
				assert.equal(frame(), "connect")
				client:dispose()
			end)
			Core.app = app
			Vars.net, Vars.netClient, Vars.player, Vars.mobile = server, netClient, player, mobile
			if not ok then
				error(err, 0)
			end
		end)
	end,

	["it connects, hears the server between frames, and lets go"] = function()
		setup(function(it)
			local client = Net.new(it.client)
			local server = Vars.net
			Vars.net = client
			local heard: { string } = {}
			client:handleClient(Packets.Connect, function(packet)
				table.insert(heard, `connect {packet.addressTCP}`)
			end)
			client:handleClient(Packets.Disconnect, function(packet)
				table.insert(heard, `disconnect {packet.reason}`)
			end)
			client:handleClient(Packets.WorldStream, function()
				table.insert(heard, "world")
			end)
			local posted: { () -> () } = {}
			local app, netClient = Core.app, Vars.netClient
			Vars.netClient = { pingField = 0, resetTimeout = function() end }
			Core.app = {
				post = function(_self: any, run: () -> ())
					table.insert(posted, run)
				end,
			}
			local function frame(): string
				local runs = table.clone(posted)
				table.clear(posted)
				for _, run in runs do
					run()
				end
				local out = table.concat(heard, ", ")
				table.clear(heard)
				return out
			end
			local ok, err = pcall(function()
				local stream = PacketCodec.writeStream(Packets.WorldStream, buffer.create(0))
				it.client:receive(stream)
				it.client:sendClient({ call = "unitClear" }, true)
				assert.equal({ #posted, #it.sent }, { 0, 0 })

				local begun = 0
				client:connect("here", 1, function()
					begun += 1
				end)
				assert.equal({ begun, #heard }, { 1, 0 })
				assert.equal(client:client(), true)
				it.client:receive(stream)
				assert.equal(frame(), "connect here, world")

				it.client:sendClient({ call = "ping", time = 5 }, true)
				assert.equal({ Vars.netClient.pingField, #it.sent }, { 63, 0 })

				local connect = Packets.ConnectPacket.new()
				connect.mobile, connect.color = true, Num.int32(0x0a0b0cff)
				it.client:sendClient(connect, true)
				local names = Api.packetReader().names
				assert.equal(it.sent, { { type = "enter", as = { mobile = true, color = "0a0b0c", names = names } } })
				-- A negative int, as rgba() gives a bright color's.
				connect.mobile, connect.color = false, Num.int32(0xffa108ff)
				it.client:sendClient(connect, true)
				assert.equal(it.sent[2], { type = "enter", as = { mobile = false, color = "ffa108", names = names } })
				table.clear(it.sent)

				client:disconnect()
				client:disconnect()
				assert.equal(frame(), "disconnect closed")
				assert.equal(it.sent, { { type = "leave" } })
				table.clear(it.sent)
				it.client:receive(stream)
				assert.equal(frame(), "")

				-- What the last connection still had to say isn't for the next.
				client:connect("here", 1, function() end)
				it.client:receive(stream)
				client:disconnect()
				client:connect("there", 1, function() end)
				assert.equal(frame(), "connect there")
				it.client:lost("timeout")
				assert.equal(frame(), "disconnect timeout")
				-- The server that is gone isn't told.
				client:disconnect()
				assert.equal(it.sent, { { type = "leave" } })

				-- What can't be read, and what can't be handled, is shown.
				local shown: { string } = {}
				client.showError = function(_self: any, e: any)
					table.insert(shown, `{e.className}: {string.split(e:getMessage(), "\n")[1]}`)
				end
				client:handleClient(Packets.WorldStream, function()
					error("a fault", 0)
				end)
				client:connect("there", 1, function() end)
				it.client:receive(buffer.fromstring("\255"))
				it.client:receive(stream)
				frame()
				assert.equal(shown[1], "java.io.IOException: mismatch")
				assert.truthy(string.find(shown[2], "a fault", 1, true), shown[2])
				assert.equal(#shown, 2)
				client.showError = nil

				-- The one server there is, which is this place's.
				local found: { any }, done, failed = {}, 0, {}
				client:discoverServers(function(one)
					table.insert(found, one)
				end, function()
					done += 1
				end)
				client:pingHost("roblox", 1, function(one)
					table.insert(found, one)
				end, error)
				client:pingHost("elsewhere", 1, error, function(e)
					table.insert(failed, e:toString())
				end)
				assert.equal(#found, 0)
				frame()
				assert.equal({ #found, done }, { 2, 1 })
				assert.equal(failed, { "java.net.UnknownHostException: elsewhere" })
				for _, one in found do
					assert.equal(
						{ one.name, one.address, one.port, one.players, one.playerLimit, one.ping, one.version },
						{ "Rodustry", "roblox", Vars.port, 2, 12, 63, Version.build }
					)
				end
				-- And once it has said what it is.
				local data = NetworkIO.writeServerData()
				it.say(data:array())
				client:pingHost("roblox", 1, function(one)
					table.insert(found, one)
				end, error)
				frame()
				assert.equal(
					{ found[3].name, found[3].address, found[3].players, found[3].ping, found[3].wave },
					{ "Server", "roblox", 1, 63, Vars.state.wave }
				)
				assert.equal(#client:getConnections(), 0)
				client:dispose()
			end)
			Core.app = app
			Vars.net, Vars.netClient = server, netClient
			if not ok then
				error(err, 0)
			end
		end)
	end,
})
