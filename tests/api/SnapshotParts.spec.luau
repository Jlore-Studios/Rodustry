--!strict
-- Rodustry: original file (GPL-3.0).
-- A snapshot of many entities that a server writes in parts, one in each of a few updates (Connections.PARTS): each entity is in one of them, once a snapshot and
-- as often as before, whatever the server's updates are, and a client shows each just as it did.
local Api = require("../../src/api")
local Connections: any = require("../../src/api/Connections")
local EntityIO: any = require("../../src/core/entities/EntityIO")
local Groups: any = require("../../src/core/gen/Groups")
local Steady = require("../../src/net/Steady")
local Team: any = require("../../src/core/game/Team")
local Time: any = require("../../src/core/arc/util/Time")
local Vars: any = require("../../src/core/Vars")
local assert = require("../assert")
local gameclient = require("../gameclient")
local keep = require("../keep")

local UNITS = 90

type Places = { [number]: { x: number, y: number } }
type Update = { sent: { any }, at: number, places: Places, told: { [number]: boolean }, syncs: number }

-- So many updates of a server with a crowd that walks. What it sent one player with deltas, and of which entities each update wrote a snapshot.
-- lengths: how many ticks each has, by its number.
local function serve(
	updates: number,
	lengths: ((i: number) -> number)?,
	options: { units: number?, rules: any, plain: boolean? }?
): { Update }
	local given: any = options or {}
	local world = Api.createWorld({
		map = {
			width = 200,
			height = 60,
			blocks = {
				{ block = "core-shard", x = 190, y = 30 },
				{ block = "core-shard", x = 10, y = 30, team = "crux" },
			},
		},
		mode = "sandbox",
		rules = given.rules,
		seed = 4,
	} :: any)
	local out: { Update } = {}
	local server = Vars.netServer
	local writes = server.writeEntity
	local ok, why = pcall(function()
		Vars.state.rules.canGameOver = false
		world:join({ id = "a", name = "a", client = true, deltas = true })
		local first = world:packets("a")
		table.insert(out, { sent = first, at = Time.globalTime, places = {}, told = {}, syncs = 0 })
		world:apply("a", { type = "connectConfirm" })
		if given.plain then
			world:join({ id = "b", name = "b", client = true })
			world:apply("b", { type = "connectConfirm" })
		end
		for i = 1, given.units or UNITS do
			local kind = if i % 5 == 0 then "nova" elseif i % 7 == 0 then "flare" else "dagger"
			Vars.content:unit(kind):spawn(Team.crux, 160 + i % 9 * 34, 50 + i // 9 * 36)
		end
		local told: { [number]: boolean } = {}
		server.writeEntity = function(other: any, entity: any, stream: any)
			local at = other.syncStream:size()
			writes(other, entity, stream)
			if other.syncStream:size() > at then
				assert.equal(told[entity.id], nil, "twice in an update")
				told[entity.id] = true
			end
		end
		local reader = Api.packetReader()
		for i = 1, updates do
			told = {}
			local length = if lengths ~= nil then lengths(i) else 1
			world:step(length, length)
			local sent = world:packets("a")
			for _, one in sent do
				reader:read(one.data)
			end
			local intent = reader:received()
			if intent ~= nil then
				world:apply("a", intent)
			end
			local places: Places = {}
			for _, unit in Groups.unit do
				places[unit.id] = { x = unit.x, y = unit.y }
			end
			table.insert(
				out,
				{ sent = sent, at = Time.globalTime, places = places, told = told, syncs = Vars.net.provider.syncs }
			)
		end
	end)
	server.writeEntity = writes
	world:close()
	if not ok then
		error(why, 0)
	end
	return out
end

local function size(of: { [any]: any }): number
	local n = 0
	for _ in of do
		n += 1
	end
	return n
end

-- In how many updates any were told of, the most in one, and the most and the fewest updates from one time to the next for any unit.
local function rhythm(updates: { Update }, from: number): (number, number, number, number)
	local with, most, longest, shortest = 0, 0, 0, math.huge
	local last: { [number]: number } = {}
	for i, update in updates do
		local n = size(update.told)
		if i > from then
			with += if n > 0 then 1 else 0
			most = math.max(most, n)
		end
		for id in update.told do
			if update.places[id] ~= nil then
				if last[id] ~= nil and i > from then
					longest = math.max(longest, i - last[id])
					shortest = math.min(shortest, i - last[id])
				end
				last[id] = i
			end
		end
	end
	return with, most, longest, shortest
end

return keep({ Vars, EntityIO, Steady, Time, Connections }, {
	["each entity goes with every snapshot, a third of them in each of three updates"] = function()
		Steady.FROM = math.huge
		Connections.PARTS = 1
		local with, most, longest, shortest = rhythm(serve(240), 60)
		assert.truthy(most >= UNITS, `{most}`)
		assert.equal({ with, longest, shortest }, { 15, 12, 12 })

		Connections.PARTS = 3
		with, most, longest, shortest = rhythm(serve(240), 60)
		assert.truthy(most <= UNITS / 3 + 5, `{most}`)
		assert.equal({ with, longest, shortest }, { 45, 12, 12 })
	end,

	["a server whose updates are longer has fewer parts, and with one update a snapshot one"] = function()
		Steady.FROM = math.huge
		Connections.PARTS = 3
		-- Three updates of four ticks from one to the next.
		local with, most, longest, shortest = rhythm(
			serve(90, function()
				return 4
			end),
			20
		)
		-- Two parts: a third would be written in the last update before the next snapshot.
		assert.truthy(most <= UNITS / 2 + 5 and most >= UNITS / 2 - 5, `{most}`)
		assert.truthy(with >= 45, `{with}`)
		assert.equal({ longest, shortest }, { 3, 3 })
	end,

	["an entity is left out of no snapshot when updates get longer or shorter"] = function()
		Steady.FROM = math.huge
		-- More than there is time for when updates get longer: some are left then.
		Connections.PARTS = 5
		local updates = serve(400, function(i)
			-- A dozen from one snapshot to the next, and then three.
			return if i // 30 % 2 == 1 then 4 else 1
		end)
		-- What each has been told of since the server began the last but one.
		local since: { [number]: number } = {}
		for i, update in updates do
			for id in update.told do
				since[id] = update.syncs
			end
			if i > 60 then
				for id in update.places do
					assert.truthy(since[id] ~= nil and update.syncs - since[id] <= 1, `update {i}: {id}`)
				end
			end
		end
	end,

	["few entities, a fog, and a client without deltas have it whole"] = function()
		Steady.FROM = math.huge
		Connections.PARTS = 3
		assert.equal((rhythm(serve(180, nil, { units = 20 } :: any), 60)), 10)
		assert.equal((rhythm(serve(180, nil, { rules = { fog = true } }), 60)), 10)
		assert.equal((rhythm(serve(180, nil, { plain = true } :: any), 60)), 10)
	end,

	["and a client shows each unit where the server had it when it was last told, as before"] = function()
		for _, from in { math.huge, 20 } do
			Steady.FROM, Steady.FULL = from, 100
			Connections.PARTS = 3
			local updates = serve(300)
			local reader: any = nil
			local moments: { any } = {}
			local last: { [number]: { x: number, y: number } } = {}
			local held = 0
			-- Without steady the least that a client's whole milliseconds are off, and else the bound.
			local most = if from == math.huge then 0.3 else Steady.MOST_AWAY + 0.2
			for i, update in updates do
				if i > 1 then
					table.insert(moments, {
						sent = {},
						look = function()
							Time.globalTime = update.at
							for _, unit in Groups.unit do
								unit:interpolate()
							end
							for id in update.told do
								local unit, was = Groups.unit:getByID(id), last[id]
								if unit ~= nil and was ~= nil and i > 60 and from == math.huge then
									held += 1
									assert.near(unit.x, was.x, most, `update {i}`)
									assert.near(unit.y, was.y, most, `update {i}`)
								end
								last[id] = update.places[id]
							end
							if from ~= math.huge and i > 72 then
								-- 200 ms ago, whenever that is looked at.
								for _, unit in Groups.unit do
									local was = updates[i - 12].places[unit.id]
									if was ~= nil and unit.type.name ~= "flare" then
										held += 1
										assert.near(unit.x, was.x, most + 1.5, `update {i}`)
										assert.near(unit.y, was.y, most + 1.5, `update {i}`)
									end
								end
							end
						end,
					})
				end
				table.insert(moments, { sent = update.sent })
			end
			gameclient.play(moments, function() end, function(data: buffer): any
				reader = reader or Api.packetReader()
				local packet = reader:read(data)
				EntityIO.leastSpacing = 200
				EntityIO.spacing = if packet ~= nil then packet.spacing else nil
				return packet or { call = "", handled = function() end }
			end)
			assert.truthy(held > 1000, `{held}`)
		end
	end,

	["a server that closes in the middle of one forgets the rest"] = function()
		Connections.PARTS = 3
		local provider: any = nil
		local midway = false
		pcall(serve, 400, function(i): number
			provider = Vars.net.provider
			if i > 30 and next(provider.left) ~= nil then
				-- serve() closes the world.
				midway = true
				error("enough", 0)
			end
			return 1
		end)
		assert.truthy(midway)
		assert.equal(next(provider.left), nil)
	end,
})
