--!strict
-- Rodustry: original file (GPL-3.0).
-- A campaign is its player's, and it is written beside the game that goes on (SaveAhead): what is in the store is always one whole campaign,
-- through whatever happens meanwhile, and one that the releases before read, as this one reads theirs. All of it by a place's server and its store,
-- and by what the next server finds there.
local fs = require("@lune/fs")
local assert = require("../assert")
local Call = require("../../src/core/gen/Call") :: any
local campaigns = require("./campaigns")
local Core = require("../../src/core/arc/Core") :: any
local FileSystem = require("../../src/core/java/FileSystem") :: any
local Groups = require("../../src/core/gen/Groups") :: any
local json = require("../../tools/json")
local keep = require("../keep")
local keptcampaigns = require("./keptcampaigns")
local SaveIO = require("../../src/core/io/SaveIO") :: any
local Vars = require("../../src/core/Vars") :: any

local setup, campaign, kept, pass = campaigns.setup, campaigns.campaign, campaigns.kept, campaigns.pass
local item, put, core, count = keptcampaigns.item, keptcampaigns.put, keptcampaigns.core, keptcampaigns.count

-- Seconds that go by each time that somebody looks at the clock: with it a save takes many ticks.
local LOOK = 0.002

local function counted(it: any): keptcampaigns.Count
	return count(it.server:campaignStatus())
end

-- A server that has saved once, on groundZero with a base, and Ana, its owner.
local function begun(it: any, options: any?): any
	it.start(options or campaign(it))
	local ana = it.enter("ana")
	it.beat(2)
	campaigns.capture()
	keptcampaigns.base()
	pass(it, 35)
	it.beat(1)
	it.look = LOOK
	return ana
end

-- Goes on until the next save begins to be written.
local function due(it: any)
	local game = it.server.game
	it.place.now += 130
	for _ = 1, 100 do
		if #game.works > 0 then
			return
		end
		it.beat(1)
	end
	error("no save begins")
end

-- Goes on until there is nothing left to write, and does this before each tick, with how many there were. Returns how many ticks went by until the
-- world was taken, and what was there then.
local function written(it: any, each: (beat: number) -> ()): (number, keptcampaigns.Count)
	local game, capture = it.server.game, SaveIO.capture
	local beat, took, live = 0, nil :: number?, nil :: any
	SaveIO.capture = function(options: any): any
		local raw = capture(options)
		if options ~= nil and options.ahead ~= nil then
			took, live = beat, counted(it)
		end
		return raw
	end
	local ok, err = pcall(function()
		while #game.works > 0 do
			if took == nil then
				each(beat)
			end
			it.beat(1)
			beat += 1
			assert.truthy(beat < 5000, "it is never written")
		end
	end)
	SaveIO.capture = capture
	assert.truthy(ok, tostring(err))
	assert.truthy(took ~= nil, "it was written ahead")
	it.beat(1)
	return took :: number, live
end

-- What the next server finds is what was there as the world was taken.
local function same(found: keptcampaigns.Count, live: keptcampaigns.Count, what: string)
	for _, field in { "items", "blocks", "units", "configs", "researched", "sectors", "sector", "wave", "tick" } do
		assert.equal((found :: any)[field], (live :: any)[field], `{what}: {field}`)
	end
end

local function unit(name: string): any
	for _, one in Groups.unit do
		if one.type.name == name then
			return one
		end
	end
	return error(`no {name}`)
end

-- What may happen in each tick of a save. (x, y) is the core's tile, and base() says what is by it.
type Happens = {
	name: string,
	plain: boolean?,
	begin: ((it: any, x: number, y: number) -> ())?,
	each: (beat: number, x: number, y: number, ana: any) -> (),
}

local HAPPENS: { Happens } = {
	{
		name = "buildings are put and broken",
		each = function(beat, x, y)
			put("router", x - 20 + beat % 20, y - 12)
			if beat >= 4 then
				Vars.world:tile(x - 20 + (beat - 4) % 20, y - 12):setAir()
			end
		end,
	},
	{
		name = "a unit builds, and the core pays",
		begin = function(_, x, y)
			for i = 0, 5 do
				Call.setTile(
					Vars.world:tile(x - 4 + i * 2, y + 6),
					Vars.content:block("air"),
					Vars.state.rules.defaultTeam,
					0
				)
			end
		end,
		each = function(beat, x, y)
			local BuildPlan = require("../../src/core/entities/units/BuildPlan") :: any
			local alpha = unit("alpha")
			if beat % 3 == 0 and beat < 18 then
				alpha:addBuild(BuildPlan.new(x - 4 + beat // 3 * 2, y + 6, 0, Vars.content:block("copper-wall")))
				alpha.updateBuilding = true
			end
		end,
	},
	{
		name = "items go from a storage by the core and from one far off into it",
		each = function(_, x, y)
			local near, far = Vars.world:build(x + 4, y), Vars.world:build(x + 10, y + 10)
			near.items:remove(item("titanium"), 1)
			core().items:add(item("titanium"), 1)
			far.items:remove(item("silicon"), 3)
			core().items:add(item("silicon"), 3)
		end,
	},
	{
		name = "a launch pad is filled and emptied",
		each = function(beat, x, y)
			local pad = Vars.world:build(x + 16, y)
			local amount = if beat % 6 < 3 then 5 else -5
			pad.items:add(item("copper"), amount)
			core().items:add(item("copper"), -amount)
		end,
	},
	{
		name = "a unit picks up a storage and a crafter with what is in them, and puts them down elsewhere",
		each = function(beat, x, y)
			local mega = unit("mega")
			if beat % 4 == 0 then
				mega:set((x + 20) * 8, (y + 6) * 8)
				mega:dropLastPayload()
				mega:dropLastPayload()
			elseif beat % 4 == 2 then
				local from = if beat % 8 == 2 then Vars.world:build(x + 10, y - 6) else nil
				mega:pickup(from or Vars.world:build(x + 20, y + 6))
			end
		end,
	},
	{
		name = "a unit takes items out of a crafter and brings them to a turret, another crafter and the core",
		begin = function(_, x, y)
			Vars.world:build(x + 10, y - 6).items:set(item("graphite"), 60)
			local turret = Vars.world:build(x + 14, y - 6)
			turret.ammo:clear()
			turret.totalAmmo = 0
			unit("poly"):clearItem()
		end,
		each = function(beat, x, y)
			local poly, press = unit("poly"), Vars.world:build(x + 10, y - 6)
			if beat % 2 == 0 then
				Call.takeItems(press, item("graphite"), 1, poly)
			else
				local to = if beat % 6 == 1
					then Vars.world:build(x + 14, y - 6)
					elseif beat % 6 == 3 then press
					else core()
				Call.transferItemTo(poly, item("graphite"), 1, poly.x, poly.y, to)
			end
		end,
	},
	{
		name = "something is researched, and the core pays",
		each = function(beat, _, _, ana)
			if beat == 5 then
				ana.link:send({ type = "research", content = "conveyor" })
			elseif beat == 9 then
				ana.link:send({ type = "research", content = "junction" })
			end
		end,
	},
	{
		name = "a unit that carries items and a building is lost, and so are buildings",
		each = function(beat, x, y)
			if beat == 6 then
				unit("mega"):kill()
				unit("poly"):kill()
			elseif beat == 8 then
				Vars.world:build(x + 10, y + 10):kill()
				Vars.world:build(x + 14, y - 6):kill()
			end
		end,
	},
}

return keep({ Core, Vars, FileSystem }, {
	["what the release v0.1.8 kept is all there, and what is kept in turn is to the byte what that release would"] = function()
		local file = json.decode(fs.readFile("tests/roblox/saves/campaign-v0.1.8.json"))
		local found, files, now = keptcampaigns.goesOn(file.data)
		assert.equal(found, file.count)
		assert.equal(files, file.files)
		assert.equal(now, file.files)
	end,

	["whatever happens while a save is written, the next server finds what was there as it was taken"] = function()
		for _, happens in HAPPENS do
			local data: any, live: any, ticks = nil, nil, 0
			setup(function(it: any)
				local ana = begun(it)
				local x, y = keptcampaigns.at()
				if happens.begin ~= nil then
					happens.begin(it, x, y)
				end
				local number = kept(it).state.number
				due(it)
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
			for name, amount in live.plain do
				if name ~= "sand" then
					assert.equal(found.plain[name], amount, `{happens.name}: {name}`)
				end
			end
		end
	end,
})
