--!strict
-- Rodustry: original file (GPL-3.0).
-- What a server does for its snapshots of entities, by counts: what several players are told of is written once, and what nobody is to hear of isn't written.
local Api = require("../../src/api")
local Connections: any = require("../../src/api/Connections")
local EntityDeltas = require("../../src/net/EntityDeltas")
local EntityIO: any = require("../../src/core/entities/EntityIO")
local Groups: any = require("../../src/core/gen/Groups")
local Seq: any = require("../../src/core/arc/struct/Seq")
local Steady = require("../../src/net/Steady")
local Team: any = require("../../src/core/game/Team")
local Time: any = require("../../src/core/arc/util/Time")
local Vars: any = require("../../src/core/Vars")
local assert = require("../assert")
local keep = require("../keep")

-- deaf: whether the server hears nothing of what came. told: how often each entity was in what the last snapshot sent this player, by its id. got: those packets' bytes as upstream has them.
type Player = { id: string, reader: any, con: any, told: { [number]: number }, got: { string }, deaf: boolean }
type Scene = {
	world: any,
	players: { Player },
	join: (id: string, team: string) -> Player,
	-- Goes on until the server has written its next snapshot.
	snapshot: () -> (),
	spawn: (team: any, x: number, y: number) -> any,
}

-- A field with a core at each end, whose units stand still.
local function open(rules: any, run: (scene: Scene) -> ())
	local world: any = Api.createWorld({
		map = {
			width = 300,
			height = 40,
			blocks = {
				{ block = "core-shard", x = 10, y = 20 },
				{ block = "core-shard", x = 290, y = 20, team = "crux" },
			},
		},
		mode = "sandbox",
		rules = rules,
		seed = 4,
	} :: any)
	local players: { Player } = {}
	local ok, why = pcall(function()
		Vars.state.rules.canGameOver = false
		local provider = Vars.net.provider
		local function take()
			for _, one in players do
				for _, sent in world:packets(one.id) do
					local entities = EntityDeltas.is(sent.data) and EntityDeltas.ofEntities(sent.data)
					local packet = one.reader:read(sent.data)
					if entities then
						table.insert(one.got, buffer.tostring(packet.data))
						-- The second of its bytes on is its number (EntityDeltas).
						local made = one.con.deltas.sent[buffer.readu16(sent.data, 1)]
						for i = made.from, made.to do
							if made.left == nil or not made.left[i] then
								local entity = made.source.ids[i]
								one.told[entity] = (one.told[entity] or 0) + 1
							end
						end
					end
				end
				local heard = one.reader:received()
				if heard ~= nil and not one.deaf then
					world:apply(one.id, heard)
				end
			end
		end
		run({
			world = world,
			players = players,
			join = function(id: string, team: string): Player
				world:join({ id = id, name = id, team = team, client = true, deltas = true })
				world:packets(id)
				world:apply(id, { type = "connectConfirm" })
				local one: Player =
					{ id = id, reader = Api.packetReader(), con = provider:find(id), told = {}, got = {}, deaf = false }
				table.insert(players, one)
				return one
			end,
			snapshot = function()
				for _, one in players do
					one.told, one.got = {}, {}
				end
				local syncs = provider.syncs
				repeat
					world:step(1, 1)
					take()
				until provider.syncs > syncs
			end,
			spawn = function(team: any, x: number, y: number): any
				local unit = Vars.content:unit("dagger"):spawn(team, x * 8, y * 8)
				unit:apply(Vars.content:statusEffect("unmoving"), math.huge)
				return unit
			end,
		})
	end)
	world:close()
	if not ok then
		error(why, 0)
	end
end

return keep({ Vars, EntityIO, Steady, Time, Connections }, {
	["an entity that several teams see through the fog is written once, and nobody hears of what is hidden"] = function()
		Steady.FROM = math.huge
		open({ fog = true }, function(scene)
			local a, b = scene.join("a", "sharded"), scene.join("b", "crux")
			local provider = Vars.net.provider
			-- Crux's next to sharded's core, crux's at home, and sharded's at home.
			local both, theirs, ours =
				scene.spawn(Team.crux, 16, 20), scene.spawn(Team.crux, 285, 20), scene.spawn(Team.sharded, 14, 24)
			-- It shows whoever is near what is near it, so it sees `ours` as well.
			for _ = 1, 3 do
				scene.snapshot()
			end
			for _ = 1, 6 do
				local wrote, reused = provider.wrote, provider.reused
				scene.snapshot()
				assert.equal({ a.told[both.id], b.told[both.id] }, { 1, 1 })
				assert.equal({ a.told[theirs.id], b.told[theirs.id] } :: any, { nil, 1 } :: any)
				assert.equal(a.told[ours.id], 1)
				local seen, twice = 0, 0
				for _, entity in Groups.sync do
					local times = (a.told[entity.id] or 0) + (b.told[entity.id] or 0)
					seen += if times > 0 then 1 else 0
					twice += if times > 1 then 1 else 0
				end
				assert.truthy(twice >= 1, `{twice}`)
				assert.equal({ provider.wrote - wrote, provider.reused - reused }, { seen, twice })
			end
		end)
	end,

	["but not in a snapshot that comes later: it has moved"] = function()
		Steady.FROM = math.huge
		open({ fog = true }, function(scene)
			local a = scene.join("a", "sharded")
			local unit = scene.spawn(Team.sharded, 14, 20)
			scene.snapshot()
			local server, provider = Vars.netServer, Vars.net.provider
			local seq = Seq.new()
			seq:add(a.con.player)
			for i = 1, 3 do
				unit:set((14 + i) * 8, 160)
				local wrote = provider.wrote
				server:writeEntitySnapshotsTeam(Team.sharded, seq)
				assert.truthy(provider.wrote > wrote)
				local source = a.con.deltas.sent[a.con.deltas.number].source
				assert.equal(source.places[(table.find(source.ids, unit.id) :: number) * 3 - 2], (14 + i) * 8)
			end
		end)
	end,

	["a snapshot goes to each player once, however long it is"] = function()
		for _, fog in { false, true } do
			Steady.FROM = math.huge
			open({ fog = fog, unitCap = 100 }, function(scene)
				local a, b = scene.join("a", "sharded"), scene.join("b", "sharded")
				for i = 0, 59 do
					scene.spawn(Team.sharded, 14 + i % 10, 10 + i // 10 * 3)
				end
				local calls, bytes = 0, 0
				local send = a.con.send
				for _, one in { a, b } do
					one.con.send = function(con: any, packet: any, reliable: boolean)
						if packet.call == "entitySnapshot" then
							calls += 1
							bytes = buffer.len(packet.data)
						end
						send(con, packet, reliable)
					end
				end
				scene.snapshot()
				calls = 0
				scene.snapshot()
				-- Five of upstream's packets at least.
				assert.truthy(bytes > 4000, `{bytes}`)
				assert.equal(calls, 2)
				assert.equal(a.got, b.got)
				local units = 0
				for _, unit in Groups.unit do
					units += a.told[unit.id] or 0
				end
				assert.equal(units, Groups.unit:size())
				-- As before for whoever writes a snapshot otherwise.
				assert.equal(Vars.netServer.entitySnapshotSize, 800)
			end)
		end
	end,

	["a unit that is far from what anyone sees is written with every fifth snapshot, and when somebody looks"] = function()
		for _, from in { math.huge, 1 } do
			Steady.FROM, Steady.FULL = from, 300
			open({}, function(scene)
				local a, b = scene.join("a", "sharded"), scene.join("b", "sharded")
				local function look(one: Player, x: number)
					one.con.viewX, one.con.viewY, one.con.viewWidth, one.con.viewHeight = x * 8, 160, 400, 300
				end
				look(a, 20)
				look(b, 40)
				local near, far = scene.spawn(Team.crux, 30, 20), scene.spawn(Team.crux, 200, 20)
				local server = Vars.netServer
				local writes, wrote = server.writeEntity, {}
				-- What of it upstream's writing has: nothing for one that is passed over or left out.
				server.writeEntity = function(other: any, entity: any, stream: any)
					local at = other.syncStream:size()
					writes(other, entity, stream)
					if other.syncStream:size() > at then
						wrote[entity.id] = (wrote[entity.id] or 0) + 1
					end
				end
				-- It is new to both, and b hasn't heard of it the first time.
				b.deaf = true
				scene.snapshot()
				assert.equal({ a.told[far.id], b.told[far.id] }, { 1, 1 })
				scene.snapshot()
				assert.equal(b.told[far.id], 1)
				b.deaf = false
				-- What was sent at first has been heard of by now.
				for _ = 1, 3 do
					scene.snapshot()
				end
				wrote = {}
				for _ = 1, 10 do
					scene.snapshot()
				end
				assert.equal(wrote[far.id], 2)
				if from == math.huge then
					assert.equal(wrote[near.id], 10)
				end
				-- One of them looks there.
				look(b, 195)
				scene.snapshot()
				assert.equal(b.told[far.id], 1)
				wrote = {}
				for _ = 1, 5 do
					scene.snapshot()
				end
				if from == math.huge then
					assert.equal(wrote[far.id], 5)
				end
				-- And away again: nobody sees it.
				look(b, 40)
				for _ = 1, 3 do
					scene.snapshot()
				end
				wrote = {}
				for _ = 1, 10 do
					scene.snapshot()
				end
				assert.equal(wrote[far.id], 2)
				-- One that appears where nobody looks is told of twice, since the first may be lost. Not at its turn, which would do so in any case.
				local later = {}
				for i = 1, 5 do
					later[i] = scene.spawn(Team.crux, 220, 10 + i * 3)
				end
				b.deaf = true
				for _ = 1, 2 do
					scene.snapshot()
					for _, unit in later do
						assert.equal(b.told[unit.id], 1)
					end
				end
				b.deaf = false
				-- Someone who has just come is told of all, and again if it got lost.
				local c = scene.join("c", "sharded")
				c.deaf = true
				look(c, 20)
				for _ = 1, 2 do
					scene.snapshot()
					assert.equal(c.told[far.id], 1)
				end
				server.writeEntity = writes
			end)
		end
	end,

	["whoever looks somewhere else is told at once of what is there, whenever that is"] = function()
		for _, from in { math.huge, 1 } do
			Steady.FROM, Steady.FULL = from, 300
			open({}, function(scene)
				local a = scene.join("a", "sharded")
				local function look(x: number)
					a.con.viewX, a.con.viewY, a.con.viewWidth, a.con.viewHeight = x * 8, 160, 400, 300
				end
				-- Each has another turn among five snapshots.
				local units = {}
				for i = 1, 5 do
					units[i] = scene.spawn(Team.crux, 200, 10 + i * 3)
				end
				look(20)
				for phase = 1, 10 do
					for _ = 1, 5 + phase % 5 do
						scene.snapshot()
					end
					look(195)
					scene.snapshot()
					for i, unit in units do
						assert.equal(a.told[unit.id], 1, `{from}, {phase}: {i}`)
					end
					look(20)
				end
			end)
		end
	end,

	["a unit is written each time while someone may see it: a client that has said no view, and whoever plays it"] = function()
		Steady.FROM = math.huge
		open({}, function(scene)
			local a = scene.join("a", "sharded")
			local far = scene.spawn(Team.sharded, 200, 20)
			for _ = 1, 4 do
				scene.snapshot()
			end
			for _ = 1, 6 do
				scene.snapshot()
				assert.equal(a.told[far.id], 1)
			end
			a.con.viewX, a.con.viewY, a.con.viewWidth, a.con.viewHeight = 160, 160, 400, 300
			a.con.player:setUnit(far)
			for _ = 1, 6 do
				a.con.viewX = 160
				scene.snapshot()
				assert.equal(a.told[far.id], 1)
			end
		end)
	end,
})
