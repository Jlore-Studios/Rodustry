--!strict
-- Rodustry: original file (GPL-3.0).
-- What comes between while a campaign is written beside its game (SaveAhead): a launch, the end of its sector, and the next save. The store has the whole
-- campaign from before or the whole new one. ServerCampaignSafe has what the game does meanwhile, and ServerCampaignClosed the end of the server.
local assert = require("../assert")
local Call = require("../../src/core/gen/Call") :: any
local campaigns = require("./campaigns")
local Core = require("../../src/core/arc/Core") :: any
local FileSystem = require("../../src/core/java/FileSystem") :: any
local keep = require("../keep")
local keptcampaigns = require("./keptcampaigns")
local Vars = require("../../src/core/Vars") :: any

local setup, campaign, kept, pass = campaigns.setup, campaigns.campaign, campaigns.kept, campaigns.pass
local item, core = keptcampaigns.item, keptcampaigns.core
local begun, due, written, same = keptcampaigns.begun, keptcampaigns.due, keptcampaigns.written, keptcampaigns.same
local counted, found, newest = keptcampaigns.counted, keptcampaigns.found, keptcampaigns.newest

local function text(data: any): string
	return buffer.tostring(newest(data) :: buffer)
end

-- The core has another amount in each tick, so each has a campaign of its own.
local function mark(it: any)
	it.marks = (it.marks or 1000) + 1
	core().items:set(item("copper"), it.marks)
end

-- A launch rests on its way, in the thread of whoever asked for it.
local function asks(machine: any, intent: any)
	assert.truthy(coroutine.resume(coroutine.create(function()
		machine.link:send(intent)
	end)))
end

return keep({ Core, Vars, FileSystem }, {
	["a launch in the middle: the campaign from before it or after it, and nothing in both sectors"] = function()
		local states: { [string]: any }, before: any, after: any = {}, nil, nil
		setup(function(it: any)
			local ana = begun(it)
			-- It is paid for by the core.
			campaigns.capture()
			it.look = 0
			pass(it, 40)
			it.beat(1)
			it.look = keptcampaigns.LOOK
			before = counted(it)
			due(it)
			local launched = false
			local function look()
				states[text(it.data)] = table.clone(it.data)
			end
			look()
			for beat = 1, 5000 do
				if beat == 8 then
					asks(ana, campaigns.LAUNCH)
					launched = true
				end
				it.beat(1)
				look()
				if launched and #it.server.game.works == 0 and it.server.game.loading == nil then
					break
				end
			end
			assert.equal(campaigns.sector(it), "frozenForest")
			it.look = 0
			pass(it, 40)
			it.beat(1)
			look()
			after = counted(it)
		end)()
		local old, new = 0, 0
		for _, data in states do
			local there = found(data)
			if there.sector == "groundZero" then
				old += 1
				assert.equal(there.items, before.items)
				assert.equal(there.sectors, {})
			else
				new += 1
				assert.equal(there.sector, "frozenForest")
				assert.equal(there.sectors, after.sectors)
				assert.equal(there.items, after.items)
				-- What the launch took along and cost is gone from where it began.
				assert.truthy(there.sectors.groundZero.items.copper < before.items.copper - 40)
			end
		end
		assert.truthy(old >= 1 and new >= 1, `{old} {new}`)
	end,

	["a sector that is lost in the middle, and begun again: never a map of one with the core of the other"] = function()
		for _, again in { false, true } do
			local what = if again then "begun again" else "lost"
			local states: { [string]: any }, before: any = {}, nil
			setup(function(it: any)
				local ana = begun(it)
				before = counted(it)
				due(it)
				for beat = 1, 5000 do
					if beat == 8 then
						ana.link:send({ type = "abandonSector", sector = "groundZero" })
					elseif beat == 10 and again then
						asks(ana, { type = "playSector", sector = "groundZero" })
					end
					it.beat(1)
					if beat > 10 and #it.server.game.works == 0 and it.server.game.loading == nil then
						break
					end
				end
				states[text(it.data)] = table.clone(it.data)
				it.look = 0
				pass(it, 40)
				it.beat(1)
				states[text(it.data)] = table.clone(it.data)
				assert.equal(it.warnings, {}, what)
			end)()
			local ruins = 0
			for _, data in states do
				local there = found(data)
				assert.equal(there.sector, "groundZero")
				assert.equal(there.researched, before.researched, what)
				if there.blocks["vault sharded"] ~= nil then
					same(there, before, what)
					continue
				end
				-- A new one, as it begins, with what was left of the base for nobody.
				ruins += 1
				assert.equal(there.units, {}, what)
				assert.equal(there.blocks["core-shard sharded"], 1, what)
				assert.equal(there.wave, 1, what)
				for name, amount in before.blocks do
					local block = string.match(name, "^(%S+) sharded$") :: string
					if block ~= "core-shard" and block ~= "container" then
						assert.equal(there.blocks[`{block} derelict`], amount, `{what}: {block}`)
					end
				end
				assert.equal(there.items.silicon, before.items.silicon, what)
			end
			assert.truthy(ruins >= 1, what)
		end
	end,

	["a sector that is captured in the middle"] = function()
		local data: any, live: any
		setup(function(it: any)
			it.start(campaign(it))
			it.enter("ana")
			it.beat(2)
			keptcampaigns.base()
			pass(it, 35)
			it.beat(1)
			it.look = keptcampaigns.LOOK
			assert.equal(Vars.state.rules.sector.info.wasCaptured, false)
			due(it)
			local _, taken = written(it, function(beat: number)
				if beat < 9 then
					Vars.state.rules.waves = true
				elseif beat == 9 then
					Call.sectorCapture()
				end
			end)
			assert.equal(Vars.state.rules.sector.info.wasCaptured, true)
			live, data = taken, table.clone(it.data)
		end)()
		setup(function(it: any)
			it.data = data
			it.start(campaign(it))
			same(counted(it), live, "captured")
			assert.equal({ Vars.state.rules.sector.info.wasCaptured, Vars.state.rules.waves }, { true, false })
		end)()
	end,

	["a server so slow that the next save is due before one is through finishes that one first"] = setup(
		function(it: any)
			local ana = begun(it)
			due(it)
			local number, saves, beats = kept(it).state.number, 0, 0
			-- Something worth a save happens all the time, and each tick takes five seconds.
			for _ = 1, 120 do
				mark(it)
				it.server.campaign:hear({ type = "researched" })
				pass(it, 5)
				beats += 1
				if kept(it).state.number > number then
					number = kept(it).state.number
					saves += 1
				end
				-- After 300 seconds without a word another server could have it.
				local silent = 1000000 + it.place.now - kept(it).at
				assert.truthy(silent < 200, `not heard of for {silent} seconds`)
			end
			assert.truthy(saves >= 3, `{saves} in {beats} ticks`)
			it.leave(ana)
		end
	),
})
