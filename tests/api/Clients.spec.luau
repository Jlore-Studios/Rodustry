--!strict
-- Rodustry: original file (GPL-3.0).
-- Players whose machines run the port: what the API's worlds send them as bytes, when they are in the game, and that a
-- client that is given nothing else has the server's game.

local Api = require("../../src/api")
local BlockFlag = require("../../src/core/world/meta/BlockFlag") :: any
local ByteArrayInputStream = require("../../src/core/java/ByteArrayInputStream") :: any
local ByteArrayOutputStream = require("../../src/core/java/ByteArrayOutputStream") :: any
local Call: any = require("../../src/core/gen/Call")
local Core: any = require("../../src/core/arc/Core")
local DataInputStream = require("../../src/core/java/DataInputStream") :: any
local EntityDeltas = require("../../src/net/EntityDeltas")
local Events = require("../../src/core/arc/Events")
local EventType = require("../../src/core/game/EventType")
local Groups: any = require("../../src/core/gen/Groups")
local Menus = require("../../src/core/ui/Menus") :: any
local Num = require("../../src/core/java/Num")
local Reads = require("../../src/core/arc/util/io/Reads") :: any
local Team: any = require("../../src/core/game/Team")
local UnitTypes: any = require("../../src/core/content/UnitTypes")
local Vars: any = require("../../src/core/Vars")
local Zlib = require("../../src/core/java/Zlib")
local assert = require("../assert")
local gameclient = require("../gameclient")
local keep = require("../keep")

local play, seen = gameclient.play, gameclient.seen

local open: { any } = {}

local function closeAll()
	for _, world in open do
		world:close()
	end
	table.clear(open)
end

local function closing(fn: () -> ()): () -> ()
	return function()
		local ok, err = pcall(fn :: any)
		closeAll()
		if not ok then
			error(err, 0)
		end
	end
end

local function create(rules: { [string]: any }?): any
	local world = Api.createWorld({
		map = {
			width = 60,
			height = 50,
			ground = { { x = 4, y = 4, x2 = 8, y2 = 8, overlay = "ore-copper" } },
			blocks = {
				{ block = "core-shard", x = 10, y = 10 },
				{ block = "core-shard", x = 50, y = 40, team = "crux" },
				{ block = "duo", x = 14, y = 10 },
				{ block = "router", x = 16, y = 10 },
			},
		},
		rules = rules,
		seed = 3,
	})
	table.insert(open, world)
	return world
end

-- The calls among what was sent, by name, in order. A stream is its kind's name.
local function names(sent: { any }): { string }
	local out = {}
	for i, one in sent do
		local packet = Api.readPacket(one.data)
		out[i] = packet.call or packet.kind.name
	end
	return out
end

local function count(sent: { any }, name: string): number
	local n = 0
	for _, called in names(sent) do
		n += if called == name then 1 else 0
	end
	return n
end

local function types(world: any): { string }
	local out = {}
	for i, event in world:events() do
		out[i] = event.type
	end
	return out
end

return keep({ Core, Vars }, {
	["a node's links that a player clears are cleared for the others too"] = closing(function()
		local world = create()
		for _, id in { "a", "b" } do
			world:join({ id = id, name = id, client = true })
			world:apply(id, { type = "connectConfirm" })
		end
		for x, name in { [14] = "power-node", [17] = "battery" } do
			Vars.world:tile(x, 10):setNet(Vars.content:block(name), Team.sharded, 0)
		end
		world:step(40)
		local node = Vars.world:build(14, 10)
		local function set(points: { any })
			world:packets("b")
			local value = { points = points }
			assert.equal(
				{ world:apply("a", { type = "tileConfig", build = { x = 14, y = 10 }, value = value }) },
				{ true }
			)
			assert.equal(node.power.links.size, #points)
			assert.equal(count(world:packets("b"), "tileConfig"), 1)
		end
		set({ { x = 3, y = 0 } })
		set({})
	end),

	["a player with a client is sent the world, and is in once the client says so"] = closing(function()
		local world = create()
		assert.equal({ world:join({ id = "a", name = "Ana", client = true }) }, { true })
		local first = world:packets("a")
		assert.equal(names(first), { "WorldStream" })
		assert.truthy(first[1].reliable)
		assert.truthy(table.isfrozen(first) and table.isfrozen(first[1]))
		assert.equal(world:packets("a"), {})

		-- Until then the world goes on without them. Upstream's server sends it all the same what goes to everyone.
		world:step(60)
		assert.equal(world:players(), {})
		assert.equal(types(world), {})
		assert.equal(count(world:packets("a"), "entitySnapshot"), 0)
		assert.equal(
			{ world:apply("a", { type = "sendChatMessage", message = "hi" }) },
			{ false, "the player's client is still loading the world" } :: { any }
		)

		assert.equal({ world:apply("a", { type = "connectConfirm" }) }, { true })
		assert.equal(types(world), { "joined" })
		assert.equal(world:players()[1].id, "a")
		assert.equal(
			{ world:apply("a", { type = "connectConfirm" }) },
			{ false, "the player is in the game already" } :: { any }
		)
		world:step(60)
		local sent = world:packets("a")
		assert.truthy(count(sent, "stateSnapshot") >= 4)
		assert.truthy(count(sent, "entitySnapshot") >= 4)
		for i, name in names(sent) do
			if name == "stateSnapshot" or name == "entitySnapshot" then
				assert.equal(sent[i].reliable, false)
			end
		end
	end),

	["a client that says what came is sent what changed, and has the server's game all the same"] = closing(function()
		local world = create({ waveTimer = true })
		local dagger = Vars.content:unit("dagger")
		for _, id in { "a", "b" } do
			assert.equal({ world:join({ id = id, name = id, client = true, deltas = id == "a" }) }, { true })
			assert.equal({ world:apply(id, { type = "connectConfirm" }) }, { true })
		end
		for i = 1, 30 do
			dagger:spawn(if i % 2 == 0 then Team.sharded else Team.crux, 100 + i * 8, 80 + i * 6)
		end
		-- One reader here, to say what came, and one in the client's own game, which has every other one of them too.
		local reader, own = Api.packetReader(), Api.packetReader()
		assert.truthy(table.isfrozen(reader))
		assert.equal(reader:received(), nil)
		local moments, bytes, lost = {}, { a = 0, b = 0 }, 0
		for moment = 1, 6 do
			local sent = {}
			for step = 1, 20 do
				-- To the tick of a snapshot.
				local before = Vars.netServer.snapshotSyncTime
				repeat
					world:step(1)
				until Vars.netServer.snapshotSyncTime ~= before
				local got = world:packets("a")
				for i, one in got do
					local delta = buffer.readu8(one.data, 0) == 255
					if delta then
						bytes.a += buffer.len(one.data)
						assert.equal(one.reliable, false)
						-- The last of a moment has to be there, for the games to be alike.
						if step < 18 and (step * 7 + i) % 5 == 0 then
							lost += 1
							continue
						end
						assert.equal(reader:read(one.data).call, "entitySnapshot")
					end
					table.insert(sent, one)
				end
				for _, one in world:packets("b") do
					bytes.b += if names({ one })[1] == "entitySnapshot" then buffer.len(one.data) else 0
				end
				local intent = reader:received()
				if intent ~= nil then
					assert.equal({ world:apply("a", intent) }, { true })
				end
			end
			moments[moment] = { sent = sent, game = seen() }
		end
		assert.truthy(lost > 10, `{lost}`)
		assert.truthy(bytes.a < bytes.b * 0.6, `{bytes.a} of {bytes.b}`)
		closeAll()
		play(moments, function(loads)
			assert.equal(loads, 1)
		end, function(data)
			return own:read(data)
		end)
	end),

	["the buildings that a server syncs come over six seconds to who has deltas, each as it is then"] = closing(
		function()
			local world = create()
			for _, id in { "a", "b" } do
				world:join({ id = id, name = id, client = true, deltas = id == "a" })
				world:apply(id, { type = "connectConfirm" })
			end
			local duo = Vars.content:block("duo")
			for i = 0, 59 do
				Vars.world:tile(20 + i % 20, 20 + i // 20 * 2):setNet(duo, Team.sharded, 0)
			end
			local reader = Api.packetReader()
			-- What a building would send now, with its position and its block.
			local function bytesOf(build: any): string
				local server = Vars.netServer
				server.syncStream:reset()
				server.dataStream:writeInt(build:pos())
				server.dataStream:writeShort(build.block.id)
				build:writeSync(server.dataStreamWrites)
				local text = buffer.tostring(server.syncStream:toByteArray())
				server.syncStream:reset()
				return text
			end
			-- Plays so many ticks. Each building that comes to a has to be what it is at that tick: how often each came, in how
			-- many ticks any did and the most of one, the bytes of them, and in how many ticks b got any.
			local function follow(ticks: number): any
				local out = { times = {} :: { [number]: number }, at = 0, most = 0, bytes = 0, plain = 0 }
				for _ = 1, ticks do
					world:step(1)
					local now = 0
					for _, one in world:packets("a") do
						local packet = reader:read(one.data)
						if packet.call == "stateSnapshot" then
							assert.equal(buffer.readu8(one.data, 0), EntityDeltas.STATE)
						end
						if packet.call ~= "blockSnapshot" then
							continue
						end
						assert.equal(one.reliable, false)
						out.bytes += buffer.len(one.data)
						local at = 0
						for _ = 1, packet.amount do
							local pos = string.unpack(">i4", buffer.readstring(packet.data, at, 4))
							local text = bytesOf(Vars.world:build(pos))
							assert.equal(buffer.readstring(packet.data, at, #text) == text, true)
							at += #text
							out.times[pos] = (out.times[pos] or 0) + 1
							now += 1
						end
						assert.equal(at, buffer.len(packet.data))
					end
					local intent = reader:received()
					if intent ~= nil then
						world:apply("a", intent)
					end
					out.at += if now > 0 then 1 else 0
					out.most = math.max(out.most, now)
					out.plain += if count(world:packets("b"), "blockSnapshot") > 0 then 1 else 0
				end
				return out
			end
			local function each(out: any): { [number]: number }
				local by = {}
				for _, times in out.times do
					by[times] = (by[times] or 0) + 1
				end
				return by
			end
			-- How many upstream would send in one tick.
			local function synced(): number
				local n = 0
				for _, team in Vars.state.teams.present do
					for _ in Vars.indexer:getFlagged(team.team, BlockFlag.synced) do
						n += 1
					end
				end
				return n
			end
			-- To a round's end, then a whole one.
			repeat
				follow(1)
			until #Vars.net.provider.blocks > 0
			repeat
				follow(1)
			until #Vars.net.provider.blocks == 0
			local first = follow(363)
			assert.truthy(synced() >= 61)
			assert.equal(each(first), { synced() })
			assert.truthy(first.at >= 25 and first.most <= 4, `{first.at}, {first.most}`)
			assert.equal(first.plain, 1)

			-- What changes between two rounds comes as it is: hurt, given ammo, another block in its place, or gone.
			local hurt = Vars.world:build(21, 20)
			hurt.health = 33
			local fed = Vars.world:build(22, 20)
			fed:handleItem(fed, Vars.content:item("graphite"))
			Vars.world:tile(23, 20):setNet(Vars.content:block("hail"), Team.crux, 0)
			Vars.world:tile(24, 20):setAir()
			local second = follow(363)
			assert.equal(each(second), { synced() })
			assert.equal(second.times[hurt:pos()], 1)
			assert.truthy(second.bytes < first.bytes * 1.2)
			-- One that goes while the round is on its way is left out, and holds up nothing.
			repeat
				follow(1)
			until #Vars.net.provider.blocks > 0
			local gone = Vars.net.provider.blocks[1]
			Vars.world:tile(gone):setAir()
			-- Neither does another round that comes too early, as with an interval that has grown: this one is played to its end.
			-- And who still loads the world is sent none of it.
			world:join({ id = "c", name = "c", client = true, deltas = true })
			local third = follow(180)
			Vars.netServer:writeBlockSnapshots()
			local rest = follow(179)
			assert.equal(third.times[gone] or rest.times[gone], nil)
			for pos, times in third.times do
				assert.equal({ times, rest.times[pos] }, { 1 })
			end
			for _, one in world:packets("c") do
				assert.truthy(buffer.readu8(one.data, 0) ~= EntityDeltas.BLOCKS)
			end
		end
	),

	["in fog a team's units go with each snapshot wherever they are, for what they uncover on the way"] = closing(
		function()
			local world = create({ fog = true })
			world:join({ id = "a", name = "a", client = true, deltas = true })
			world:apply("a", { type = "connectConfirm" })
			local flare = Vars.content:unit("flare"):spawn(Team.sharded, 460, 340)
			local reader = Api.packetReader()
			-- In how many snapshots of three seconds it was, as it goes on where the player doesn't look.
			local function follow(): number
				local came = 0
				for i = 1, 180 do
					flare:set(400 + i / 3, 340)
					if i % 4 == 1 then
						world:apply(
							"a",
							{ type = "clientSnapshot", viewX = 40, viewY = 150, viewWidth = 120, viewHeight = 80 }
						)
					end
					world:step(1)
					for _, one in world:packets("a") do
						local packet = reader:read(one.data)
						if packet.call == "entitySnapshot" then
							Vars.netServer.syncStream:reset()
							Vars.netServer.dataStream:writeInt(flare.id)
							Vars.netServer.dataStream:writeByte(flare:classId())
							local head = buffer.tostring(Vars.netServer.syncStream:toByteArray())
							Vars.netServer.syncStream:reset()
							came += if string.find(buffer.tostring(packet.data), head, 1, true) ~= nil then 1 else 0
						end
					end
					local intent = reader:received()
					if intent ~= nil then
						world:apply("a", intent)
					end
				end
				return came
			end
			follow()
			assert.equal(follow(), 15)
			-- Where nothing stays uncovered, once a second does.
			Vars.state.rules.staticFog = false
			follow()
			assert.equal(follow(), 3)
		end
	),

	["who has deltas gets a unit that is far from the view once a second, and the own one and those near with each snapshot"] = closing(
		function()
			local world = create({ unitCap = 50 })
			for _, id in { "a", "b" } do
				world:join({ id = id, name = id, client = true, deltas = id == "a" })
				world:apply(id, { type = "connectConfirm" })
			end
			local dagger = Vars.content:unit("dagger")
			local near, far = dagger:spawn(Team.sharded, 30, 150), dagger:spawn(Team.sharded, 460, 340)
			-- Enough more of them that upstream writes the snapshot as several packets, which come as one.
			for i = 1, 16 do
				dagger:spawn(Team.sharded, 40 + i, 150)
			end
			-- Not near the first view, but what it shoots at could be.
			local shooter = dagger:spawn(Team.sharded, 350, 150)
			local reader = Api.packetReader()
			local plain = Api.packetReader()
			-- Three seconds: in how many packets each unit came to a player, and in how many snapshots there were any.
			local function follow(x: number, y: number): any
				local own = Groups.player:find(function(player)
					return player.name == "a"
				end).unit
				local out: any = { near = 0, far = 0, shooter = 0, own = 0, plain = 0 }
				for i = 1, 180 do
					-- They would walk off.
					near:set(30, 150)
					far:set(460, 340)
					shooter:set(350, 150)
					if i % 4 == 1 then
						local intent =
							{ type = "clientSnapshot", viewX = x, viewY = y, viewWidth = 120, viewHeight = 80 }
						world:apply("a", intent)
						world:apply("b", intent)
					end
					world:step(1)
					for id, from in { a = reader, b = plain } :: any do
						for _, one in world:packets(id) do
							local packet = from:read(one.data)
							if packet.call ~= "entitySnapshot" then
								continue
							end
							local text = buffer.tostring(packet.data)
							for name, unit in { near = near, far = far, shooter = shooter, own = own } :: any do
								-- Its id, its class and what it has: far enough from anything else's bytes.
								Vars.netServer.syncStream:reset()
								Vars.netServer.dataStream:writeInt(unit.id)
								Vars.netServer.dataStream:writeByte(unit:classId())
								local head = buffer.tostring(Vars.netServer.syncStream:toByteArray())
								Vars.netServer.syncStream:reset()
								if string.find(text, head, 1, true) ~= nil then
									if id == "a" then
										out[name] += 1
									elseif name == "far" then
										out.plain += 1
									end
								end
							end
						end
					end
					local intent = reader:received()
					if intent ~= nil then
						world:apply("a", intent)
					end
				end
				return out
			end
			follow(40, 150)
			assert.equal(follow(40, 150), { near = 15, far = 3, shooter = 15, own = 15, plain = 15 })
			-- Where a player looks counts, not where the unit is.
			assert.equal(follow(460, 340), { near = 3, far = 15, shooter = 15, own = 15, plain = 15 })
			-- One that the server is made to write besides goes out as well.
			world:packets("a")
			local server = Vars.netServer
			server.syncStream:reset()
			server:writeEntity(far, server.dataStream)
			Call.entitySnapshot(Vars.net.provider:find("a"), 1, server.syncStream:toByteArray())
			local sent = world:packets("a")
			assert.equal(#sent, 1)
			assert.equal(reader:read(sent[1].data).amount, 1)
		end
	),

	["with deltas for all who are served, a unit's snapshot has rounded numbers, and else upstream's"] = closing(
		function()
			local world = create()
			world:join({ id = "a", name = "a", client = true, deltas = true })
			world:apply("a", { type = "connectConfirm" })
			-- One without a client gets nothing, so what they would get doesn't matter.
			world:join({ id = "bot", name = "bot" })
			local dagger = Vars.content:unit("dagger")
			local unit = dagger:create(Team.sharded)
			local function set()
				unit.x, unit.y, unit.rotation, unit.baseRotation = 200.03, 150.03, 359.995, 12.36
				unit.vel:set(-0.0039, 1.2421)
				unit.aimX, unit.aimY, unit.health = -0.01, 77.77, 99.12345
				unit.mounts[1].aimX, unit.mounts[1].aimY, unit.mounts[1].shoot = 300.3, 100.1, true
				unit.mounts[1].rotate = true
			end
			set()
			local function values(of: any): { any }
				local mount = of.mounts[1]
				return {
					{ of.x, of.y, of.rotation, of.baseRotation, of.vel.x, of.vel.y, of.aimX, of.aimY, of.health },
					{ mount.aimX, mount.aimY, mount.shoot, mount.rotate, of.mounts[2].shoot },
				} :: { any }
			end
			local before = values(unit)
			-- What the server writes, and what a client reads of it.
			local server = Vars.netServer
			local function written(): (string, any)
				server.syncStream:reset()
				-- As it does within a snapshot.
				Vars.net.provider:gather(server.writeEntity, server, unit, server.dataStream)
				local bytes = server.syncStream:toByteArray()
				server.syncStream:reset()
				local read = dagger:create(Team.crux)
				local stream = ByteArrayInputStream.new(bytes)
				local input = Reads.new(DataInputStream.new(stream))
				assert.equal({ input:i(), input:ub() }, { unit.id, unit:classId() })
				read:readSync(input)
				assert.equal(stream:available(), 0)
				read:snapSync()
				return buffer.tostring(bytes), read
			end
			local function exact(): string
				server.syncStream:reset()
				unit:writeSync(server.dataStreamWrites)
				local bytes = buffer.tostring(server.syncStream:toByteArray())
				server.syncStream:reset()
				return bytes
			end
			local short, read = written()
			assert.equal(
				values(read),
				{
					{ 200, 150, 360, 12.359375, 0, 1.2421875, 0, 77.75, Num.f32(99.12345) },
					{ 300.3125, 100.125, true, true, false },
				} :: { any }
			)
			-- 0 as 0 and not as -0, which is another byte.
			assert.equal({ 1 / read.vel.x, 1 / read.aimX }, { math.huge, math.huge })
			-- The unit is as it was, and only this way of writing is any different.
			assert.equal(values(unit), before)
			local plain = exact()
			assert.equal(#plain + 5, #short)
			assert.truthy(string.sub(short, 6) ~= plain)

			world:join({ id = "b", name = "b", client = true })
			world:apply("b", { type = "connectConfirm" })
			assert.equal(string.sub((written()), 6) == plain, true)
			-- And again without them.
			world:leave("b")
			assert.equal((written()) == short, true)
		end
	),

	["with deltas a player gets the world in fewer bytes, and their reader has upstream's of them"] = closing(
		function()
			local world = create()
			local reader = Api.packetReader()
			-- What the server wrote, as upstream's stream has it before it is deflated.
			local NetworkIO = require("../../src/core/net/NetworkIO") :: any
			local written = NetworkIO.writeWorld
			local streams: { string } = {}
			-- Whether the marks are at the right places: nothing else makes a map that can't be packed.
			local right = true
			function NetworkIO.writeWorld(player: any, os: any, mark: any)
				local bytes = ByteArrayOutputStream.new()
				written(player, bytes)
				table.insert(streams, buffer.tostring(bytes:toByteArray()))
				local marks = 0
				written(
					player,
					os,
					if mark == nil
						then nil
						else function()
							marks += 1
							for _ = 1, if right then 1 elseif marks == 2 then 2 elseif marks == 3 then 0 else 1 do
								mark()
							end
						end
				)
			end
			local function got(id: string, options: { [string]: any }): (number, any)
				options.id, options.name, options.client = id, id, true
				assert.equal({ world:join(options) }, { true })
				local sent = world:packets(id)
				assert.equal(#sent, 1)
				assert.equal(sent[1].reliable, true)
				return buffer.len(sent[1].data), reader:read(sent[1].data)
			end
			local ok, err = pcall(function()
				local plainSize, upstreams = got("a", {})
				assert.equal(upstreams.inflated, false)
				local size, packet = got("b", { deltas = true })
				assert.equal(
					{ packet.kind.name, packet.inflated, packet.size },
					{ "WorldStream", true, size } :: { any }
				)
				assert.equal(buffer.tostring(packet.stream:readAllBytes()) == streams[2], true)
				local least, named = got("c", { deltas = true, names = reader.names })
				assert.equal(buffer.tostring(named.stream:readAllBytes()) == streams[3], true)
				assert.truthy(least < plainSize - 3500, `{least} and {plainSize}`)
				assert.truthy(least < size - 3500, `{least} and {size}`)
				-- Someone with other content gets all names.
				local other, whole = got("d", { deltas = true, names = "9889:1" })
				assert.truthy(other >= size, `{other} and {size}`)
				assert.equal(buffer.tostring(whole.stream:readAllBytes()) == streams[4], true)
				-- And again for /sync.
				world:apply("c", { type = "connectConfirm" })
				Vars.netServer:sendWorldData(Vars.net.provider:find("c").player)
				local again = world:packets("c")
				assert.equal(buffer.tostring(reader:read(again[#again].data).stream:readAllBytes()) == streams[5], true)
				assert.truthy(buffer.len(again[#again].data) < size - 3500)
				-- A world that WorldPack doesn't take goes as upstream sends it.
				right = false
				local large, plain = got("f", { deltas = true, names = reader.names })
				assert.equal({ plain.inflated, large > size } :: { any }, { false, true } :: { any })
				local inflated = Zlib.inflate(plain.stream:readAllBytes())
				assert.equal(buffer.tostring(inflated) == streams[6], true)
				assert.errors(function()
					world:join({ id = "e", name = "e", client = true, names = reader.names })
				end, "names are a text, for a player with deltas")
			end)
			NetworkIO.writeWorld = written
			assert.equal({ ok, err }, { true } :: { any })
		end
	),

	["one reader does from world to world, also where units have the numbers that others had"] = closing(function()
		local reader = Api.packetReader()
		-- Goes over what came: how many snapshots of changes couldn't be read, and the bytes of the last ten and what they
		-- are read to.
		local function follow(world: any, snapshots: number): (number, number, number)
			local unread, bytes, whole = 0, 0, 0
			for i = 1, snapshots do
				local before = Vars.netServer.snapshotSyncTime
				repeat
					world:step(1)
				until Vars.netServer.snapshotSyncTime ~= before
				for _, one in world:packets("a") do
					local packet = reader:read(one.data)
					if buffer.readu8(one.data, 0) ~= 255 then
						continue
					elseif packet == nil then
						unread += 1
					elseif i > snapshots - 10 then
						bytes += buffer.len(one.data)
						whole += buffer.len(packet.data)
					end
				end
				local intent = reader:received()
				if intent ~= nil then
					assert.equal({ world:apply("a", intent) }, { true })
				end
			end
			return unread, bytes, whole
		end
		local function check(world: any, what: string)
			-- The world that they are sent, first.
			for _, one in world:packets("a") do
				reader:read(one.data)
			end
			assert.equal({ world:apply("a", { type = "connectConfirm" }) }, { true })
			local unread, bytes, whole = follow(world, 45)
			assert.equal(unread, 0, what)
			assert.truthy(bytes > 0 and bytes < whole / 2, `{what}: {bytes} of {whole}`)
		end
		local world = create()
		local dagger = Vars.content:unit("dagger")
		for i = 1, 12 do
			dagger:spawn(if i % 2 == 0 then Team.sharded else Team.crux, 100 + i * 8, 80 + i * 6)
		end
		for round = 1, 2 do
			assert.equal({ world:join({ id = "a", name = "Ana", client = true, deltas = true }) }, { true })
			check(world, `world {round}`)
			-- The same world once more, for /sync. They are in it all the while.
			Vars.netServer:sendWorldData(Groups.player:index(0))
			local unread, bytes, whole = follow(world, 45)
			assert.equal(unread, 0)
			assert.truthy(bytes < whole / 2)
			-- The next goes on from this one's save: its units have the numbers they had.
			local save = world:save()
			world:close()
			world = Api.loadWorld(save)
			table.insert(open, world)
		end
	end),

	["a client shows what the server says that things look like, whenever it came in"] = closing(function()
		local world = create()
		local dagger, flare = Vars.content:unit("dagger"), Vars.content:unit("flare")
		local unit = dagger:spawn(Team.sharded, 120, 200)
		local other = flare:spawn(Team.sharded, 160, 200)
		world:join({ id = "b", name = "Ben" })
		local gold = { skin = "gold", nameStyle = "royal" }
		assert.equal({ world:setAppearance({ unit = unit.id }, gold) }, { true })
		assert.equal({ world:setAppearance({ unit = other.id }, { skin = "old" }) }, { true })
		assert.equal({ world:setAppearance({ player = "b" }, { nameStyle = "plain" }) }, { true })
		world:join({ id = "a", name = "Ana", client = true })
		-- While they load the world.
		assert.equal({ world:setAppearance({ building = { x = 14, y = 10 } }, { skin = "stone" }) }, { true })
		assert.equal({ world:setAppearance({ player = "a" }, { skin = "ana", nameStyle = "red" }) }, { true })
		world:step(1)
		world:apply("a", { type = "connectConfirm" })
		world:step(30)
		-- And once they are in.
		assert.equal({ world:setAppearance({ unit = other.id }, { skin = "new" }) }, { true })
		assert.equal({ world:setAppearance({ building = { x = 16, y = 10 } }, { skin = "wood" }) }, { true })
		local ben: any, ana: any = nil, nil
		for _, player in Groups.player do
			if player.name == "Ana" then
				ana = player.id
			else
				ben = player.id
			end
		end
		world:step(30)
		local sent = world:packets("a")
		assert.equal(count(sent, "clientPacketReliable"), 3)
		local moment = { sent = sent, game = seen() }
		local ids = { unit.id, other.id }
		closeAll()
		play({ moment }, function(_, _, appearances)
			appearances:update()
			local function of(entity: any): any
				return appearances:of(entity)
			end
			assert.equal(of(Groups.unit:getByID(ids[1])), gold)
			assert.equal(of(Groups.unit:getByID(ids[2])), { skin = "new" })
			assert.equal(of(Vars.world:build(14, 10)), { skin = "stone" })
			assert.equal(of(Vars.world:build(16, 10)), { skin = "wood" })
			assert.equal(of(Vars.world:build(10, 10)), nil)
			assert.equal(of(Groups.player:getByID(ben)), { nameStyle = "plain" })
			assert.equal(of(Groups.player:getByID(ana)), { skin = "ana", nameStyle = "red" })
			-- Another server's world, or the player's own.
			local build = Vars.world:build(14, 10)
			Events.fire(EventType.ResetEvent.new())
			appearances:update()
			assert.equal(of(build), nil)
			assert.equal(rawget(build, "draw"), nil)
		end)
	end),

	["in the next round a player looks the same, and what is gone is forgotten"] = function()
		local moments: { { sent: { any }, game: any } } = {}
		local core: any = nil
		closing(function()
			local world = Api.createWorld({ mode = "hexPvp", config = { rings = 1 }, seed = 3 })
			table.insert(open, world)
			world:join({ id = "a", name = "Ana", client = true })
			for round = 1, 2 do
				world:apply("a", { type = "connectConfirm" })
				world:step(5)
				if round == 1 then
					world:setAppearance({ player = "a" }, { skin = "ana", nameStyle = "red" })
					for _, hex in world:hexes() do
						if hex.team ~= nil then
							core = { x = hex.x, y = hex.y }
						end
					end
					assert.equal({ world:setAppearance({ building = core }, { skin = "gold" }) }, { true })
				end
				repeat
					world:step(1)
				until Vars.netServer.snapshotSyncTime ~= 0 and Vars.state.tick > 100
				table.insert(moments, { sent = world:packets("a"), game = seen() })
				assert.equal(world:appearance({ player = "a" }), { skin = "ana", nameStyle = "red" })
				assert.equal(world:appearance({ building = core }), if round == 1 then { skin = "gold" } else nil)
				world:startRound()
			end
		end)()
		moments[1].game, moments[2].game = nil, nil
		play(moments, function(loads, _, appearances)
			assert.equal(loads, 2)
			appearances:update()
			assert.equal(appearances:of(Vars.player), { skin = "ana", nameStyle = "red" })
			for _, build in Groups.build do
				assert.equal(appearances:of(build), nil)
			end
		end)
	end,

	["what a client says it got is checked"] = closing(function()
		local world = create()
		assert.errors(function()
			world:join({ id = "a", name = "Ana", deltas = true })
		end, "deltas are for a player with a client")
		world:join({ id = "a", name = "Ana", client = true, deltas = true })
		world:join({ id = "b", name = "Ben", client = true })
		local function says(id: string, ranges: any, more: any?): string?
			local ok, why = world:apply(id, { type = "packetsReceived", ranges = ranges, more = more })
			assert.equal(ok, why == nil)
			return why
		end
		assert.equal(says("b", {}), "this player's client is sent no deltas")
		-- Also while it still loads.
		assert.equal(says("a", { 1, 3, 65535, 2 }), nil)
		assert.equal(says("a", {}), nil)
		assert.equal(says("a", { 1 }), "ranges is pairs of numbers")
		assert.equal(says("a", { 1, 65536 }), "ranges[2] is no packet's number")
		assert.equal(says("a", { -1, 5 }), "ranges[1] is no packet's number")
		assert.equal(says("a", { 1, 5000 }), "ranges has more than 4096 packets")
		assert.equal(says("a", { 5, 4 }), "ranges has more than 4096 packets")
		for _, wrong in { 5, { 1.5, 2 }, { "1", 2 }, { 0 / 0, 1 } } :: { any } do
			assert.truthy(says("a", wrong) ~= nil)
		end
		assert.truthy(says("a", {}, 1) ~= nil)
	end),

	["a world that is packed later is the same, and what comes after it waits for it"] = closing(function()
		local function run(later: boolean): (any, { any }, any)
			local world = create({ waveTimer = true })
			-- What goes on from world to world: the snapshots' number, and how many frames a second had.
			Vars.net.provider.syncs = 0
			local graphics = Core.graphics
			local perSecond = rawget(graphics, "getFramesPerSecond")
			function graphics.getFramesPerSecond(): number
				return 60
			end
			local jobs: { () -> () } = {}
			world:packLater(if later
				then function(job: () -> ())
					table.insert(jobs, job)
				end
				else nil)
			local dagger = Vars.content:unit("dagger")
			for i = 1, 8 do
				dagger:spawn(if i % 2 == 0 then Team.sharded else Team.crux, 100 + i * 8, 80 + i * 6)
			end
			world:step(30)
			assert.equal({ world:join({ id = "a", name = "a", client = true, deltas = true }) }, { true })
			local sent = {}
			-- The game goes on, and changes what was written.
			for step = 1, 40 do
				world:step(1)
				if step == 10 then
					Vars.world:tile(16, 10):setNet(Vars.content:block("battery"), Team.sharded, 0)
				end
				if later and step < 30 then
					assert.equal(world:packets("a"), {})
				elseif later and step == 30 then
					assert.equal(#jobs, 1)
					jobs[1]()
				end
				for _, one in world:packets("a") do
					assert.truthy(table.isfrozen(one))
					table.insert(sent, one)
				end
			end
			assert.equal({ world:apply("a", { type = "connectConfirm" }) }, { true })
			world:step(60)
			for _, one in world:packets("a") do
				table.insert(sent, one)
			end
			local hash = world:hash()
			local game = seen()
			graphics.getFramesPerSecond = perSecond
			closeAll()
			return hash, sent, game
		end
		local hash, sent, game = run(false)
		local lateHash, lateSent, lateGame = run(true)
		assert.equal(lateHash, hash)
		assert.equal(lateGame, game)
		assert.truthy(#sent > 3, `{#sent}`)
		assert.equal(#lateSent, #sent)
		for i, one in sent do
			assert.equal(lateSent[i].reliable, one.reliable, `packet {i}`)
			assert.equal(buffer.tostring(lateSent[i].data) == buffer.tostring(one.data), true, `packet {i}`)
		end
	end),

	["who leaves before their world is packed isn't sent it, and may be back at once"] = closing(function()
		local world = create()
		local jobs: { () -> () } = {}
		world:packLater(function(job: () -> ())
			table.insert(jobs, job)
		end)
		local function join()
			assert.equal({ world:join({ id = "a", name = "a", client = true, deltas = true }) }, { true })
		end
		join()
		world:leave("a", "Not now.")
		assert.equal(names(world:packets("a")), { "kick" })
		join()
		assert.equal(#jobs, 2)
		-- The first one's is nobody's.
		jobs[1]()
		assert.equal(world:packets("a"), {})
		jobs[2]()
		-- Out before it is taken: what is ready still comes, and why they are out comes last.
		world:leave("a", "Not now.")
		local sent = world:packets("a")
		local reader = Api.packetReader()
		assert.equal(reader:read(sent[1].data).kind.name, "WorldStream")
		assert.equal(names({ sent[2] }), { "kick" })
		assert.equal(#sent, 2)
		assert.equal(world:packets("a"), {})
	end),

	["a fault as a world is packed later is told, and the player gets upstream's stream"] = closing(function()
		local world = create()
		local jobs: { () -> () } = {}
		world:packLater(function(job: () -> ())
			table.insert(jobs, job)
		end)
		assert.equal({ world:join({ id = "a", name = "a", client = true, deltas = true }) }, { true })
		-- The provider is all worlds'.
		local provider = Vars.net.provider
		local grids = provider.grids
		provider.grids = setmetatable({}, {
			__index = function()
				error("broken")
			end,
		})
		local ok, err = pcall(assert.errors :: any, jobs[1], "broken")
		provider.grids = grids
		assert.equal({ ok, err }, { true } :: { any })
		local sent = world:packets("a")
		local packet = Api.packetReader():read(sent[1].data)
		assert.equal({ #sent, packet.kind.name, packet.inflated } :: { any }, { 1, "WorldStream", false } :: { any })
	end),

	["a world that can't be packed later goes as upstream sends it"] = closing(function()
		local world = create()
		local jobs: { () -> () } = {}
		world:packLater(function(job: () -> ())
			table.insert(jobs, job)
		end)
		-- One mark more: nothing else makes a map that can't be packed.
		local NetworkIO = require("../../src/core/net/NetworkIO") :: any
		local written = NetworkIO.writeWorld
		function NetworkIO.writeWorld(player: any, os: any, mark: any)
			local marks = 0
			written(player, os, function()
				marks += 1
				for _ = 1, if marks == 2 then 2 elseif marks == 3 then 0 else 1 do
					mark()
				end
			end)
		end
		local ok, err = pcall(function()
			assert.equal({ world:join({ id = "a", name = "a", client = true, deltas = true }) }, { true })
		end)
		NetworkIO.writeWorld = written
		assert.equal({ ok, err }, { true } :: { any })
		jobs[1]()
		local sent = world:packets("a")
		local packet = Api.packetReader():read(sent[1].data)
		assert.equal({ #sent, packet.kind.name, packet.inflated } :: { any }, { 1, "WorldStream", false } :: { any })
	end),

	["a player without a client is in at once, and nothing is kept for them"] = closing(function()
		local world = create()
		world:join({ id = "a", name = "Ana" })
		world:step(60)
		assert.equal(world:players()[1].id, "a")
		assert.equal(world:packets("a"), {})
		assert.equal(world:packets("nobody"), {})
	end),

	["a player whom the host takes out with a reason hears it last, and may be back at once"] = closing(function()
		local world = create()
		for _, id in { "a", "b" } do
			assert.truthy(world:join({ id = id, name = id, client = true }))
			assert.truthy(world:apply(id, { type = "connectConfirm" }))
		end
		world:step(5)
		world:events()
		world:leave("a", "Your turn is over.")
		assert.equal(world:events(), { { type = "left", tick = 5, player = "a", reason = "Your turn is over." } })
		local sent = world:packets("a")
		local last = Api.readPacket(sent[#sent].data)
		last:handled()
		assert.equal(
			{ last.call, last.reason, sent[#sent].reliable },
			{ "kick", "Your turn is over.", true } :: { any }
		)
		assert.equal(world:packets("a"), {})
		-- The others are none the wiser.
		assert.equal(count(world:packets("b"), "kick"), 0)
		assert.truthy(world:join({ id = "a", name = "a", client = true }))
		-- One whose client hasn't loaded the world is no event, and hears it too.
		world:leave("a", "Not now.")
		assert.equal(world:events(), {})
		assert.equal(count(world:packets("a"), "kick"), 1)
		-- Without a reason nothing is sent, and who isn't there is no matter.
		world:leave("b")
		assert.equal(count(world:packets("b"), "kick"), 0)
		world:leave("nobody", "x")
		for _, reason in { 5, "\255" } :: { any } do
			assert.errors(function()
				world:leave("b", reason)
			end, "the reason is a text")
		end
	end),

	["one packet to all is the same buffer for each, and what leaves is what is left"] = closing(function()
		local world = create()
		for _, id in { "a", "b" } do
			world:join({ id = id, name = id, client = true })
			world:apply(id, { type = "connectConfirm" })
		end
		world:step(40)
		world:packets("a")
		world:packets("b")
		assert.equal({ world:apply("a", { type = "sendChatMessage", message = "hello" }) }, { true })
		local a, b = world:packets("a"), world:packets("b")
		assert.equal(names(a), { "sendMessage" })
		assert.truthy(rawequal(a[1].data, b[1].data))

		-- The last thing a kicked player hears is why.
		for _, player in Groups.player do
			if player.name == "a" then
				player:kick("enough", 0)
			end
		end
		world:step(1)
		local last = world:packets("a")
		assert.equal(count(last, "kick"), 1)
		assert.equal(world:packets("a"), {})
		assert.equal(#world:players(), 1)
	end),

	["a client hears what its team plans to build, when that changes"] = closing(function()
		local world = create()
		for _, id in { "a", "b", "c" } do
			world:join({ id = id, name = id, client = true, team = if id == "c" then "crux" else nil })
			world:apply(id, { type = "connectConfirm" })
		end
		local function hears(id: string): { string }
			local out = {}
			for _, one in world:packets(id) do
				local packet = Api.readPacket(one.data)
				if packet.call == "clientPlanSnapshotReceived" then
					packet:handled()
					assert.truthy(one.reliable)
					local plans = {}
					for _, plan in packet.plans or {} do
						table.insert(plans, `{plan.block.name} {plan.x}`)
					end
					table.insert(out, `{packet.player.name}: {table.concat(plans, ", ")}`)
				end
			end
			return out
		end
		local function shows(group: number, plans: any)
			assert.equal(
				{ world:apply("a", { type = "clientPlanSnapshot", groupId = group, plans = plans }) },
				{ true }
			)
		end
		-- Nobody plans anything, and nobody hears of it.
		world:step(120)
		assert.equal(hears("b"), {})
		shows(0, { { x = 20, y = 10, block = "router" } })
		shows(0, { { x = 21, y = 10, block = "duo" } })
		world:step(60)
		assert.equal(hears("b"), { "a: router 20, duo 21" })
		assert.equal(hears("a"), {})
		assert.equal(hears("c"), {})
		world:step(120)
		assert.equal(hears("b"), {})
		-- Whoever comes later hears of them too, and the others again after a while.
		world:join({ id = "d", name = "d", client = true })
		world:apply("d", { type = "connectConfirm" })
		world:step(60)
		assert.equal(hears("d"), { "a: router 20, duo 21" })
		world:step(180)
		assert.equal(hears("b"), { "a: router 20, duo 21" })
		-- More than one packet of them.
		local many = {}
		for i = 1, 40 do
			many[i] = { x = i, y = 20, block = "duo" }
		end
		shows(1, many)
		shows(1, many)
		world:step(60)
		assert.equal(#hears("b"), 2)
		shows(2, nil)
		world:step(60)
		assert.equal(hears("b"), { "a: " })
		world:step(600)
		assert.equal(hears("b"), {})
	end),

	["an enemy who picks up a block in the fog ends nobody's connection"] = closing(function()
		local world = create({ fog = true, pvp = true })
		world:join({ id = "a", name = "Ana", team = "sharded", client = true })
		world:join({ id = "b", name = "Bo", team = "crux" })
		world:apply("a", { type = "connectConfirm" })
		Vars.world:tile(56, 46):setNet(Vars.content:block("router"), Team.crux, 0)
		world:step(5)
		local bo = Groups.player:find(function(player: any): boolean
			return player.name == "Bo"
		end)
		bo:setUnit(UnitTypes.mega:spawn(Team.crux, 56 * 8, 46 * 8))
		world:step(60)
		local unit = bo.unit.id
		assert.equal(bo.unit:isSyncHidden(Team.sharded), true)
		assert.equal({ world:apply("b", { type = "requestBuildPayload", build = { x = 56, y = 46 } }) }, { true })
		assert.equal(bo.unit.payloads.size, 1)
		world:step(20)
		local sent = world:packets("a")
		assert.equal(count(sent, "pickedBuildPayload"), 1)
		closeAll()
		play({
			{
				sent = sent,
				look = function()
					-- Ana never saw the unit, and the block is gone for her too.
					assert.truthy(Groups.unit:getByID(unit) == nil)
					assert.truthy(Vars.world:build(56, 46) == nil)
					assert.truthy(Vars.world:build(50, 40) ~= nil)
				end,
			},
		}, function(loads)
			assert.equal(loads, 1)
		end)
	end),

	["a client asks for a building, and answers a menu and a question"] = closing(function()
		local world = create()
		world:join({ id = "a", name = "Ana", client = true })
		world:apply("a", { type = "connectConfirm" })
		world:step(1)
		world:packets("a")
		assert.equal({ world:apply("a", { type = "requestBlockSnapshot", pos = { x = 14, y = 10 } }) }, { true })
		local sent = world:packets("a")
		assert.equal(names(sent), { "blockSnapshot" })
		local packet = Api.readPacket(sent[1].data)
		packet:handled()
		assert.equal(packet.amount, 1)
		assert.equal(
			{ world:apply("a", { type = "requestBlockSnapshot", pos = { x = 60, y = 10 } }) },
			{ false, "pos is off the map" } :: { any }
		)

		local heard: { any } = {}
		local menu = Menus.registerMenu(function(player: any, option: number)
			table.insert(heard, { player.name, option } :: { any })
		end)
		local question = Menus.registerTextInput(function(player: any, text: string?)
			table.insert(heard, { player.name, text } :: { any })
		end)
		assert.equal({ world:apply("a", { type = "menuChoose", menuId = menu, option = 2 }) }, { true })
		assert.equal({ world:apply("a", { type = "textInputResult", textInputId = question, text = "é" }) }, { true })
		assert.equal({ world:apply("a", { type = "textInputResult", textInputId = question }) }, { true })
		assert.equal(heard, { { "Ana", 2 }, { "Ana", "é" }, { "Ana" } } :: { any })
		Menus.menuListeners:pop()
		Menus.textInputListeners:pop()
	end),

	["with fog, a snapshot leaves out what the player's team can't see"] = closing(function()
		for _, fog in { false, true } do
			local world = create({ fog = fog })
			world:join({ id = "a", name = "Ana", client = true })
			world:apply("a", { type = "connectConfirm" })
			-- A core sees 48 tiles far.
			local far = Vars.content:unit("dagger"):spawn(Team.crux, 57 * 8, 47 * 8)
			local near = Vars.content:unit("dagger"):spawn(Team.crux, 16 * 8, 14 * 8)
			world:step(30)
			world:packets("a")
			world:step(30)
			local hidden, entities = {}, 0
			for _, one in world:packets("a") do
				local packet = Api.readPacket(one.data)
				if packet.call == "hiddenSnapshot" then
					packet:handled()
					for i = 0, packet.ids.size - 1 do
						hidden[packet.ids:get(i)] = true
					end
				elseif packet.call == "entitySnapshot" then
					packet:handled()
					entities = math.max(entities, packet.amount)
				end
			end
			assert.equal({ hidden[far.id] == true, hidden[near.id] == true }, { fog, false })
			assert.truthy(entities > 0)
			closeAll()
		end
	end),

	["a client has the server's game from its packets alone"] = function()
		-- The server's part: what it sent up to each of a few moments, and its game then.
		local moments: { { sent: { any }, game: any } } = {}
		closing(function()
			local world = create({ waveSpacing = 200, waves = true, waveTimer = true })
			world:join({ id = "a", name = "Ana", client = true })
			table.insert(moments, { sent = world:packets("a"), game = seen() })
			world:apply("a", { type = "connectConfirm" })
			Vars.content:unit("dagger"):spawn(Team.crux, 40 * 8, 30 * 8)
			Vars.content:unit("flare"):spawn(Team.sharded, 20 * 8, 20 * 8)
			for i = 1, 6 do
				Team.sharded:core().items:add(Vars.content:item("copper"), i * 7)
				-- To the tick of a snapshot: each is sent 200 ms after the last.
				local before = Vars.netServer.snapshotSyncTime
				repeat
					world:step(1)
				until Vars.netServer.snapshotSyncTime ~= before
				table.insert(moments, { sent = world:packets("a"), game = seen() })
			end
		end)()

		play(moments, function(loads, confirmed)
			assert.equal({ loads, confirmed }, { 1, 1 })
			assert.equal({ Vars.world:width(), Vars.world:height() }, { 60, 50 })
			assert.equal(Vars.world:tile(16, 10).build.block.name, "router")
			assert.equal(Vars.world:tile(5, 5):overlay().name, "ore-copper")
			assert.truthy(Vars.player.unit ~= nil and not Vars.player:dead())
		end)
	end,

	["a client follows a preset from round to round"] = function()
		local moments: { { sent: { any }, game: any } } = {}
		local hexes: { any } = {}
		closing(function()
			local world = Api.createWorld({
				mode = "hexPvp",
				config = { rings = 1, loadout = { { item = "dp-tin", amount = 60 } } },
				packs = { '{"name": "tin", "content": [{"type": "item", "name": "tin", "data": {}}]}' },
				seed = 3,
			})
			table.insert(open, world)
			local function moment()
				table.insert(moments, { sent = world:packets("a"), game = seen() })
			end
			world:join({ id = "a", name = "Ana", client = true })
			for _ = 1, 2 do
				world:apply("a", { type = "connectConfirm" })
				-- In a later round, the core makes the player's unit after a second, as after any death.
				for _ = 1, 7 do
					local before = Vars.netServer.snapshotSyncTime
					repeat
						world:step(1)
					until Vars.netServer.snapshotSyncTime ~= before
					moment()
				end
				table.insert(hexes, world:hexes())
				world:startRound()
			end
		end)()

		play(moments, function(loads, confirmed)
			assert.equal({ loads, confirmed }, { 2, 2 })
			local mine = 0
			assert.equal(#hexes[2], 7)
			for _, hex in hexes[2] do
				local core = Vars.world:build(hex.x, hex.y)
				assert.equal({ core.block.name, core.team.name }, { "core-shard", hex.team })
				mine += if core.team == Vars.player.team then 1 else 0
			end
			assert.equal({ mine, Vars.player:dead() }, { 1, false } :: { any })
			assert.equal(Vars.player.team:core().items:get(Vars.content:item("dp-tin")), 60)
		end)
	end,
})
