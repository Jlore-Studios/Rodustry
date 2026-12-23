--!strict
-- Rodustry: original file (GPL-3.0).
-- How a place's server keeps its campaign (Server.start's option `campaign`, docs/API.md, "A campaign's server"): when it is
-- saved, what happens if it can't be, and that one server at a time has it.

local assert = require("../assert")
local campaigns = require("./campaigns")
local Core = require("../../src/core/arc/Core") :: any
local FileSystem = require("../../src/core/java/FileSystem") :: any
local Host = require("../../src/api/Host")
local hosted = require("./hosted")
local keep = require("../keep")
local Threads = require("../../src/core/arc/util/Threads") :: any
local Vars = require("../../src/core/Vars") :: any

local setup, campaign, capture = campaigns.setup, campaigns.campaign, campaigns.capture
local sector, pass, kept = campaigns.sector, campaigns.pass, campaigns.kept

return keep({ Core, Vars, FileSystem }, {
	["it is saved as a sector begins and every two minutes, and held while nobody plays"] = setup(function(it)
		it.start(campaign(it))
		local ana = it.enter("ana")
		assert.equal(kept(it).state, nil)
		pass(it, 25)
		assert.equal(kept(it).state, nil)
		pass(it, 10)
		assert.equal(kept(it).state.number, 1)
		pass(it, 110)
		assert.equal(kept(it).state.number, 1)
		pass(it, 15)
		assert.equal(kept(it).state.number, 2)
		capture()
		pass(it, 35)
		assert.equal(kept(it).state.number, 3)
		it.leave(ana)
		-- Who left may have done something since.
		pass(it, 125)
		local number, at = kept(it).state.number, kept(it).at
		pass(it, 125)
		assert.equal(kept(it).state.number, number)
		assert.truthy(kept(it).at >= at + 120)
	end),

	["a campaign that can't be saved is tried again, and one that another server took isn't"] = setup(function(it)
		local options, heard = campaign(it), {} :: { any }
		local store, failing = options.campaign.store, true
		local tries: { string } = {}
		options.campaign.store = {
			load = function(): buffer?
				return store:load()
			end,
			save = function(_: any, state: buffer?, leaving: boolean): boolean
				table.insert(tries, if state == nil then "none" else "state")
				if failing then
					error("no answer", 0)
				end
				return store:save(state, leaving)
			end,
		}
		function options.onEvent(event: any)
			if event.type == "campaignNotKept" then
				table.insert(heard, { event.problem, event.over })
			end
		end
		it.start(options)
		local ana = it.enter("ana")
		it.beat(1)
		pass(it, 35)
		assert.equal(heard, { { "no answer", false } })
		assert.equal(ana.events, {})
		it.leave(ana)
		failing = false
		pass(it, 125)
		assert.equal(#heard, 1)
		assert.equal(tries, { "state", "state" })
		assert.equal(kept(it).state.number, 1)

		ana = it.enter("ana")
		it.beat(1)
		kept(it).holder = "another server"
		pass(it, 125)
		assert.equal(heard[2], { "another server has this campaign", true })
		assert.equal(ana.events, { { "notKept" } })
		local count = #tries
		pass(it, 125)
		it.server:stop()
		assert.equal(#tries, count)
		assert.equal(kept(it).holder, "another server")
	end),

	["what another server plays can't be started, and the place may start something else"] = setup(function(it)
		it.data.campaign_ana = { version = 1, holder = "another server", at = 1000000, next = 1, loose = {} }
		local problem: string?
		local thread = coroutine.create(function()
			local _, why = pcall(it.start, campaign(it))
			problem = why
		end)
		assert.truthy(coroutine.resume(thread))
		pass(it, 40)
		assert.equal(
			problem,
			"Rodustry: the campaign can't be loaded: CampaignStore: another server plays this campaign"
		)
		-- One that no world can be made of is let go of, as it was.
		it.data.campaign_ana = nil
		local ok, why = pcall(it.start, campaign(it, { state = buffer.create(3) }))
		assert.equal(ok, false)
		assert.truthy(string.find(tostring(why), "state", 1, true) ~= nil, tostring(why))
		assert.equal({ kept(it).holder, kept(it).state }, {})
		it.start({ rounds = hosted.options })
		it.enter("ana")
		assert.equal(it.server:campaignStatus(), nil)
	end),

	["a server that closes while the campaign loads lets go of it"] = function()
		-- Lune's require yields as a module is loaded, so all of them are first: the pauses below are the only ones.
		setup(function(it)
			it.start(campaign(it, { store = nil }))
			it.server:stop()
		end)()
		setup(function(it)
			-- What a pause in the middle of making the world is: the host's own way to rest.
			local paused: thread? = nil
			local problem: any = nil
			local function begin()
				local thread = coroutine.create(function()
					local _, why = pcall(it.start, campaign(it))
					problem = why
				end)
				assert.truthy(coroutine.resume(thread))
			end
			local function close(): thread
				local thread = coroutine.create(it.closing[#it.closing])
				assert.truthy(coroutine.resume(thread))
				return thread
			end
			local CLOSED = "Rodustry: the server closed while the campaign was loading"
			Threads.setRest(function()
				if coroutine.isyieldable() then
					Threads.setRest(nil)
					paused = coroutine.running()
					coroutine.yield()
				end
			end)
			begin()
			assert.truthy(paused ~= nil)
			assert.equal({ kept(it).holder, problem }, { "this server" } :: { any })
			-- The hold is gone at once, not only when the world is there.
			assert.equal(coroutine.status(close()), "dead")
			assert.equal(kept(it).holder, nil)
			assert.truthy(coroutine.resume(paused :: thread))
			assert.equal(problem, CLOSED)
			assert.equal({ Host.current(), kept(it).holder, kept(it).state } :: { any }, {})

			-- And while the store has yet to answer: another server has it, and lets go just then.
			kept(it).holder, kept(it).at = "another server", math.floor(1000000 + it.place.now)
			problem = nil
			begin()
			local closing = close()
			assert.equal(coroutine.status(closing), "suspended")
			kept(it).holder = nil
			pass(it, 5)
			assert.equal(problem, CLOSED)
			assert.equal({ coroutine.status(closing), kept(it).holder }, { "dead" } :: { any })
			assert.equal(it.warnings, {})

			-- One that isn't closed goes on after its pause.
			local rested = false
			Threads.setRest(function()
				if not rested then
					rested, paused = true, coroutine.running()
					coroutine.yield()
				end
			end)
			begin()
			Threads.setRest(nil)
			assert.truthy(coroutine.resume(paused :: thread))
			assert.equal(sector(it), "groundZero")
			it.enter("ana")
			it.beat(1)
			it.server:stop()
			assert.equal(kept(it).holder, nil)
			assert.truthy(kept(it).state ~= nil)
		end)()
	end,

	["options of a campaign that can't be are errors"] = setup(function(it)
		local function why(options: any): string
			local ok, problem = pcall(it.start, options)
			assert.equal(ok, false)
			return tostring(problem)
		end
		assert.equal(
			why({ campaign = {}, rounds = hosted.options }),
			"Rodustry: start takes a campaign, or rounds and a save, not both"
		)
		assert.equal(why({}), "Rodustry: start needs rounds, or a save to go on with, or a campaign")
		assert.equal(why({ campaign = { owner = 5 } }), 'Rodustry: campaign has no "owner"')
		assert.equal(why({ campaign = { isOwner = 5 } }), `Rodustry: campaign's "isOwner" is a function, not a number`)
		assert.equal(
			why({ campaign = { sector = 5 } }),
			`Rodustry: campaign's "sector" is a string or a table, not a number`
		)
		assert.equal(why({ campaign = { store = {} } }), `Rodustry: campaign's "store" has the functions load and save`)
		assert.truthy(string.find(why({ campaign = { planets = { "sun" } } }), "sun", 1, true) ~= nil)
	end),
})
