--!strict
-- Rodustry: original file (GPL-3.0).
-- A server that is asked what belts and pipes hold (src/api/Shown): the client then has what the server has, nothing else changes, and
-- a turn that the answer crossed on its way isn't undone.
local Api = require("../../src/api")
local Core: any = require("../../src/core/arc/Core")
local Items: any = require("../../src/core/content/Items")
local Liquids: any = require("../../src/core/content/Liquids")
local Shown = require("../../src/api/Shown")
local Team: any = require("../../src/core/game/Team")
local Vars: any = require("../../src/core/Vars")
local assert = require("../assert")
local gameclient = require("../gameclient")
local keep = require("../keep")

local open: { any } = {}

local function closing(fn: () -> ()): () -> ()
	return function()
		local ok, err = pcall(fn :: any)
		for _, world in open do
			world:close()
		end
		table.clear(open)
		if not ok then
			error(err, 0)
		end
	end
end

-- A belt from 12, 30 to 41, 30 behind a source, a pipe behind another below it, and Ana with a client.
local function create(rules: { [string]: any }?): any
	local blocks: { any } = {
		{ block = "core-shard", x = 10, y = 10 },
		{ block = "core-shard", x = 50, y = 40, team = "crux" },
		{ block = "conveyor", x = 52, y = 30, team = "crux" },
		{ block = "duo", x = 14, y = 10 },
		{ block = "item-source", x = 11, y = 30 },
		{ block = "liquid-source", x = 11, y = 33 },
	}
	for x = 12, 41 do
		table.insert(blocks, { block = "titanium-conveyor", x = x, y = 30, rotation = 0 })
		table.insert(blocks, { block = "conduit", x = x, y = 33, rotation = 0 })
	end
	local world =
		Api.createWorld({ map = { width = 60, height = 50, blocks = blocks } :: any, rules = rules, seed = 3 })
	table.insert(open, world)
	Vars.world:build(11, 30):configured(nil, Items.copper)
	Vars.world:build(11, 33):configured(nil, Liquids.water)
	assert.truthy(world:join({ id = "a", name = "Ana", client = true, deltas = true }))
	assert.equal({ world:apply("a", { type = "connectConfirm" }) }, { true })
	return world
end

local function pos(x: number, y: number): number
	return y * Shown.ROW + x
end

-- What each of the belt's and the pipe's pieces has, by its place.
local function held(): { [number]: string }
	local out = {}
	for x = 12, 41 do
		local belt, pipe = Vars.world:build(x, 30), Vars.world:build(x, 33)
		local ys = {}
		for i = 1, belt.len do
			ys[i] = `{belt.ids[i].name} {math.round(belt.ys[i] * 50)}`
		end
		out[pos(x, 30)] = `{belt.items.totalField}: {table.concat(ys, ", ")}`
		out[pos(x, 33)] = `{math.round(pipe.liquids:currentAmount() * 100)}`
	end
	return out
end

-- The answers among what was sent, and whether each has to arrive.
local function answers(sent: { any }): { any }
	local out = {}
	for _, one in sent do
		if one.reliable then
			local packet: any = Api.readPacket(one.data)
			if packet.call == "blockSnapshot" then
				table.insert(out, one)
			end
		end
	end
	return out
end

local function amount(one: any): number
	local packet: any = Api.readPacket(one.data)
	packet:handled()
	return packet.amount
end

local ALL: { number } = {}
for x = 12, 41 do
	table.insert(ALL, pos(x, 30))
	table.insert(ALL, pos(x, 33))
end

return keep({ Core, Vars }, {
	["a client has what the server has of a belt and a pipe that filled since it joined"] = closing(function()
		local world = create()
		local joined = world:packets("a")
		local before = held()
		world:step(400)
		world:packets("a")
		assert.equal({ world:apply("a", { type = "showBuildings", places = ALL }) }, { true })
		local sent = world:packets("a")
		assert.equal(#sent, 1)
		assert.equal(sent[1].reliable, true)
		assert.equal(amount(sent[1]), #ALL)
		local now = held()
		assert.truthy(now[pos(38, 30)] ~= before[pos(38, 30)] and now[pos(20, 33)] ~= before[pos(20, 33)])
		world:close()
		table.clear(open)
		local reader = Api.packetReader()
		gameclient.play({
			{
				sent = joined,
				look = function()
					assert.truthy(held()[pos(38, 30)] ~= now[pos(38, 30)])
				end,
			},
			{
				sent = sent,
				look = function()
					local mine = held()
					for place, has in now do
						-- as it reads one, a belt goes on by a tick
						local count = string.match(has, "^%d+")
						assert.equal(string.match(mine[place], "^%d+"), count, `{place}: {mine[place]} for {has}`)
					end
				end,
			},
		}, function(loads)
			assert.equal(loads, 1)
		end, function(data)
			return reader:read(data)
		end)
	end),

	["the server's game is the same whoever asks"] = closing(function()
		local hashes = {}
		for turn = 1, 2 do
			local world = create()
			for _ = 1, 40 do
				world:step(7)
				if turn == 2 then
					assert.equal({ world:apply("a", { type = "showBuildings", places = ALL }) }, { true })
				end
			end
			hashes[turn] = world:hash()
			world:close()
			table.clear(open)
		end
		assert.equal(hashes[2], hashes[1])
	end),

	["only what hands things on is shown, once, and to who asks"] = closing(function()
		local world = create()
		world:join({ id = "b", name = "Bo", client = true })
		world:apply("b", { type = "connectConfirm" })
		world:packets("a")
		world:packets("b")
		local function ask(places: { number }): { any }
			assert.equal({ world:apply("a", { type = "showBuildings", places = places }) }, { true })
			return answers(world:packets("a"))
		end
		-- a turret, a core, bare ground, off the map
		assert.equal(#ask({ pos(14, 10), pos(10, 10), pos(30, 20), pos(100, 5), pos(5, 100) }), 0)
		assert.equal(#ask({}), 0)
		local sent = ask({ pos(12, 30), pos(12, 30), pos(14, 10), pos(13, 30), pos(52, 30) })
		assert.equal(#sent, 1)
		assert.equal(amount(sent[1]), 3)
		assert.equal(#world:packets("b"), 0)
	end),

	["what a fog hides isn't shown"] = closing(function()
		local world = create({ fog = true })
		world:step(60)
		world:packets("a")
		assert.equal({ world:apply("a", { type = "showBuildings", places = { pos(52, 30), pos(12, 30) } }) }, { true })
		local sent = answers(world:packets("a"))
		assert.equal(#sent, 1)
		assert.equal(amount(sent[1]), 1, "their own")
	end),

	["one who only watches is shown what those see whom they watch, or all"] = closing(function()
		local world = create({ fog = true })
		assert.truthy(world:join({ id = "w", name = "Wim", watches = { player = "a" }, client = true, deltas = true }))
		assert.truthy(world:join({
			id = "v",
			name = "Vic",
			watches = { everything = true },
			client = true,
			deltas = true,
		}))
		for id, seen in { w = 1, v = 2 } do
			local places = { pos(52, 30), pos(12, 30) }
			assert.equal(
				{ world:apply(id, { type = "showBuildings", places = places }) },
				{ false, "the player's client is still loading the world" } :: { any }
			)
			assert.equal({ world:apply(id, { type = "connectConfirm" }) }, { true })
			world:step(30)
			world:packets(id)
			assert.equal({ world:apply(id, { type = "showBuildings", places = places }) }, { true })
			local sent = answers(world:packets(id))
			assert.equal(#sent, 1, id)
			assert.equal(amount(sent[1]), seen, id)
		end
	end),

	["who turns or sets what they were just shown is shown it again"] = closing(function()
		local world = create()
		Vars.world:tile(20, 20):setNet(Vars.content:block("unloader"), Team.sharded, 0)
		world:step(1)
		local function again(intent: any): number
			world:packets("a")
			assert.equal({ world:apply("a", intent) }, { true })
			return #answers(world:packets("a"))
		end
		local turn = { type = "rotateBlock", build = { x = 20, y = 30 }, direction = true }
		local set = { type = "tileConfig", build = { x = 20, y = 20 }, value = { item = "lead" } }
		assert.equal(again(turn), 0, "nobody was shown it")
		assert.equal(again(set), 0)
		assert.equal(again({ type = "showBuildings", places = { pos(20, 30), pos(20, 20) } }), 1)
		assert.equal(again(turn), 1)
		assert.equal(again({ type = "rotateBlock", build = { x = 21, y = 30 }, direction = true }), 0, "another")
		-- What it says is how the building is now.
		world:packets("a")
		assert.equal({ world:apply("a", set) }, { true })
		local sent = answers(world:packets("a"))
		assert.equal(#sent, 1)
		assert.equal(Vars.world:build(20, 20).sortItem, Items.lead)
		-- After a while it counts no longer, but not as soon as others are shown.
		local con = Vars.net.provider:find("a")
		con.shown.at -= Shown.RECENT
		assert.equal(again({ type = "showBuildings", places = { pos(30, 30) } }), 1)
		assert.equal(again(turn), 1)
		con.shown.at -= 2 * Shown.RECENT
		assert.equal(again(turn), 0)
	end),

	["a client has the shield down that broke since it joined"] = closing(function()
		local world = create()
		Vars.world:tile(20, 20):setNet(Vars.content:block("force-projector"), Team.sharded, 0)
		world:step(1)
		world:packets("a")
		-- One more who joins, as it is up.
		assert.truthy(world:join({ id = "b", name = "Bo", client = true, deltas = true }))
		assert.equal({ world:apply("b", { type = "connectConfirm" }) }, { true })
		local joined = world:packets("b")
		local shield = Vars.world:build(20, 20)
		shield.broken, shield.buildup = true, shield.block.shieldHealth
		world:step(1)
		world:packets("b")
		assert.equal({ world:apply("b", { type = "showBuildings", places = { pos(20, 20) } }) }, { true })
		local sent = world:packets("b")
		local buildup = shield.buildup
		world:close()
		table.clear(open)
		local reader = Api.packetReader()
		gameclient.play({
			{
				sent = joined,
				look = function()
					assert.equal(Vars.world:build(20, 20).broken, false)
				end,
			},
			{
				sent = sent,
				look = function()
					assert.equal(Vars.world:build(20, 20).broken, true)
					assert.near(Vars.world:build(20, 20).buildup, buildup, 1)
				end,
			},
		}, function(loads)
			assert.equal(loads, 1)
		end, function(data)
			return reader:read(data)
		end)
	end),

	["a client has no more in a drill at a belt than the server, where the belt was blocked as it joined"] = closing(
		function()
			local world = create()
			Vars.world:tile(42, 30):setNet(Vars.content:block("mechanical-drill"), Team.sharded, 0)
			local drill = Vars.world:build(42, 30)
			drill.items:add(Items.scrap, 10)
			assert.truthy(world:join({ id = "b", name = "Bo", client = true, deltas = true }))
			assert.equal({ world:apply("b", { type = "connectConfirm" }) }, { true })
			local joined = world:packets("b")
			drill.items:clear()
			assert.equal({ world:apply("b", { type = "showBuildings", places = { pos(42, 30) } }) }, { true })
			local sent = world:packets("b")
			world:close()
			table.clear(open)
			local reader = Api.packetReader()
			gameclient.play({
				{
					sent = joined,
					look = function()
						assert.equal(Vars.world:build(42, 30).items:get(Items.scrap), 10)
					end,
				},
				{
					sent = sent,
					look = function()
						assert.equal(Vars.world:build(42, 30).items:get(Items.scrap), 0)
					end,
				},
			}, function(loads)
				assert.equal(loads, 1)
			end, function(data)
				return reader:read(data)
			end)
		end
	),

	["a client has what a drill on a pipe has drunk since it joined"] = closing(function()
		local world = create()
		Vars.world:tile(42, 33):setNet(Vars.content:block("mechanical-drill"), Team.sharded, 0)
		assert.truthy(world:join({ id = "b", name = "Bo", client = true, deltas = true }))
		assert.equal({ world:apply("b", { type = "connectConfirm" }) }, { true })
		local joined = world:packets("b")
		world:step(400)
		world:packets("b")
		local drill = Vars.world:build(42, 33)
		local water = drill.liquids:get(Liquids.water)
		assert.truthy(water > drill.block.liquidCapacity / 2, "it got none")
		assert.equal({ world:apply("b", { type = "showBuildings", places = { pos(42, 33) } }) }, { true })
		local sent = world:packets("b")
		world:close()
		table.clear(open)
		local reader = Api.packetReader()
		gameclient.play({
			{
				sent = joined,
				look = function()
					assert.equal(Vars.world:build(42, 33).liquids:get(Liquids.water), 0)
				end,
			},
			{
				sent = sent,
				look = function()
					assert.near(Vars.world:build(42, 33).liquids:get(Liquids.water), water, 1)
				end,
			},
		}, function(loads)
			assert.equal(loads, 1)
		end, function(data)
			return reader:read(data)
		end)
	end),

	["a belt that is turned after it was shown points where the server's does"] = closing(function()
		local world = create()
		assert.truthy(world:join({ id = "b", name = "Bo", client = true, deltas = true }))
		assert.equal({ world:apply("b", { type = "connectConfirm" }) }, { true })
		local joined = world:packets("a")
		local show = { type = "showBuildings", places = { pos(20, 30), pos(25, 30) } }
		-- Their own turn, and another's in the update in which they ask.
		assert.equal({ world:apply("a", show) }, { true })
		local turns = { type = "rotateBlock", build = { x = 20, y = 30 }, direction = true }
		assert.equal({ world:apply("a", turns) }, { true })
		assert.equal(
			{ world:apply("b", { type = "rotateBlock", build = { x = 25, y = 30 }, direction = false }) },
			{ true }
		)
		assert.equal({ world:apply("a", show) }, { true })
		-- What may be lost goes its own way, which is behind here (roblox/server/Link).
		local sent: { any }, loose: { any } = {}, {}
		for _, one in world:packets("a") do
			table.insert(if one.reliable then sent else loose, one)
		end
		table.move(loose, 1, #loose, #sent + 1, sent)
		assert.equal({ Vars.world:build(20, 30).rotation, Vars.world:build(25, 30).rotation }, { 1, 3 })
		world:close()
		table.clear(open)
		local reader = Api.packetReader()
		gameclient.play({
			{ sent = joined },
			{
				sent = sent,
				look = function()
					assert.equal({ Vars.world:build(20, 30).rotation, Vars.world:build(25, 30).rotation }, { 1, 3 })
				end,
			},
		}, function(loads)
			assert.equal(loads, 1)
		end, function(data)
			return reader:read(data)
		end)
	end),

	["what a client asks is checked"] = closing(function()
		local world = create()
		assert.truthy(world:join({ id = "b", name = "Bo" }))
		local function says(id: string, places: any, more: any?): string?
			local ok, why = world:apply(id, { type = "showBuildings", places = places, more = more })
			assert.equal(ok, why == nil)
			return why
		end
		assert.equal(says("b", {}), "this player has no client")
		assert.equal(says("a", { -1 }), "places[1] is off the map")
		assert.equal(says("a", { 2147483647 }), nil)
		local many = table.create(Shown.MOST + 1, 5)
		for _, wrong in { 5, "a", { 1.5 }, { "1" }, { 0 / 0 }, { 1e300 }, many } :: { any } do
			assert.truthy(says("a", wrong) ~= nil, tostring(wrong))
		end
		assert.truthy(says("a", nil) ~= nil)
		assert.truthy(says("a", {}, 1) ~= nil)
		world:join({ id = "c", name = "Cy", client = true })
		assert.equal(says("c", {}), "the player's client is still loading the world")
	end),
})
