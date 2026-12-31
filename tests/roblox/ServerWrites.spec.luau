--!strict
-- Rodustry: original file (GPL-3.0).
-- A place that keeps the campaign or the world itself, and can wait for it: server:writeCampaign() and server:writeSave() are written beside the game
-- (SaveAhead), and give what is whole and never older than the call, or nothing.
local assert = require("../assert")
local campaigns = require("./campaigns")
local Core = require("../../src/core/arc/Core") :: any
local FileSystem = require("../../src/core/java/FileSystem") :: any
local HAPPENS = require("./happens")
local hosted = require("./hosted")
local keep = require("../keep")
local keptcampaigns = require("./keptcampaigns")
local SaveIO = require("../../src/core/io/SaveIO") :: any
local Vars = require("../../src/core/Vars") :: any

local setup, campaign, kept, pass = campaigns.setup, campaigns.campaign, campaigns.kept, campaigns.pass
local begun, due, written, same = keptcampaigns.begun, keptcampaigns.due, keptcampaigns.written, keptcampaigns.same
local counted, newest = keptcampaigns.counted, keptcampaigns.newest

type Count = keptcampaigns.Count
type Asked = { done: boolean, ok: boolean, state: any }

-- The core has another amount in each tick, so each has a campaign of its own.
local function mark(it: any)
	it.marks = (it.marks or 1000) + 1
	keptcampaigns.core().items:set(keptcampaigns.item("copper"), it.marks)
end

-- As a place's script asks, in a thread of its own.
local function ask(it: any, what: string?): Asked
	local out: Asked = { done = false, ok = false, state = nil }
	assert.truthy(coroutine.resume(coroutine.create(function()
		out.ok, out.state = pcall(it.server[what or "writeCampaign"], it.server)
		out.done = true
	end)))
	return out
end

-- Goes on, with a mark in each tick, until they all have an answer or for so many ticks. Returns how many it took.
local function goOn(it: any, asked: { Asked }, most: number?): number
	for beat = 0, (most or 5000) - 1 do
		local all = true
		for _, one in asked do
			all = all and one.done
		end
		if all then
			return beat
		end
		mark(it)
		it.beat(1)
	end
	assert.truthy(most ~= nil, "no answer")
	return most :: number
end

-- Runs this, and returns how often the world was written, and what was there each time.
local function watched(it: any, run: () -> ()): { Count }
	local capture, taken = SaveIO.capture, {}
	SaveIO.capture = function(options: any): any
		local raw = capture(options)
		table.insert(taken, counted(it))
		return raw
	end
	local ok, err = pcall(run)
	SaveIO.capture = capture
	assert.truthy(ok, tostring(err))
	return taken
end

-- What a server finds that is given this state.
local function given(state: any): Count
	local count: any = nil
	assert.equal(type(state), "buffer")
	setup(function(it: any)
		it.start(campaign(it, { state = state, store = false }))
		count = counted(it)
	end)()
	return count
end

local function whole(one: Asked): any
	assert.truthy(one.done and one.ok, tostring(one.state))
	assert.equal(type(one.state), "buffer")
	return one.state
end

local function hosting(it: any): any
	return begun(it, campaign(it, { store = false }))
end

return keep({ Core, Vars, FileSystem }, {
	["whatever happens meanwhile, a place that keeps the campaign gets what was there as it was taken"] = function()
		for _, happens in HAPPENS do
			local one: any, live: any = nil, nil
			setup(function(it: any)
				local ana = hosting(it)
				local x, y = keptcampaigns.at()
				if happens.begin ~= nil then
					happens.begin(it, x, y)
				end
				one = ask(it)
				local ticks
				ticks, live = written(it, function(beat: number)
					happens.each(beat, x, y, ana)
				end)
				assert.truthy(ticks >= 12, `{happens.name}: {ticks} ticks`)
				it.beat(1)
				assert.equal(it.warnings, {})
			end)()
			same(given(whole(one)), live, happens.name)
		end
	end,

	["of a world that stands still it is what saveCampaign and save give"] = setup(function(it: any)
		it.start(campaign(it, { store = false }))
		it.look = keptcampaigns.LOOK
		local one, other = ask(it), ask(it, "writeSave")
		it.beat(400)
		assert.equal(keptcampaigns.files(whole(one)), keptcampaigns.files(it.server:saveCampaign()))
		assert.equal(buffer.len(whole(other)), buffer.len(it.server:save()))
	end),

	["two asked for at once are one, and who asks after it was taken gets a newer one"] = function()
		local asked: { Asked }, taken: { Count } = {}, {}
		setup(function(it: any)
			hosting(it)
			taken = watched(it, function()
				asked[1] = ask(it)
				goOn(it, asked, 5)
				asked[2] = ask(it)
				local writing = it.server.campaign.writing
				while not writing.taken do
					mark(it)
					it.beat(1)
				end
				assert.equal(asked[1].done, false)
				mark(it)
				asked[3] = ask(it)
				goOn(it, asked)
			end)
		end)()
		assert.equal(#taken, 2)
		assert.truthy(whole(asked[1]) == whole(asked[2]))
		same(given(whole(asked[1])), taken[1], "the first")
		same(given(whole(asked[3])), taken[2], "the third")
		assert.truthy(taken[2].items.copper > taken[1].items.copper + 1)
	end,

	["one asked for while the server's own is under way is that one, or the next if it was taken before"] = function()
		for _, late in { false, true } do
			local what = if late then "after it was taken" else "before it was taken"
			local one: any, taken: { Count } = nil, {}
			setup(function(it: any)
				begun(it)
				local number = kept(it).state.number
				taken = watched(it, function()
					due(it)
					local writing = it.server.campaign.writing
					for _ = 1, 5 do
						mark(it)
						it.beat(1)
					end
					while late and not writing.taken do
						mark(it)
						it.beat(1)
					end
					assert.equal({ writing.taken, writing.done }, { late, false }, what)
					mark(it)
					one = ask(it)
					goOn(it, { one })
				end)
				it.beat(1)
				-- The store has its own, and once.
				assert.equal(kept(it).state.number, number + 1, what)
				local shared = buffer.tostring(newest(it.data) :: buffer) == buffer.tostring(whole(one))
				assert.equal(shared, not late, what)
			end)()
			assert.equal(#taken, if late then 2 else 1, what)
			same(given(one.state), taken[#taken], what)
		end
	end,

	["the server's own save takes what is written for the place, and has its turn however often that asks"] = setup(
		function(it: any)
			begun(it)
			it.look = 0.0005
			local number, longest, since, asks = kept(it).state.number, 0, 0, 0
			local one = ask(it)
			local taken = watched(it, function()
				for _ = 1, 400 do
					if one.done then
						whole(one)
						one = ask(it)
						asks += 1
					end
					mark(it)
					-- Two seconds a tick.
					it.place.now += 2
					it.beat(1)
					since += 2
					if kept(it).state.number > number then
						number, since = kept(it).state.number, 0
					end
					longest = math.max(longest, since)
				end
			end)
			assert.truthy(asks > 10, `{asks} asked for`)
			-- 120 seconds, and until the one that is under way then is through.
			assert.truthy(longest < 250, `{longest} seconds without a save`)
			assert.truthy(#taken <= asks + 1, `{#taken} written for {asks}`)
		end
	),

	["what is worth a save and comes after the place's was taken has one of its own soon"] = setup(function(it: any)
		begun(it)
		local number = kept(it).state.number
		local one = ask(it)
		local writing = it.server.campaign.writing
		while not writing.taken do
			it.beat(1)
		end
		assert.equal(one.done, false)
		-- It isn't in that one any more, which the server takes for its store all the same.
		it.server.campaign:hear({ type = "researched" })
		it.place.now += 35
		for _ = 1, 20 do
			if not writing.keeps then
				it.beat(1)
			end
		end
		assert.equal({ writing.keeps, writing.done }, { true, false })
		goOn(it, { one })
		it.look = 0
		it.beat(1)
		assert.equal(kept(it).state.number, number + 1)
		-- Half a minute, not the two that others wait.
		pass(it, 45)
		it.beat(1)
		assert.equal(kept(it).state.number, number + 2)
	end),

	["without a store of the server's what the place asks for is the newest that the server has, too"] = setup(
		function(it: any)
			hosting(it)
			pass(it, 100)
			it.look = keptcampaigns.LOOK
			local taken = watched(it, function()
				local one = ask(it)
				goOn(it, { one })
				assert.truthy(it.server.campaign.made.campaign.state == whole(one))
				it.look = 0
				-- It isn't written again for the server right after.
				pass(it, 100)
			end)
			assert.equal(#taken, 1)
		end
	),

	["nothing comes of it if the world ends meanwhile, and the next one asked for is whole"] = function()
		local ends: { { name: string, run: (it: any, ana: any) -> (), stays: boolean } } = {
			{
				name = "the server stops",
				stays = false,
				run = function(it)
					it.server:stop()
				end,
			},
			{
				name = "another round",
				stays = true,
				run = function(it, ana)
					assert.equal(it.server:nextRound(), true)
					ana.link:send({ type = "connectConfirm" })
				end,
			},
			{
				name = "a launch",
				stays = true,
				run = function(_, ana)
					ana.link:send(campaigns.LAUNCH)
				end,
			},
			{
				name = "a fault of the game's",
				stays = true,
				run = function(it, ana)
					local logic = Vars.logic
					local update = logic.update
					logic.update = function()
						error("a fault of the game's", 0)
					end
					it.beat(1)
					logic.update = update
					it.beat(1)
					ana.link:send({ type = "connectConfirm" })
				end,
			},
		}
		for _, what in ends do
			-- As the world is written, and as it is made small.
			for _, late in { false, true } do
				setup(function(it: any)
					local ana = hosting(it)
					campaigns.capture()
					local both = { ask(it), ask(it, "writeSave") }
					goOn(it, both, 5)
					local writing = it.server.campaign.writing
					while late and not writing.taken do
						it.beat(1)
					end
					assert.equal({ both[1].done, both[2].done }, { false, false }, what.name)
					local out: any = {}
					assert.truthy(coroutine.resume(coroutine.create(function()
						out.ok, out.why = pcall(what.run :: any, it, ana)
					end)))
					for _ = 1, 2000 do
						it.beat(1)
						if out.ok ~= nil and both[1].done and both[2].done then
							break
						end
					end
					assert.truthy(out.ok, `{what.name}: {out.why}`)
					for _, one in both do
						assert.equal(one, { done = true, ok = true, state = nil } :: any, what.name)
					end
					local again = ask(it)
					for _ = 1, 2000 do
						it.beat(1)
						if again.done then
							break
						end
					end
					assert.equal({ again.done, again.ok, again.state ~= nil }, { true, true, what.stays }, what.name)
				end)()
			end
		end
	end,

	["of a world that has failed there is nothing to write, as there is nothing to save"] = setup(function(it: any)
		hosting(it)
		-- As it is from when Roblox stopped the script that made a world until the next tick begins another.
		it.server.game.broken = true
		local taken = watched(it, function()
			for _, what in { "writeCampaign", "writeSave", "save" } do
				assert.equal(ask(it, what), { done = true, ok = true, state = nil } :: any, what)
			end
		end)
		assert.equal(#taken, 0)
	end),

	["who waits as the place closes still gets it, and the store has the last word"] = function()
		for _, begins in { true, false } do
			local one: any, taken: { Count }, data: any, last: any = nil, {}, nil, nil
			setup(function(it: any)
				begun(it)
				taken = watched(it, function()
					-- Before the first piece of it is written, or in the middle.
					one = ask(it)
					if not begins then
						goOn(it, { one }, 5)
					end
					assert.equal(one.done, false)
					mark(it)
					last = counted(it)
					keptcampaigns.closes(it)
					goOn(it, { one })
				end)
				data = table.clone(it.data)
			end)()
			assert.equal(#taken, 1)
			same(given(whole(one)), taken[1], "who waited")
			same(given(newest(data)), last, "the store")
		end
	end,

	["one asked for while a launch is under way is the campaign after it"] = function()
		local state: any = nil
		campaigns.slowly(function(it: any)
			local ana = hosting(it)
			campaigns.capture()
			it.look = 0.03
			assert.truthy(coroutine.resume(coroutine.create(function()
				ana.link:send(campaigns.LAUNCH)
			end)))
			assert.truthy(it.server.game.loading ~= nil)
			local one = ask(it)
			campaigns.settle(it)
			it.look = 0
			it.beat(200)
			state = whole(one)
		end)()
		assert.equal(given(state).sector, "frozenForest")
	end,

	["what can't be written is an error for who asked, and the next one is written in one go"] = setup(
		function(it: any)
			hosting(it)
			for _, what in { "writeCampaign", "writeSave" } do
				local capture = SaveIO.capture
				SaveIO.capture = function(): any
					error("no room", 0)
				end
				local one = ask(it, what)
				goOn(it, { one })
				SaveIO.capture = function(options: any): any
					assert.truthy(options == nil or options.ahead == nil, what)
					return capture(options)
				end
				assert.equal(one.ok, false)
				assert.truthy(string.find(tostring(one.state), "no room", 1, true), tostring(one.state))
				local next_ = ask(it, what)
				goOn(it, { next_ })
				SaveIO.capture = capture
				whole(next_)
				-- And then as ever.
				local third = ask(it, what)
				assert.truthy(goOn(it, { third }) >= 12, what)
				whole(third)
			end
		end
	),

	["if Roblox stops the script that writes it, that is an error for who asked, and the next one is whole"] = setup(
		function(it: any)
			hosting(it)
			for _, what in { "writeCampaign", "writeSave" } do
				local one = ask(it, what)
				goOn(it, { one }, 3)
				assert.equal(one.done, false)
				-- As after a script that went on for too long.
				local writing: any = if what == "writeSave"
					then it.server.writings.capture
					else it.server.campaign.writing
				coroutine.close(writing.thread)
				assert.truthy(goOn(it, { one }, 5) <= 5, what)
				assert.equal({ one.done, one.ok }, { true, false }, what)
				assert.truthy(string.find(tostring(one.state), "stopped", 1, true), tostring(one.state))
				local next_ = ask(it, what)
				goOn(it, { next_ })
				whole(next_)
			end
		end
	),

	["a campaign that only nextRound brought is given, too"] = function()
		local state: any = nil
		setup(function(it: any)
			hosting(it)
			state = it.server:saveCampaign()
		end)()
		setup(function(it: any)
			it.start({
				rounds = function(): any
					return hosted.options()
				end,
			})
			local ana = it.enter("ana")
			it.beat(1)
			assert.equal(it.server:writeCampaign(), nil)
			assert.equal(it.server:nextRound({ campaign = { state = state }, planets = { "serpulo" } }), true)
			ana.link:send({ type = "connectConfirm" })
			it.beat(1)
			it.look = keptcampaigns.LOOK
			local both = { ask(it), ask(it) }
			local taken = watched(it, function()
				assert.truthy(goOn(it, both) >= 12)
			end)
			assert.equal(#taken, 1)
			assert.truthy(whole(both[1]) == whole(both[2]))
			state = both[1].state
		end)()
		assert.equal(given(state).sector, "groundZero")
	end,

	["a world without a campaign is written the same way, and nothing where save gives nothing"] = function()
		local out: any, live: any = nil, nil
		local function sum(): any
			local core = Vars.state.rules.defaultTeam:core()
			return { core.items:get(Vars.content:item("copper")), Vars.state.wave, Vars.state.tick }
		end
		setup(function(it: any)
			it.start({
				rounds = function(): any
					return hosted.options()
				end,
			})
			it.enter("ana")
			it.beat(5)
			it.look = keptcampaigns.LOOK
			local capture, count = SaveIO.capture, 0
			SaveIO.capture = function(options: any): any
				count += 1
				live = sum()
				return capture(options)
			end
			local both = { ask(it, "writeSave"), ask(it, "writeSave") }
			goOn(it, both)
			SaveIO.capture = capture
			assert.equal(count, 1)
			out = whole(both[1])
			assert.truthy(out == whole(both[2]))
			assert.equal(it.warnings, {})
		end)()
		setup(function(it: any)
			it.start({ save = out })
			assert.equal(sum(), live)
		end)()
		setup(function(it: any)
			it.start({
				rounds = function(): any
					return { mode = "hexPvp", seed = 3 }
				end,
			})
			for _, what in { "save", "writeSave", "writeCampaign" } do
				assert.equal(ask(it, what), { done = true, ok = true, state = nil } :: any, what)
			end
		end)()
	end,
})
