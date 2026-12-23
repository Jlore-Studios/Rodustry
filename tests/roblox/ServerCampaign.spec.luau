--!strict
-- Rodustry: original file (GPL-3.0).
-- A place whose server plays a campaign (Server.start's option `campaign`, docs/API.md, "A campaign's server"): its owner
-- joins as one, the sectors are worlds of one round, and it is kept from one server to the next.

local Api = require("../../src/api")
local assert = require("../assert")
local Call = require("../../src/core/gen/Call") :: any
local ContentType = require("../../src/core/ctype/ContentType") :: any
local Core = require("../../src/core/arc/Core") :: any
local FileSystem = require("../../src/core/java/FileSystem") :: any
local Host = require("../../src/api/Host")
local hostcampaign = require("../hostcampaign")
local hosted = require("./hosted")
local keep = require("../keep")
local place = require("./place")
local Threads = require("../../src/core/arc/util/Threads") :: any
local Vars = require("../../src/core/Vars") :: any

local function isAna(player: any): boolean
	return player.Name == "ana"
end

local function setup(body: (it: hosted.Hosted) -> ()): () -> ()
	return function()
		local before = FileSystem.current.resource
		Api.useFiles(hostcampaign.read)
		local ok, err = xpcall(hosted.setup, debug.traceback :: any, function(it: any)
			it.place.server.load("roblox/server/Files").read = hostcampaign.read
			-- The date is the test's too.
			it.place.server.os.time = function(): number
				return math.floor(1000000 + it.place.now)
			end
			body(it)
		end)
		Api.useFiles(before)
		if not ok then
			error(err, 0)
		end
	end
end

local function campaign(it: any, more: any?): any
	local out = {
		isOwner = isAna,
		planets = { "serpulo" },
		seed = 3,
		store = it.Server.campaignStore("ana"),
	}
	for name, value in more or {} do
		out[name] = value
	end
	return { campaign = out }
end

-- Has groundZero captured, and what a launch and some research cost in its core.
local function capture()
	Call.sectorCapture()
	Vars.content:getByName(ContentType.sector, "frozenForest"):unlock()
	for _, name in { "copper", "lead" } do
		Vars.state.rules.defaultTeam:core().items:set(Vars.content:item(name), 4000)
	end
end

local function sector(it: any): string
	return it.server:campaignStatus().sector.preset
end

-- Time in which the world hardly goes on.
local function pass(it: any, seconds: number)
	for _ = 1, math.ceil(seconds / 5) do
		it.place.now += 5
		it.beat(1)
	end
end

-- What a machine's client got of one call, or of one kind of stream, since the last time: the texts of messages, and true for
-- the rest.
local function told(machine: place.Machine, call: string): { any }
	local out = {}
	for _, data in machine.packets do
		local packet = machine.read(data)
		if packet == nil then
			continue
		elseif packet.call == call and call == "sendMessage" then
			packet:handled()
			table.insert(out, packet.message)
		elseif packet.call == call or (packet.kind ~= nil and packet.kind.name == call) then
			table.insert(out, true)
		end
	end
	table.clear(machine.packets)
	return out
end

local function kept(it: any): any
	return it.data.campaign_ana
end

return keep({ Core, Vars, FileSystem }, {
	["the owner joins as one, and another server goes on with their campaign"] = function()
		local data: any
		setup(function(it)
			local heard: { string } = {}
			local options = campaign(it)
			function options.onEvent(event: any)
				if event.type == "world" then
					table.insert(heard, `world {event.round} {event.map}`)
				elseif event.type == "sectorStarted" then
					table.insert(heard, `sectorStarted {event.name}`)
				end
			end
			it.start(options)
			assert.equal(kept(it).holder, "this server")
			local ana, bo = it.enter("ana"), it.enter("bo")
			it.beat(2)
			assert.equal(sector(it), "groundZero")
			-- A sector has its own objectives. What there is to do in a round of survival isn't what they are told.
			assert.equal(
				told(ana, "sendMessage"),
				{ "[accent]ana[accent] has connected.", "[accent]bo[accent] has connected." }
			)
			-- What the owner writes goes through the filter, and is there on the next server too.
			ana.link:send({ type = "renameSector", sector = "groundZero", name = "a bad home" })
			capture()
			it.beat(1)
			-- Only the owner decides.
			bo.link:send({ type = "research", content = "conveyor" })
			assert.equal(table.find(it.server:campaignStatus().researched, "conveyor"), nil)
			ana.link:send({ type = "research", content = "conveyor" })
			assert.truthy(table.find(it.server:campaignStatus().researched, "conveyor") ~= nil)
			bo.link:send({ type = "playSector", sector = "frozenForest" })
			assert.equal(sector(it), "groundZero")
			table.clear(ana.packets)
			table.clear(bo.packets)
			local tick = it.server:status().tick
			ana.link:send({ type = "playSector", sector = "frozenForest" })
			assert.equal(sector(it), "frozenForest")
			-- Everyone who looks at the list of servers sees where they are now.
			assert.truthy(string.find(buffer.tostring(bo.link:about()), "frozenForest", 1, true) ~= nil)
			it.beat(1)
			assert.equal(it.server:status().tick, tick + 1)
			assert.equal({ #told(ana, "WorldStream"), #told(bo, "WorldStream") }, { 1, 1 })
			ana.link:send({ type = "connectConfirm" })
			bo.link:send({ type = "connectConfirm" })
			it.beat(2)
			assert.equal(heard, {
				"world 1 groundZero",
				"sectorStarted groundZero",
				"world 1 frozenForest",
				"sectorStarted frozenForest",
			})
			assert.equal(#it.server:players(), 2)
			assert.equal(it.server:status().number, 1)
			assert.truthy(it.server:saveCampaign() ~= nil)
			it.server:stop()
			assert.equal({ it.server:campaignStatus(), it.server:saveCampaign() }, {})
			assert.equal(kept(it).holder, nil)
			assert.equal(it.warnings, {})
			data = it.data
		end)()
		setup(function(it: any)
			it.data = data
			-- They are for a campaign that the store doesn't have yet.
			it.start(campaign(it, { sector = "groundZero", state = buffer.create(3) }))
			assert.equal(sector(it), "frozenForest")
			local names = {}
			for _, one in it.server:campaignStatus().sectors do
				names[one.preset] = one.name
			end
			assert.equal(names, { frozenForest = "frozenForest", groundZero = "a ### home" })
			assert.truthy(table.find(it.server:campaignStatus().researched, "conveyor") ~= nil)
			-- Without a stop too.
			it.enter("ana")
			it.beat(3)
			local before = kept(it).state.number
			for _, close in it.closing do
				close()
			end
			assert.equal(kept(it).holder, nil)
			assert.truthy(kept(it).state.number > before)
		end)()
	end,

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

	["a world of the campaign that fails goes on from where it was last kept"] = setup(function(it)
		it.start(campaign(it, { store = nil }))
		local ana = it.enter("ana")
		it.beat(1)
		capture()
		pass(it, 35)
		local logic = Vars.logic
		local update = logic.update
		logic.update = function()
			error("a fault of the game's", 0)
		end
		it.beat(1)
		logic.update = update
		ana.link:send({ type = "connectConfirm" })
		it.beat(2)
		assert.equal(it.server:status().number, 2)
		assert.equal(it.server:campaignStatus().sector.captured, true)
	end),

	["another world may come between, and one that can't be loses nothing"] = setup(function(it)
		it.start(campaign(it, { store = nil }))
		local ana = it.enter("ana")
		it.beat(2)
		capture()
		it.beat(1)
		assert.equal(it.server:nextRound(hosted.options(), "Between"), true)
		it.beat(1)
		ana.link:send({ type = "connectConfirm" })
		it.beat(1)
		assert.equal({ it.server:status().map, it.server:campaignStatus() }, { "Between" } :: { any })
		pass(it, 125)
		assert.equal(it.server:nextRound(), true)
		it.beat(1)
		ana.link:send({ type = "connectConfirm" })
		it.beat(1)
		assert.equal(it.server:campaignStatus().sector.captured, true)
		-- They are the owner in it as before.
		ana.link:send({ type = "playSector", sector = "frozenForest" })
		assert.equal(sector(it), "frozenForest")
		assert.equal((it.server:nextRound({ map = "bogus" })), false)
		assert.equal(sector(it), "frozenForest")
	end),

	["a full server has a place for the owner, and nobody is one unless the place says so"] = setup(function(it)
		local asked = 0
		local options = campaign(it, {
			store = nil,
			isOwner = function(player: any): boolean
				asked += 1
				if player.Name == "cy" then
					error("no idea", 0)
				end
				return isAna(player)
			end,
		})
		options.most = 1
		it.start(options)
		it.enter("bo")
		it.enter("cy")
		it.enter("ana")
		it.beat(2)
		local names = {}
		for i, info in it.server:players() do
			names[i] = info.name
		end
		assert.equal(names, { "bo", "ana" })
		assert.equal(asked, 3)
	end),

	["what a text was for is gone with its sector, and a sector's name is filtered"] = setup(function(it)
		it.start(campaign(it, { store = nil }))
		local ana, bo = it.enter("ana"), it.enter("bo")
		it.beat(2)
		capture()
		it.beat(1)
		local function name(): string
			for _, one in it.server:campaignStatus().sectors do
				if one.preset == "groundZero" then
					return one.name
				end
			end
			return ""
		end
		local function news(machine: place.Machine): number
			local count = 0
			for _, data in machine.packets do
				local packet = machine.read(data)
				if packet ~= nil and packet.call == "clientBinaryPacketReliable" then
					packet:handled()
					count += 1
				end
			end
			table.clear(machine.packets)
			return count
		end
		ana.link:send({ type = "renameSector", sector = "groundZero", name = "a bad home" })
		assert.equal(name(), "a ### home")
		it.beat(40)
		news(ana)
		-- One that comes too soon isn't taken, and their client hears what the sector is called.
		ana.link:send({ type = "renameSector", sector = "groundZero", name = "another" })
		assert.equal({ name(), ana.events[1][2] }, { "a ### home", "soon" })
		it.beat(1)
		assert.equal({ news(ana), news(bo) }, { 1, 0 })

		-- While the filter has bo's sign, the owner goes elsewhere.
		local waiting: thread? = nil
		function it.place.filter(text: string): string
			waiting = coroutine.running()
			coroutine.yield()
			return text
		end
		local pinged = 0
		local world: any = it.server.game.world
		local apply = world.apply
		it.server.game.world = setmetatable({
			apply = function(_: any, id: string, intent: any): any
				pinged += if intent.type == "pingLocation" then 1 else 0
				return apply(world, id, intent)
			end,
		}, {
			__index = function(_: any, field: string): any
				return function(_: any, ...: any): ...any
					return world[field](world, ...)
				end
			end,
		})
		local thread = coroutine.create(function()
			bo.link:send({ type = "pingLocation", x = 1, y = 2, text = "here" })
		end)
		assert.truthy(coroutine.resume(thread))
		assert.truthy(coroutine.resume(waiting :: thread))
		assert.equal(pinged, 1)
		it.place.now += 100
		waiting = nil
		thread = coroutine.create(function()
			bo.link:send({ type = "pingLocation", x = 1, y = 2, text = "over there" })
		end)
		assert.truthy(coroutine.resume(thread))
		assert.truthy(waiting ~= nil)
		-- And a program of theirs waits for its minute.
		local texts = it.server.game.options.texts
		local later: any = { writer = texts.writers[bo.player] }
		table.insert(texts.later, later)
		ana.link:send({ type = "playSector", sector = "frozenForest" })
		assert.equal(sector(it), "frozenForest")
		assert.equal(texts.later, {})
		ana.link:send({ type = "connectConfirm" })
		bo.link:send({ type = "connectConfirm" })
		assert.truthy(coroutine.resume(waiting :: thread))
		assert.equal(pinged, 1)
		it.server.game.world = world
	end),

	["who is the owner is waited for, and without isOwner nobody is"] = function()
		setup(function(it)
			local answer: thread? = nil
			it.start(campaign(it, {
				store = nil,
				isOwner = function(player: any): boolean
					if player.Name ~= "ana" then
						return false
					end
					answer = coroutine.running()
					return coroutine.yield()
				end,
			}))
			local ana, bo = it.enter("ana"), it.enter("bo")
			it.beat(1)
			assert.equal({ #ana.packets, #it.server:players() }, { 0, 1 })
			bo.link:send({ type = "renameSector", sector = "groundZero", name = "Bo's" })
			assert.truthy(it.server:campaignStatus().sector.name ~= "Bo's")
			assert.truthy(coroutine.resume(answer :: thread, true))
			ana.link:send({ type = "connectConfirm" })
			it.beat(1)
			ana.link:send({ type = "renameSector", sector = "groundZero", name = "Ana's" })
			assert.equal(it.server:campaignStatus().sector.name, "Ana's")
		end)()
		setup(function(it)
			local options = campaign(it, { store = nil })
			options.campaign.isOwner = nil
			it.start(options)
			local ana = it.enter("ana")
			it.beat(1)
			assert.equal(#it.server:players(), 1)
			ana.link:send({ type = "renameSector", sector = "groundZero", name = "Mine" })
			assert.truthy(it.server:campaignStatus().sector.name ~= "Mine")
		end)()
	end,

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

	["the demo place is a campaign's server if its attributes say so"] = setup(function(it)
		local storage = it.place.server.services.ServerStorage
		for name, value in
			{
				RodustryMode = "campaign",
				RodustryMaps = "erekir, serpulo",
				RodustryOwners = "7",
				RodustryCampaign = "demo",
			}
		do
			storage:SetAttribute(name, value)
		end
		it.place.server.load("roblox/demo/server.server")
		assert.equal(it.data.campaign_demo.holder, "this server")
		assert.equal(Vars.state:getSector().planet.name, "erekir")
		local ana = it.place.machine("ana", nil, 7)
		ana.link:enter({})
		ana.link:send({ type = "connectConfirm" })
		it.beat(1)
		ana.link:send({ type = "playSector", sector = "groundZero" })
		assert.equal(Vars.state:getSector().preset.name, "groundZero")
	end),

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
