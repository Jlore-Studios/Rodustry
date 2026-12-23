--!strict
-- Rodustry: original file (GPL-3.0).
-- A campaign that a place gives its server by nextRound: it is the server's own as soon as the old world is gone. A place
-- writes what saveCampaign() answers over the save it has, so that is never another campaign than the one given last.

local assert = require("../assert")
local Api = require("../../src/api") :: any
local campaigns = require("./campaigns")
local Core = require("../../src/core/arc/Core") :: any
local FileSystem = require("../../src/core/java/FileSystem") :: any
local hosted = require("./hosted")
local keep = require("../keep")
local Vars = require("../../src/core/Vars") :: any

local setup, slowly, campaign, capture = campaigns.setup, campaigns.slowly, campaigns.campaign, campaigns.capture
local sector, pass, kept, settle = campaigns.sector, campaigns.pass, campaigns.kept, campaigns.settle

local BOTH = { "serpulo", "erekir" }

local state: buffer? = nil

-- What a host has kept of theirs: groundZero is captured, and there is enough for a launch.
local function hosts(): buffer
	if state == nil then
		setup(function(it: any)
			it.start(campaign(it, { store = false }))
			it.enter("ana")
			it.beat(2)
			capture()
			it.beat(1)
			state = it.server:saveCampaign()
			it.server:stop()
			-- Lune yields where a module is loaded for the first time, which a server that rests would take for good.
			for _, options in { hosted.options(), { campaign = {}, planets = BOTH } } do
				local world = Api.createWorld(options)
				world:step(1)
				world:close()
			end
		end)()
	end
	return state :: buffer
end

local function theirs(more: any?): any
	local out = { campaign = { state = hosts() }, planets = BOTH, seed = 7 }
	for name, value in more or {} do
		out[name] = value
	end
	return out
end

local function captured(it: any): boolean
	return it.server:campaignStatus().sector.captured
end

local function arrive(it: any, ana: any)
	it.beat(1)
	ana.link:send({ type = "connectConfirm" })
	it.beat(1)
end

-- As if the server had saved the campaign just now. (The seconds that a world takes here are more than from one save to the
-- next.)
local function justSaved(it: any)
	it.server.campaign.saved = math.huge
end

-- Runs this in a thread of its own, and reads saveCampaign() in every frame until the game is through with it.
local function watch(it: any, run: () -> (), expected: buffer?): number
	it.look = 0.03
	coroutine.resume(coroutine.create(run))
	assert.truthy(it.server.game.loading ~= nil)
	local work, frames = it.server.game.loading, 0
	while it.server.game.loading == work do
		-- The same buffer, or none.
		assert.truthy(it.server:saveCampaign() == expected, `another campaign in frame {frames}`)
		assert.equal(it.server:save(), nil)
		it.beat(1)
		frames += 1
		assert.truthy(frames < 10000)
	end
	it.look = 0
	return frames
end

-- Has the world fail in its next step, and the next one begin.
local function crash(it: any, ana: any)
	local logic = Vars.logic
	local update = logic.update
	logic.update = function()
		error("a fault of the game's", 0)
	end
	it.beat(1)
	logic.update = update
	arrive(it, ana)
end

-- With a store of the server's and without one.
local function each(body: (it: any, stored: boolean) -> ()): () -> ()
	return function()
		hosts()
		for _, stored in { true, false } do
			slowly(function(it: any)
				body(it, stored)
			end)()
		end
	end
end

local function begin(it: any, stored: boolean): any
	it.start(campaign(it, if stored then nil else { store = false }))
	local ana = it.enter("ana")
	it.beat(2)
	return ana
end

-- What another server finds in the store.
local function another(data: any, body: (it: any) -> ())
	setup(function(it: any)
		it.data = data
		it.start(campaign(it))
		body(it)
	end)()
end

return keep({ Core, Vars, FileSystem }, {
	["whoever launches right after it, only the given campaign is there to save"] = function()
		local data: any
		each(function(it, stored)
			local ana = begin(it, stored)
			-- The server's own has been kept, and is another one.
			pass(it, 125)
			assert.equal(captured(it), false)
			assert.equal(type(it.server.campaign.made.campaign.state), "buffer")

			local given = theirs()
			justSaved(it)
			local result: any = nil
			local frames = watch(it, function()
				result = it.server:nextRound(given)
			end, hosts())
			assert.truthy(frames > 5)
			arrive(it, ana)
			assert.equal({ result, captured(it) }, { true, true })
			-- What the place does with its table is its own affair, and the server leaves it as it is.
			assert.equal(given.campaign, { state = hosts() })
			given.campaign.state = nil
			frames = watch(it, function()
				ana.link:send(campaigns.LAUNCH)
			end, hosts())
			assert.truthy(frames > 5)
			it.beat(1)
			assert.equal(sector(it), "frozenForest")
			-- And then what became of it.
			local now = it.server:saveCampaign()
			assert.truthy(type(now) == "buffer" and now ~= hosts())
			assert.equal(given.campaign, {})
			arrive(it, ana)
			it.server:stop()
			assert.equal(it.warnings, {})
			if stored then
				data = it.data
			end
		end)()
		another(data, function(it)
			assert.equal(sector(it), "frozenForest")
		end)
	end,

	["of a new one there is nothing to save until its world is there"] = each(function(it, stored)
		local ana = begin(it, stored)
		capture()
		pass(it, 35)
		justSaved(it)
		watch(it, function()
			it.server:nextRound({ campaign = {}, planets = BOTH })
		end, nil)
		arrive(it, ana)
		assert.equal(captured(it), false)
		capture()
		it.beat(1)
		watch(it, function()
			ana.link:send(campaigns.LAUNCH)
		end, nil)
		assert.equal(sector(it), "frozenForest")
		assert.equal(type(it.server:saveCampaign()), "buffer")
		assert.equal(it.warnings, {})
	end),

	["after a crash the server goes on with the given one, with its planets"] = each(function(it, stored)
		local ana = begin(it, stored)
		pass(it, 35)
		assert.equal(it.server.game:planets(), { "serpulo" })
		justSaved(it)
		assert.equal(it.server:nextRound(theirs()), true)
		arrive(it, ana)
		crash(it, ana)
		assert.equal(it.server:status().number, 3)
		assert.equal(captured(it), true)
		assert.equal(it.server.game:planets(), BOTH)
		assert.equal(it.server.game.given.options.seed, 7)

		-- One that has yet to be saved begins again on the sector that it was given with.
		local there = { state = hosts(), sector = "frozenForest" }
		assert.equal(it.server:nextRound({ campaign = there, planets = { "serpulo" } }), true)
		arrive(it, ana)
		assert.equal(sector(it), "frozenForest")
		crash(it, ana)
		assert.equal(it.server:status().number, 5)
		assert.equal({ sector(it), it.server.game:planets() }, { "frozenForest", { "serpulo" } } :: { any })
		assert.equal(#it.warnings, 2)
	end),

	["one that can't be made leaves the server its own"] = function()
		local data: any
		each(function(it, stored)
			local ana = begin(it, stored)
			capture()
			it.beat(1)
			local bad = { campaign = { state = buffer.fromstring("no campaign") }, planets = BOTH }
			assert.equal((it.server:nextRound(bad)), false)
			arrive(it, ana)
			assert.equal({ captured(it), it.server.game:planets() }, { true, { "serpulo" } } :: { any })
			crash(it, ana)
			assert.equal({ captured(it), it.server.game:planets() }, { true, { "serpulo" } } :: { any })

			-- Nor does it change whose turn it is after another world.
			assert.equal(it.server:nextRound(hosted.options()), true)
			assert.equal((it.server:nextRound(bad)), false)
			assert.equal(it.server:campaignStatus(), nil)
			assert.equal(it.server:nextRound(), true)
			arrive(it, ana)
			assert.equal({ captured(it), it.server.game:planets() }, { true, { "serpulo" } } :: { any })

			-- And a given one is as good as any: the server goes back to what became of it.
			assert.equal(it.server:nextRound({ campaign = {}, planets = BOTH }), true)
			arrive(it, ana)
			capture()
			it.beat(1)
			assert.equal((it.server:nextRound(bad)), false)
			arrive(it, ana)
			crash(it, ana)
			assert.equal({ captured(it), it.server.game:planets() }, { true, BOTH } :: { any })
			it.server:stop()
			if stored then
				data = it.data
			end
		end)()
		another(data, function(it)
			assert.equal(captured(it), true)
		end)
	end,

	["one whose worlds all fail is in the store as it was given, and one that never was isn't"] = function()
		hosts()
		for _, bad in { false, true } do
			local data: any
			slowly(function(it: any)
				local ana = begin(it, true)
				if bad then
					capture()
					it.beat(1)
					local none = { campaign = { state = buffer.fromstring("no campaign") } }
					assert.equal((it.server:nextRound(none)), false)
				else
					assert.equal(it.server:nextRound(theirs()), true)
				end
				justSaved(it)
				local logic = Vars.logic
				local update = logic.update
				logic.update = function()
					error("a fault of the game's", 0)
				end
				for _ = 1, 20 do
					arrive(it, ana)
				end
				logic.update = update
				assert.truthy(it.server.runner.failure ~= nil)
				assert.equal(it.server:saveCampaign(), nil)
				it.server:stop()
				data = it.data
			end)()
			another(data, function(it)
				assert.equal(captured(it), true)
			end)
		end
	end,

	["one whose script Roblox stops is tried again, and one that then can't be isn't kept"] = each(function(it, stored)
		local ana = begin(it, stored)
		capture()
		it.beat(1)
		it.look = 0.03
		coroutine.resume(coroutine.create(function()
			it.server:nextRound({ campaign = {}, planets = BOTH })
		end))
		it.beat(2)
		assert.truthy(coroutine.close(it.server.game.loading))
		-- It was accepted, so it is still the one that the server is to play.
		assert.equal(it.server:saveCampaign(), nil)
		local logic = Vars.logic
		local play = logic.play
		local failed = false
		logic.play = function(...)
			if not failed then
				failed = true
				error("a fault of the game's", 0)
			end
			return play(...)
		end
		it.beat(1)
		settle(it)
		it.look = 0
		logic.play = play
		arrive(it, ana)
		assert.equal(failed, true)
		assert.equal({ captured(it), it.server.game:planets() }, { true, { "serpulo" } } :: { any })

		-- Two in a row that never came to be: it is still the last one that was.
		it.look = 0.03
		coroutine.resume(coroutine.create(function()
			it.server:nextRound({ campaign = {}, planets = BOTH })
		end))
		it.beat(2)
		assert.truthy(coroutine.close(it.server.game.loading))
		it.look = 0
		assert.equal((it.server:nextRound({ campaign = { state = buffer.fromstring("no campaign") } })), false)
		arrive(it, ana)
		crash(it, ana)
		assert.equal({ captured(it), it.server.game:planets() }, { true, { "serpulo" } } :: { any })
	end),
})
