--!strict
-- Rodustry: original file (GPL-3.0).
-- The start of a campaign with a server as its host, played as its owner's client would, over intents alone: groundZero's
-- tutorial, its waves, its capture, the research that frozenForest needs, the launch there, and the state that all this
-- goes on from. Another player is there throughout, whose client is given nothing but the server's packets.
local Core: any = require("../../src/core/arc/Core")
local FileSystem = require("../../src/core/java/FileSystem")
local Groups: any = require("../../src/core/gen/Groups")
local Vars: any = require("../../src/core/Vars")
local assert = require("../assert")
local gameclient = require("../gameclient")
local hostcampaign = require("../hostcampaign")
local keep = require("../keep")

local events = hostcampaign.events

type Plan = { x: number, y: number, block: string, rotation: number }

-- A player at the controls. Every wait has an end, so that a game that goes wrong fails here.
local function bot(world: any, id: string)
	local self = { heard = {} :: { any } }

	function self.step(ticks: number)
		world:step(ticks)
		for _, event in events(world) do
			table.insert(self.heard, event)
		end
	end

	function self.ask(intent: any)
		local ok, why = world:apply(id, intent)
		assert.truthy(ok, `{intent.type} {intent.content or intent.sector or ""}: {why}`)
	end

	function self.has(item: string): number
		return world:campaign().sector.items[item] or 0
	end

	function self.wait(what: string, done: () -> boolean)
		for _ = 1, 200 do
			if done() then
				return
			end
			self.step(60)
		end
		error(`waited in vain for {what}`)
	end

	-- Mines one tile by hand, from beside the core.
	function self.mine(item: string, at: { x: number, y: number }, amount: number)
		self.wait(item, function()
			local x, y = 129 * 8, 52 * 8
			self.ask({ type = "clientSnapshot", x = x, y = y, mining = at })
			return self.has(item) >= amount
		end)
		self.ask({ type = "clientSnapshot", x = 129 * 8, y = 52 * 8 })
	end

	function self.research(content: string)
		self.ask({ type = "research", content = content })
		assert.truthy(table.find(world:campaign().researched, content) ~= nil, content)
	end

	-- Builds from (x, y), in tiles.
	function self.build(x: number, y: number, plans: { Plan })
		self.wait(plans[1].block, function()
			local left = {}
			for _, plan in plans do
				local build = Vars.world:build(plan.x, plan.y)
				if (build == nil or build.block.name ~= plan.block) and #left < 20 then
					table.insert(left, plan)
				end
			end
			self.ask({ type = "clientSnapshot", x = x * 8, y = y * 8, plans = left, building = #left > 0 })
			return #left == 0
		end)
	end

	-- Takes items out of the core into a building.
	function self.feed(item: string, x: number, y: number)
		self.ask({ type = "clientSnapshot", x = 132 * 8, y = 59 * 8 })
		self.step(40)
		self.ask({ type = "requestItem", build = { x = 129, y = 55 }, item = item, amount = 14 })
		self.step(2)
		-- A turret can be shot in the meantime.
		if Vars.world:build(x, y) ~= nil then
			self.ask({ type = "transferInventory", build = { x = x, y = y } })
		end
		self.step(40)
	end

	return self
end

local function conveyors(plans: { Plan }, x: number, y: number, x2: number, y2: number, rotation: number)
	for i = 0, math.max(math.abs(x2 - x), math.abs(y2 - y)) do
		local at = { x = x + i * math.sign(x2 - x), y = y + i * math.sign(y2 - y) }
		table.insert(plans, { x = at.x, y = at.y, block = "conveyor", rotation = rotation })
	end
end

local function each(plans: { Plan }, block: string, at: { { number } })
	for _, one in at do
		table.insert(plans, { x = one[1], y = one[2], block = block, rotation = if block == "duo" then 1 else 0 })
	end
end

-- What a client knows of a campaign's sector: it has the host's, its objectives and what is researched.
local function sectorSeen(): any
	local rules = Vars.state.rules
	local open, researched = {}, {}
	for i = 0, rules.objectives.all.size - 1 do
		if not rules.objectives.all:get(i).completed then
			table.insert(open, i)
		end
	end
	for _, content in rules.researched do
		-- Later unlocks are told whatever they are of. The world that is sent has those with a place in a tree.
		if content.techNode ~= nil then
			table.insert(researched, content.name)
		end
	end
	table.sort(researched)
	return {
		sector = rules.sector.id,
		planet = rules.sector.planet.name,
		campaign = Vars.state:isCampaign(),
		winWave = rules.winWave,
		open = open,
		researched = researched,
	}
end

return keep({ Core, Vars, FileSystem }, {
	["groundZero is played, captured and left for frozenForest, and the campaign goes on from its state"] = hostcampaign.closing(
		function()
			local world = hostcampaign.create()
			world:join({ id = "a", name = "Ana", owner = true, admin = true })
			world:join({ id = "b", name = "Ben", client = true })
			world:apply("b", { type = "connectConfirm" })
			local ana = bot(world, "a")
			local moments: { any } = {}
			-- What Ben's client was sent up to now, and what it has to have then.
			local function moment()
				-- to a tick with a snapshot of all
				ana.step(30)
				local before = Vars.netServer.snapshotSyncTime
				repeat
					ana.step(1)
				until Vars.netServer.snapshotSyncTime ~= before
				local want, wantResearched = sectorSeen(), {}
				for _, name in world:campaign().researched do
					table.insert(wantResearched, name)
				end
				table.sort(wantResearched)
				want.researched = wantResearched
				table.insert(moments, {
					sent = world:packets("b"),
					game = gameclient.seen(),
					look = function()
						assert.equal(sectorSeen(), want)
						for _, name in wantResearched do
							local block = Vars.content:block(name)
							-- (The water in the tree is the liquid.)
							assert.truthy(block == nil or block.techNode == nil or block:unlockedNowHost(), name)
						end
						local duo = Vars.content:block("duo")
						assert.equal(duo:unlockedNowHost(), table.find(wantResearched, "duo") ~= nil)
					end,
				})
			end
			moment()

			-- The tutorial: a little copper by hand, then drills.
			ana.mine("copper", { x = 129, y = 49 }, 60)
			ana.research("mechanical-drill")
			ana.research("conveyor")
			ana.mine("copper", { x = 129, y = 49 }, 90)
			local plans: { Plan } = {}
			conveyors(plans, 129, 45, 129, 53, 1)
			each(plans, "mechanical-drill", { { 127, 45 }, { 130, 45 }, { 127, 47 }, { 130, 47 } })
			ana.build(129, 51, plans)
			moment()

			-- What the drills would take a quarter of an hour for.
			local core = Vars.state.rules.defaultTeam:core()
			core.items:add(Vars.content:item("copper"), 3500)
			plans = {}
			conveyors(plans, 110, 44, 110, 54, 1)
			conveyors(plans, 110, 55, 127, 55, 0)
			each(plans, "mechanical-drill", { { 108, 44 }, { 111, 44 }, { 108, 46 }, { 111, 46 }, { 108, 48 } })
			ana.build(116, 52, plans)
			ana.wait("lead", function()
				return ana.has("lead") >= 25
			end)
			core.items:add(Vars.content:item("lead"), 2000)
			for _, name in { "duo", "copper-wall", "junction", "router", "scatter" } do
				ana.research(name)
			end
			local guns = { { 127, 62 }, { 131, 62 } }
			plans = {}
			each(plans, "duo", guns)
			ana.build(129, 58, plans)
			for _, at in guns do
				ana.feed("copper", at[1], at[2])
			end
			plans = {}
			for x = 126, 131 do
				table.insert(plans, { x = x, y = 64, block = "copper-wall", rotation = 0 })
			end
			ana.build(129, 58, plans)
			-- Drills beside turrets feed them.
			local fed = { { 131, 51 }, { 132, 51 }, { 136, 51 }, { 136, 49 }, { 126, 47 }, { 126, 45 }, { 132, 45 } }
			plans = {}
			each(plans, "duo", fed)
			ana.build(129, 54, plans)
			-- Where the enemy comes down, east of the first two.
			local north: { { number } } = {}
			for x = 133, 141, 2 do
				for y = 62, 66, 2 do
					table.insert(north, { x, y })
				end
			end
			plans = {}
			each(plans, "duo", north)
			ana.build(134, 60, plans)
			for _, at in north do
				table.insert(guns, at)
			end
			ana.wait("the first wave", function()
				return Vars.state.wave > 1
			end)
			ana.build(129, 58, { { x = 128, y = 68, block = "scatter", rotation = 1 } })
			ana.feed("lead", 128, 68)

			-- Its waves. An admin may call the next one, as upstream's button does.
			ana.wait("the capture", function()
				for _, at in guns do
					local build = Vars.world:build(at[1], at[2])
					if build ~= nil and build.block.name == "duo" and build.totalAmmo < 10 then
						ana.feed("copper", at[1], at[2])
					end
				end
				local state = Vars.state
				if state.rules.waveTimer and state.enemies < 5 and state.wave < state.rules.winWave then
					local who = Groups.player:find(function(player: any): boolean
						return player.name == "Ana"
					end)
					ana.ask({ type = "adminRequest", other = who.id, action = "wave" })
				end
				assert.equal(world:status().gameOver, false)
				return world:campaign().sector.captured
			end)
			moment()
			local captured, opened = 0, 0
			for _, event in ana.heard do
				if event.type == "sectorCaptured" then
					captured += 1
					assert.equal(
						event,
						{ type = "sectorCaptured", planet = "serpulo", id = 170, name = "groundZero", first = true } :: any
					)
				elseif event.type == "unlocked" and event.content == "frozenForest" then
					opened += 1
				end
			end
			assert.equal({ captured, opened }, { 1, 1 })

			-- The launch: its core and what it takes along are paid by groundZero.
			local before = world:campaign().sector.items
			table.clear(ana.heard)
			local tick = world:status().tick
			ana.ask({ type = "playSector", sector = "frozenForest" })
			local campaign = world:campaign()
			assert.equal(campaign.sector.name, "frozenForest")
			assert.equal({ campaign.sector.wave, campaign.sector.winWave }, { 1, 15 } :: { any })
			assert.equal(world:status().tick, tick)
			assert.equal(#campaign.sectors, 2)
			local left: any
			for _, sector in campaign.sectors do
				if sector.name == "groundZero" then
					left = sector
				end
			end
			assert.equal({ left.hasBase, left.captured }, { true, true })
			assert.truthy(before.copper - (left.items.copper or 0) >= 1000, "groundZero paid for the core")
			assert.truthy(before.lead - (left.items.lead or 0) >= 800, "groundZero paid for the core")
			-- Ana stayed. Ben is back as soon as his client has loaded it.
			assert.equal(#world:players(), 1)
			assert.equal({ world:apply("b", { type = "connectConfirm" }) }, { true })
			assert.equal(#world:players(), 2)
			moment()
			assert.equal(ana.heard[1].type, "sectorStarted")
			assert.equal(ana.heard[1].launched, true)
			ana.step(300)

			local data = world:saveCampaign()
			local status, hall = world:status(), world:campaign()
			world:close()
			local loads = 0
			gameclient.play(moments, function(count)
				loads = count
			end)
			assert.equal(loads, 2)

			-- On from the same place, and back to the base that was left.
			local again = hostcampaign.create({ campaign = { state = data } })
			local now, there = again:status(), again:campaign()
			assert.equal(there, hall)
			assert.equal(
				{ now.wave, now.waveCountdown, now.buildings, now.teams } :: { any },
				{ status.wave, status.waveCountdown, status.buildings, status.teams } :: { any }
			)
			again:join({ id = "a", name = "Ana", owner = true })
			again:step(60)
			assert.equal({ again:apply("a", { type = "playSector", sector = "groundZero" }) }, { true })
			assert.equal(again:campaign().sector.name, "groundZero")
			assert.equal(again:campaign().sector.captured, true)
			assert.equal(Vars.world:build(129, 50).block.name, "conveyor")
			again:step(60)
			assert.equal(again:status().gameOver, false)
			local started = events(again, "sectorStarted")
			assert.equal(started[#started].launched, false)
		end
	),
})
