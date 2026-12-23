--!strict
-- Rodustry: original file (GPL-3.0).
-- A campaign's owner goes to another sector, which takes seconds to make: the server rests meanwhile, as with a round's world
-- (Start.spec), everyone hears that a world loads, and nothing gets to the game until it is there.

local assert = require("../assert")
local campaigns = require("./campaigns")
local Core = require("../../src/core/arc/Core") :: any
local FileSystem = require("../../src/core/java/FileSystem") :: any
local keep = require("../keep")
local Threads = require("../../src/core/arc/util/Threads") :: any
local Vars = require("../../src/core/Vars") :: any

local setup, campaign, capture = campaigns.setup, campaigns.campaign, campaigns.capture
local sector, pass, told, kept = campaigns.sector, campaigns.pass, campaigns.told, campaigns.kept

local LAUNCH = { type = "playSector", sector = "frozenForest" }

-- Beats until what is at work on the game is done. Returns how many it took.
local function settle(it: any): number
	local beats, work = 0, it.server.game.loading
	while it.server.game.loading == work do
		it.beat(1)
		beats += 1
		assert.truthy(beats < 10000, "it is never done")
	end
	return beats
end

local warm = false

-- setup, after one trip that nothing slows down: Lune's require yields as a module is loaded, and no beat ends that.
local function slowly(body: (it: any) -> ()): () -> ()
	return function()
		if not warm then
			warm = true
			setup(function(it)
				it.start(campaign(it, { store = nil }))
				local ana = it.enter("ana")
				it.beat(2)
				capture()
				ana.link:send(LAUNCH)
				assert.equal(sector(it), "frozenForest")
				it.server:stop()
			end)()
		end
		setup(body)()
	end
end

-- Ana, who can launch, and Bo in her campaign.
local function begin(it: any, more: any?): (any, any)
	it.start(campaign(it, more))
	local ana, bo = it.enter("ana"), it.enter("bo")
	it.beat(2)
	capture()
	it.beat(1)
	table.clear(ana.packets)
	table.clear(bo.packets)
	return ana, bo
end

local function names(it: any): { string }
	local out = {}
	for _, player in it.server:players() do
		table.insert(out, player.name)
	end
	return out
end

return keep({ Core, Vars, FileSystem }, {
	["whoever is there sees that a world loads, and what they do meanwhile waits"] = slowly(function(it)
		local ana, bo = begin(it, { store = nil })
		it.look = 0.03
		local launch = coroutine.create(function()
			ana.link:send(LAUNCH)
		end)
		assert.truthy(coroutine.resume(launch))
		assert.truthy(it.server.game.loading ~= nil)
		local state = Vars.state
		-- Until the old sector is saved.
		local beats = 0
		while rawequal(Vars.state, state) do
			it.beat(1)
			beats += 1
			assert.truthy(beats < 1000)
		end
		it.beat(1)
		assert.truthy(it.server.game.loading ~= nil)
		assert.equal({ #told(bo, "worldDataBegin"), #told(ana, "worldDataBegin") }, { 1, 1 })

		-- One comes, one goes, and one writes something.
		local cy = it.enter("cy")
		it.leave(bo)
		ana.link:send({ type = "research", content = "junction" })
		local status: any = nil
		local asking = coroutine.create(function()
			status = it.server:campaignStatus()
		end)
		coroutine.resume(asking)
		it.beat(2)
		assert.equal({ #cy.packets, status == nil }, { 0, true } :: { any })
		-- A tick would move it.
		local tick = Vars.state.tick
		it.beat(2)
		assert.truthy(it.server.game.loading ~= nil)
		assert.equal(Vars.state.tick, tick)

		assert.truthy(settle(it) > 5)
		it.look = 0
		Threads.rest()
		it.beat(1)
		assert.equal(sector(it), "frozenForest")
		assert.equal(status.sector.preset, "frozenForest")
		assert.equal(told(ana, "WorldStream"), { true })
		ana.link:send({ type = "connectConfirm" })
		it.beat(1)
		cy.link:send({ type = "connectConfirm" })
		it.beat(1)
		assert.equal(names(it), { "ana", "cy" })
		-- And what she does next gets through.
		ana.link:send({ type = "research", content = "junction" })
		it.beat(1)
		assert.equal(it.warnings, {})
		assert.equal(it.server.runner.failure, nil)
	end),

	["a server that closes meanwhile saves the campaign where it is by then"] = function()
		local data: any
		slowly(function(it)
			local ana = begin(it)
			it.look = 0.03
			coroutine.resume(coroutine.create(function()
				ana.link:send(LAUNCH)
			end))
			assert.truthy(it.server.game.loading ~= nil)
			local closing = coroutine.create(it.closing[#it.closing])
			assert.truthy(coroutine.resume(closing))
			it.beat(2)
			assert.equal(coroutine.status(closing), "suspended")
			assert.equal(kept(it).holder, "this server")
			settle(it)
			it.look = 0
			pass(it, 5)
			assert.equal(coroutine.status(closing), "dead")
			assert.equal(kept(it).holder, nil)
			assert.equal(sector(it), "frozenForest")
			data = it.data
		end)()
		setup(function(it: any)
			it.data = data
			it.start(campaign(it))
			assert.equal(sector(it), "frozenForest")
		end)()
	end,

	["if Roblox stops the script that makes it, the game goes on, and so does the owner"] = slowly(function(it)
		local ana, bo = begin(it, { store = nil })
		it.server:saveCampaign()
		pass(it, 35)
		it.look = 0.03
		local launch = coroutine.create(function()
			ana.link:send(LAUNCH)
		end)
		coroutine.resume(launch)
		it.beat(2)
		assert.truthy(coroutine.close(launch))
		it.look = 0
		ana.link:send({ type = "sendChatMessage", message = "/sync" })
		assert.equal(#it.warnings, 1)
		it.look = 0.03
		it.beat(1)
		assert.truthy(it.server.game.loading ~= nil)
		settle(it)
		it.look = 0
		it.beat(2)
		assert.equal(it.server:status().number, 2)
		assert.equal(it.server:campaignStatus().sector.captured, true)
		ana.link:send({ type = "connectConfirm" })
		bo.link:send({ type = "connectConfirm" })
		it.beat(1)
		assert.equal(names(it), { "ana", "bo" })
		-- What they do next isn't behind what never ended.
		ana.link:send(LAUNCH)
		it.beat(1)
		assert.equal(sector(it), "frozenForest")
	end),
})
