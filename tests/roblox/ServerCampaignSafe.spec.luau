--!strict
-- Rodustry: original file (GPL-3.0).
-- A campaign is its player's, and it is written beside the game that goes on (SaveAhead): what is in the store is always one whole campaign,
-- through whatever happens meanwhile, and one that the releases before read, as this one reads theirs. All of it by a place's server and its store,
-- and by what the next server finds there.
local fs = require("@lune/fs")
local assert = require("../assert")
local campaigns = require("./campaigns")
local Core = require("../../src/core/arc/Core") :: any
local FileSystem = require("../../src/core/java/FileSystem") :: any
local HAPPENS = require("./happens")
local json = require("../../tools/json")
local keep = require("../keep")
local keptcampaigns = require("./keptcampaigns")
local Vars = require("../../src/core/Vars") :: any

local setup, kept = campaigns.setup, campaigns.kept
local item, put = keptcampaigns.item, keptcampaigns.put
local begun, due, written, same = keptcampaigns.begun, keptcampaigns.due, keptcampaigns.written, keptcampaigns.same

return keep({ Core, Vars, FileSystem }, {
	["what the release v0.1.8 kept is all there, and what is kept in turn is to the byte what that release would"] = function()
		local file = json.decode(fs.readFile("tests/roblox/saves/campaign-v0.1.8.json"))
		local found, files, now = keptcampaigns.goesOn(file.data)
		assert.equal(found, file.count)
		assert.equal(files, file.files)
		assert.equal(now, file.files)
	end,

	["what unloaders put on belts meanwhile is missing at most, and only as much as they can move in that time"] = function()
		local UNLOADERS = 6
		local data: any, live: any, ticks = nil, nil, 0
		setup(function(it: any)
			begun(it)
			local x, y = keptcampaigns.at()
			it.look = 0
			it.beat(1)
			it.look = keptcampaigns.LOOK
			for i = -1, 1 do
				for side = -1, 1, 2 do
					local from = x + 10 + side * 2
					for step = 1, 7 do
						put("titanium-conveyor", from + side * step, y + 10 + i, if side == 1 then 0 else 2)
					end
				end
			end
			due(it)
			ticks, live = written(it, function(beat: number)
				if beat == 0 then
					-- They begin with it, which is the worst that can be: later the belts give away as much as they get.
					for i = -1, 1 do
						for side = -1, 1, 2 do
							put("unloader", x + 10 + side * 2, y + 10 + i):configure(item("silicon"))
						end
					end
				end
			end)
			data = table.clone(it.data)
		end)()
		local found = keptcampaigns.found(data)
		same(found, live, "the storage")
		local missing = (live.plain.silicon or 0) - (found.plain.silicon or 0)
		assert.truthy(live.plain.silicon > UNLOADERS, `{live.plain.silicon} on the belts`)
		assert.truthy(missing >= 0 and missing <= UNLOADERS * (11 / 60 * ticks + 1), `{missing} in {ticks} ticks`)
	end,

	["whatever happens while a save is written, the next server finds what was there as it was taken"] = function()
		local most = 0
		for _, happens in HAPPENS do
			local data: any, live: any, ticks, sand = nil, nil, 0, 0
			setup(function(it: any)
				local ana = begun(it)
				local x, y = keptcampaigns.at()
				if happens.begin ~= nil then
					happens.begin(it, x, y)
				end
				for i = 0, 9 do
					Vars.world:build(x - 11 + i, y):handleStack(item("sand"), 3, nil)
				end
				local number = kept(it).state.number
				due(it)
				sand = keptcampaigns.counted(it).items.sand or 0
				ticks, live = written(it, function(beat: number)
					happens.each(beat, x, y, ana)
				end)
				assert.equal(kept(it).state.number, number + 1)
				assert.truthy(ticks >= 12, `{happens.name}: {ticks} ticks`)
				-- And then the server crashes: nobody saves any more.
				data = table.clone(it.data)
			end)()
			local found = keptcampaigns.found(data)

			same(found, live, happens.name)
			-- What a belt holds is as old as it was written, so what it brought to the core since is in both, and no more than that.
			local twice, came = (found.plain.sand or 0) - (live.plain.sand or 0), live.items.sand - sand
			most = math.max(most, twice)
			assert.truthy(twice >= 0 and twice <= came, `{happens.name}: {twice} of {came}`)
			for name, amount in live.plain do
				if name ~= "sand" then
					assert.equal(found.plain[name], amount, `{happens.name}: {name}`)
				end
			end
		end
		assert.truthy(most > 0, "the belts went on")
	end,
})
