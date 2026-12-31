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
local JsonIO = require("../../src/core/io/JsonIO") :: any
local keep = require("../keep")
local SaveIO = require("../../src/core/io/SaveIO") :: any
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

	["the world goes on while a save is deflated, and one that something newer overtakes is dropped"] = setup(
		function(it)
			it.start(campaign(it))
			it.enter("ana")
			pass(it, 35)
			it.beat(1)
			assert.equal(kept(it).state.number, 1)
			-- So much goes by each time that somebody looks at the clock.
			it.look = 0.002
			local game = it.server.game
			local function due()
				it.place.now += 130
				for _ = 1, 100 do
					if #game.works == 0 then
						it.beat(1)
					end
				end
				assert.equal(#game.works, 1)
			end
			due()
			local beats, tick = 0, it.server:status().tick
			-- It is written in some ticks, too. Of the rules each team's are written before the save, and the save itself has a tick of its own. The rules
			-- as they are then are written in that one, or they would be older than the rest.
			local captures, rules = SaveIO.capture, JsonIO.write
			local captured, ruled, parted = {} :: { number }, {} :: { number }, {} :: { number }
			SaveIO.capture = function(options: any)
				assert.truthy(options.ahead ~= nil, "written ahead")
				table.insert(captured, beats)
				return captures(options)
			end
			JsonIO.write = function(value: any, ...: any)
				if value == Vars.state.rules then
					table.insert(ruled, beats)
				elseif table.find(Vars.state.rules.teams.values, value) ~= nil then
					table.insert(parted, beats)
				end
				return rules(value, ...)
			end
			while #game.works > 0 do
				assert.equal(kept(it).state.number, 1)
				it.beat(1)
				beats += 1
			end
			SaveIO.capture, JsonIO.write = captures, rules
			assert.truthy(#ruled == 1 and #captured == 1)
			assert.truthy(captured[1] > 5, `{captured[1]}`)
			assert.equal(ruled[1], captured[1])
			assert.truthy(#parted > 200, `{#parted}`)
			assert.truthy(parted[#parted] < captured[1], `{parted[#parted]}`)
			assert.truthy(beats > 5, `{beats}`)
			assert.truthy(it.server:status().tick >= tick + beats, `{tick}`)
			assert.equal(kept(it).state.number, 2)
			-- Something newer is there before the next one is through, as when its sector is left: the world was taken for that one before.
			due()
			capture()
			local campaignNow = it.server.campaign
			local writing = campaignNow.writing
			while not writing.taken do
				it.beat(1)
			end
			assert.equal(writing.done, false)
			it.beat(1)
			it.look = 0
			campaignNow:take(game.world)
			local newest, taken = campaignNow.made.campaign.state, campaignNow.tick
			it.beat(5)
			assert.equal({ #game.works, writing.done }, { 0, true } :: any)
			assert.equal(rawequal(campaignNow.made.campaign.state, newest), true)
			assert.equal(campaignNow.tick, taken)
			-- If the world is yet to be taken for it, it is the newer one.
			pass(it, 5)
			it.look = 0.002
			due()
			writing = campaignNow.writing
			assert.equal(writing.taken, false)
			campaignNow:take(game.world)
			newest, taken = campaignNow.made.campaign.state, campaignNow.tick
			while #game.works > 0 do
				it.beat(1)
			end
			it.look = 0
			assert.equal(rawequal(campaignNow.made.campaign.state, newest), false)
			assert.truthy(campaignNow.tick > taken, `{campaignNow.tick} after {taken}`)
		end
	),

	["what is researched is saved within half a minute, and no more often than that"] = setup(function(it)
		it.start(campaign(it))
		local ana = it.enter("ana")
		pass(it, 35)
		capture()
		pass(it, 35)
		it.beat(1)
		local number = kept(it).state.number
		pass(it, 35)
		assert.equal(kept(it).state.number, number)
		-- Half a minute has passed since the last save, so it is saved at the next look after the event.
		ana.link:send({ type = "research", content = "conveyor" })
		assert.truthy(table.find(it.server:campaignStatus().researched, "conveyor") ~= nil)
		pass(it, 10)
		assert.equal(kept(it).state.number, number + 1)
		ana.link:send({ type = "research", content = "junction" })
		assert.truthy(table.find(it.server:campaignStatus().researched, "junction") ~= nil)
		pass(it, 15)
		assert.equal(kept(it).state.number, number + 1)
		pass(it, 20)
		assert.equal(kept(it).state.number, number + 2)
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
			it.start(campaign(it, { store = false }))
			it.server:stop()
		end)()
		setup(function(it)
			-- With time that passes the server rests in the middle of making the world, until the next beat.
			local done, problem = false, nil :: any
			local function begin()
				done, problem = false, nil
				local thread = coroutine.create(function()
					local ok, why = pcall(it.start, campaign(it))
					done, problem = true, if ok then nil else why
				end)
				assert.truthy(coroutine.resume(thread))
				assert.equal(done, false)
			end
			local function finish()
				for _ = 1, 10000 do
					if done then
						return
					end
					it.beat(1)
				end
				error("it is never done")
			end
			local function close(): thread
				local thread = coroutine.create(it.closing[#it.closing])
				assert.truthy(coroutine.resume(thread))
				return thread
			end
			local CLOSED = "Rodustry: the server closed while the campaign was loading"
			it.look = 0.03
			begin()
			assert.equal({ kept(it).holder, problem }, { "this server" } :: { any })
			-- The hold is gone at once, not only when the world is there.
			assert.equal(coroutine.status(close()), "dead")
			assert.equal(kept(it).holder, nil)
			finish()
			it.look = 0
			assert.equal(problem, CLOSED)
			assert.equal({ Host.current(), kept(it).holder, kept(it).state } :: { any }, {})

			-- And while the store has yet to answer: another server has it, and lets go just then.
			kept(it).holder, kept(it).at = "another server", math.floor(1000000 + it.place.now)
			begin()
			local closing = close()
			assert.equal(coroutine.status(closing), "suspended")
			kept(it).holder = nil
			pass(it, 5)
			assert.equal(problem, CLOSED)
			assert.equal({ coroutine.status(closing), kept(it).holder }, { "dead" } :: { any })
			assert.equal(it.warnings, {})

			-- One that isn't closed goes on after its pause.
			it.look = 0.03
			begin()
			finish()
			it.look = 0
			assert.equal(problem, nil)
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
