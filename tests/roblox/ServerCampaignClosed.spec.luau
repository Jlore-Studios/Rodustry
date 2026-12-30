--!strict
-- Rodustry: original file (GPL-3.0).
-- What ends or meets a save while a campaign is written beside its game (SaveAhead): the server closes or crashes, its owner leaves, somebody asks for
-- it, or an error. The store has the whole campaign from before or the whole new one, and never an older one after a newer.
local assert = require("../assert")
local campaigns = require("./campaigns")
local Core = require("../../src/core/arc/Core") :: any
local FileSystem = require("../../src/core/java/FileSystem") :: any
local JsonIO = require("../../src/core/io/JsonIO") :: any
local keep = require("../keep")
local keptcampaigns = require("./keptcampaigns")
local SaveIO = require("../../src/core/io/SaveIO") :: any
local Vars = require("../../src/core/Vars") :: any
local ZipOutputStream = require("../../src/core/java/ZipOutputStream") :: any

local setup, campaign, kept, pass = campaigns.setup, campaigns.campaign, campaigns.kept, campaigns.pass
local item, core = keptcampaigns.item, keptcampaigns.core
local begun, due, written, same = keptcampaigns.begun, keptcampaigns.due, keptcampaigns.written, keptcampaigns.same
local counted, found, newest = keptcampaigns.counted, keptcampaigns.found, keptcampaigns.newest

type Count = keptcampaigns.Count

local function text(data: any): string
	return buffer.tostring(newest(data) :: buffer)
end

-- The core has another amount in each tick, so each has a campaign of its own.
local function mark(it: any)
	it.marks = (it.marks or 1000) + 1
	core().items:set(item("copper"), it.marks)
end

local function marks(count: Count): number
	-- Forty are in the pad.
	return count.items.copper - 40
end

-- Goes on, with a mark in each tick, for so many or until the save is through.
local function goOn(it: any, ticks: number)
	for _ = 1, ticks do
		if #it.server.game.works == 0 then
			return
		end
		mark(it)
		it.beat(1)
	end
end

return keep({ Core, Vars, FileSystem }, {
	["a server that closes in the middle keeps the campaign as it is then, or a crash the one before"] = function()
		-- After so many ticks of the save: as it begins, in the map, as it is made small, and once the store has it.
		for _, ticks in { 0, 7, 15, 24, 40, 1000 } do
			local what = `after {ticks} ticks`
			local data: any, live: any, before, seconds = nil, nil, "", 0
			local seen: { [string]: any } = {}
			setup(function(it: any)
				local slow = keptcampaigns.slowly(it)
				begun(it)
				before = text(it.data)
				slow.seconds = 1
				-- The server can crash as each request is through.
				slow.done = function()
					seen[text(it.data)] = table.clone(it.data)
				end
				due(it)
				goOn(it, ticks)
				if ticks == 1000 then
					it.beat(70)
				end
				mark(it)
				live = counted(it)
				seconds = keptcampaigns.closes(it)
				assert.equal(kept(it).holder, nil, what)
				assert.equal(it.warnings, {}, what)
				data = it.data
			end)()
			-- What waits for it is given 30 seconds.
			assert.truthy(seconds < 15, `{what}: {seconds} seconds`)
			same(found(data), live, what)
			local last, count = text(data), 0
			seen[before], seen[last] = nil, nil
			for _, one in seen do
				-- The save that was under way got to the store.
				count += 1
				local there = found(one)
				assert.truthy(marks(there) > 1000 and marks(there) < marks(live), `{what}: {marks(there)}`)
			end
			assert.truthy(count <= 1, `{what}: {count} between`)
		end
	end,

	["a server that has lost the campaign to another in the middle writes nothing over it, and says so once"] = function()
		-- As the world is written, and as the store writes the parts.
		for _, storing in { false, true } do
			local what = if storing then "in the store" else "in the game"
			setup(function(it: any)
				local slow = keptcampaigns.slowly(it)
				local options, heard = campaign(it), {} :: { any }
				function options.onEvent(event: any)
					if event.type == "campaignNotKept" then
						table.insert(heard, { event.problem, event.over })
					end
				end
				begun(it, options)
				local before = text(it.data)
				local function lose()
					-- The other one goes on with what was saved last.
					kept(it).holder = "another server"
				end
				slow.done = function(request: string)
					if storing and request == "SetAsync" then
						lose()
					end
				end
				slow.seconds = 1
				due(it)
				if not storing then
					goOn(it, 7)
					lose()
				end
				goOn(it, 5000)
				it.beat(400)
				assert.equal(heard, { { "another server has this campaign", true } }, what)
				-- Nothing of what was written is left, and nothing more comes, neither later nor as this server closes.
				local state = kept(it).state
				it.look = 0
				for _ = 1, 3 do
					mark(it)
					pass(it, 130)
				end
				keptcampaigns.closes(it)
				assert.equal(text(it.data), before, what)
				assert.equal(kept(it).state, state, what)
				assert.equal(kept(it).holder, "another server", what)
				local parts = 0
				for key in it.data do
					parts += if string.find(key, "campaign_ana/", 1, true) == 1 then 1 else 0
				end
				assert.equal(parts, 1, what)
				assert.equal(#heard, 1, what)
			end)()
		end
	end,

	["an owner who leaves in the middle has it all saved, and what happens after that too"] = function()
		local data: any, live: any, last: any, after: any
		setup(function(it: any)
			local ana = begun(it)
			due(it)
			local _, taken = written(it, function(beat: number)
				mark(it)
				if beat == 6 then
					it.leave(ana)
				end
			end)
			assert.equal(#it.server:players(), 0)
			live, data = taken, table.clone(it.data)
			-- The world stands still until somebody comes.
			it.enter("bo")
			mark(it)
			it.beat(3)
			last = counted(it)
			keptcampaigns.closes(it)
			after = it.data
		end)()
		same(found(data), live, "as they left")
		same(found(after), last, "as it closed")
	end,

	["who asks for the campaign or the sector while a save is written has it at once, and the store has them in their order"] = function()
		local asked: { any }, data: any, live: any = {}, nil, nil
		local order: { number } = {}
		setup(function(it: any)
			local options = campaign(it)
			local store = options.campaign.store
			options.campaign.store = {
				load = function(): buffer?
					return store:load()
				end,
				save = function(_: any, state: buffer?, leaving: boolean): boolean
					if state ~= nil then
						table.insert(order, it.marks)
					end
					return store:save(state, leaving)
				end,
			}
			begun(it, options)
			local before = text(it.data)
			due(it)
			table.clear(order)
			local function ask()
				local state, tick = it.server:saveCampaign(), it.server:status().tick
				table.insert(asked, { state = state, live = counted(it) })
				assert.truthy(it.server:save() ~= nil)
				assert.equal(it.server:status().tick, tick)
			end
			local _, taken = written(it, function(beat: number)
				mark(it)
				if beat == 5 or beat == 14 then
					ask()
					-- It is theirs to keep. The store waits for its own.
					assert.equal(text(it.data), before)
				end
			end)
			live, data = taken, table.clone(it.data)
			assert.equal(#order, 1)

			-- While what was taken is made small, too: what is asked for then is newer than what the store gets.
			due(it)
			local taking = it.server.campaign.tick
			local capture, taken2 = SaveIO.capture, nil :: any
			SaveIO.capture = function(options_: any): any
				local raw = capture(options_)
				if options_ ~= nil and options_.ahead ~= nil then
					taken2 = counted(it)
				end
				return raw
			end
			while taken2 == nil do
				mark(it)
				it.beat(1)
			end
			SaveIO.capture = capture
			assert.truthy(#it.server.game.works == 1)
			mark(it)
			ask()
			it.look = 0
			it.beat(3)
			assert.equal(#it.server.game.works, 0)
			assert.truthy(it.server.campaign.tick > taking)
			table.insert(asked, { state = newest(it.data), live = taken2 })
			-- The last word is the newest.
			mark(it)
			local last = counted(it)
			keptcampaigns.closes(it)
			table.insert(asked, { state = newest(it.data), live = last })
			assert.equal(#order, 3)
			for i = 2, #order do
				assert.truthy(order[i] > order[i - 1])
			end
		end)()
		same(found(data), live, "the store's")
		for i, one in asked do
			local there: any = nil
			setup(function(it: any)
				it.start(campaign(it, { state = one.state }))
				there = counted(it)
			end)()
			same(there, one.live, `the one asked for {i}`)
		end
	end,

	["an error in a piece of it leaves the save before, and the next one is whole"] = function()
		-- The building whose contents can't be written, the rules, the rest of the world, and what makes it small.
		local breaks: { { name: string, set: (it: any, fail: boolean) -> (), stays: boolean? } } = {}
		local function breaking(name: string, module: any, field: string, only: ((...any) -> boolean)?)
			local real = module[field]
			table.insert(breaks, {
				name = name,
				set = function(_: any, fail: boolean)
					module[field] = if fail
						then function(...: any): any
							if only == nil or only(...) then
								error("it broke", 0)
							end
							return real(...)
						end
						else real
				end,
			})
		end
		table.insert(breaks, {
			name = "a building",
			set = function(_: any, fail: boolean)
				local x, y = keptcampaigns.at()
				local press = Vars.world:build(x + 10, y - 6)
				press.write = if fail
					then function()
						error("it broke", 0)
					end
					else nil
			end,
		})
		breaking("the rules", JsonIO, "write", function(value: any): boolean
			return value == Vars.state.rules
		end)
		breaking("the world", SaveIO, "capture")
		breaking("what makes it small", ZipOutputStream, "putNextEntry")
		-- And if it fails each time that it is written ahead, the next one isn't.
		breaking("what was written ahead", SaveIO, "capture", function(options: any): boolean
			return options ~= nil and options.ahead ~= nil
		end)
		breaks[#breaks].stays = true
		for _, one in breaks do
			local data: any, live: any
			setup(function(it: any)
				local options, heard = campaign(it), {} :: { any }
				function options.onEvent(event: any)
					if event.type == "campaignNotKept" then
						table.insert(heard, event)
					end
				end
				begun(it, options)
				local before = text(it.data)
				it.server.campaign:hear({ type = "researched" })
				due(it)
				one.set(it, true)
				local ok, err = pcall(function()
					for _ = 1, 5000 do
						if #it.server.game.works == 0 then
							break
						end
						mark(it)
						it.beat(1)
					end
				end)
				if not one.stays then
					one.set(it, false)
				end
				assert.truthy(ok, tostring(err))
				it.beat(2)
				assert.equal(#heard, 1, one.name)
				assert.truthy(string.find(heard[1].problem, "it broke", 1, true) ~= nil, heard[1].problem)
				assert.equal(heard[1].over, false)
				assert.equal(text(it.data), before, one.name)
				assert.truthy(it.server:status() ~= nil, "the game goes on")
				-- It was worth a save, and still is.
				mark(it)
				it.look = 0
				local number = kept(it).state.number
				pass(it, 40)
				it.beat(1)
				assert.equal(kept(it).state.number, number + 1, one.name)
				assert.equal(#heard, 1, one.name)
				one.set(it, false)
				live, data = marks(counted(it)), table.clone(it.data)
			end)()
			local there = found(data)
			assert.equal(marks(there), live, one.name)
			assert.equal(there.blocks["vault sharded"], 1, one.name)
		end
	end,
})
