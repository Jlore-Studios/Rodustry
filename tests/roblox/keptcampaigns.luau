--!strict
-- Rodustry: original file (GPL-3.0).
-- For the specs of what a campaign's save holds: base() makes a sector on bare ground with something of each kind in it, and count() sums up what there
-- is of all that can be counted, in the world that is played or in one that was just loaded.
--
-- goesOn(data) has a server go on with what a data store has, and says what is there, and what that server keeps in turn.
local serde = require("@lune/serde")
local assert = require("../assert")
local Base64Coder = require("../../src/core/arc/util/serialization/Base64Coder") :: any
local campaigns = require("./campaigns")
local File = require("../../src/core/java/File") :: any
local Fi = require("../../src/core/arc/files/Fi") :: any
local Groups = require("../../src/core/gen/Groups") :: any
local StorageBlock = require("../../src/core/world/blocks/storage/StorageBlock") :: any
local Team = require("../../src/core/game/Team") :: any
local savefiles = require("../savefiles")
local Streams = require("../../src/core/arc/util/io/Streams") :: any
local Vars = require("../../src/core/Vars") :: any
local SaveIO = require("../../src/core/io/SaveIO") :: any
local ZipFile = require("../../src/core/java/ZipFile") :: any
local Zlib = require("../../src/core/java/Zlib") :: any

local keptcampaigns = {}

-- What there is, by name. Of what buildings hold, `items` has what is in cores, storages, launch pads and with units, in what they carry, too, and
-- `plain` all else.
export type Count = {
	items: { [string]: number },
	plain: { [string]: number },
	blocks: { [string]: number },
	units: { [string]: number },
	configs: { [string]: string },
	researched: { string },
	sectors: { [string]: any },
	sector: string,
	wave: number,
	tick: number,
}

function keptcampaigns.item(name: string): any
	return Vars.content:item(name)
end

function keptcampaigns.put(name: string, x: number, y: number, rotation: number?): any
	Vars.world:tile(x, y):setNet(Vars.content:block(name), Team.sharded, rotation or 0)
	return Vars.world:build(x, y)
end

function keptcampaigns.core(): any
	return Vars.state.rules.defaultTeam:core()
end

function keptcampaigns.unit(name: string, x: number, y: number): any
	return Vars.content:unit(name):spawn(Team.sharded, x * 8, y * 8)
end

local function add(to: { [string]: number }, name: string, amount: number)
	if amount ~= 0 then
		to[name] = (to[name] or 0) + amount
	end
end

-- status: the campaign's (server:campaignStatus()).
function keptcampaigns.count(status: any): Count
	local out: Count = {
		items = {},
		plain = {},
		blocks = {},
		units = {},
		configs = {},
		researched = table.clone(status.researched),
		sectors = {},
		sector = status.sector.preset,
		wave = Vars.state.wave,
		tick = Vars.state.tick,
	}
	table.sort(out.researched)
	-- Storages beside a core have its items.
	local seen: { [any]: boolean } = {}
	local function building(build: any, carried: boolean)
		local block = build.block
		add(out.blocks, `{block.name} {build.team.name}`, 1)
		local items = build.items
		if items ~= nil and not seen[items] then
			seen[items] = true
			local late = carried or StorageBlock.instanceOf(block) or block.name == "launch-pad"
			for _, item in Vars.content:items() do
				add(if late then out.items else out.plain, item.name, items:get(item))
			end
		end
		if build.ammo ~= nil and build.totalAmmo ~= nil then
			add(if carried then out.items else out.plain, `ammo of {block.name}`, build.totalAmmo)
		end
		local config = if not carried then build:config() else nil
		if type(config) == "table" and config.name ~= nil then
			out.configs[`{build.tile.x},{build.tile.y}`] = config.name
		end
	end
	local function unit(one: any)
		add(out.units, one.type.name, 1)
		if one.stack ~= nil and one.stack.item ~= nil then
			add(out.items, one.stack.item.name, one.stack.amount)
		end
		for _, payload in one.payloads or {} :: any do
			if payload.build ~= nil then
				building(payload.build, true)
			else
				unit(payload.unit)
			end
		end
	end
	-- Groups.build has only those that update.
	for y = 0, Vars.world:height() - 1 do
		for x = 0, Vars.world:width() - 1 do
			local tile = Vars.world:tile(x, y)
			if tile.build ~= nil and tile.build.tile == tile then
				building(tile.build, false)
			end
		end
	end
	for _, one in Groups.unit do
		unit(one)
	end
	for _, sector in status.sectors do
		if sector.preset ~= out.sector then
			out.sectors[sector.preset or tostring(sector.id)] = { items = sector.items, captured = sector.captured }
		end
	end
	return out
end

-- Has the sector be bare ground, with nothing of its own map but its core. What is built on it is this file's.
local function bare()
	local air, stone = Vars.content:block("air"), Vars.content:block("stone")
	local core = keptcampaigns.core()
	for y = 0, Vars.world:height() - 1 do
		for x = 0, Vars.world:width() - 1 do
			local tile = Vars.world:tile(x, y)
			if tile.build ~= core then
				tile:setBlock(air)
			end
			tile:setFloor(stone)
			tile:setOverlay(air)
		end
	end
end

-- Where the core is, as a tile. What base() builds is by it.
function keptcampaigns.at(): (number, number)
	local tile = keptcampaigns.core().tile
	return tile.x, tile.y
end

-- A core that is fed from a storage, by an unloader between them, one that is far off, belts, a turret, a crafter, a sorter, a pad,
-- and units that carry items and a building.
function keptcampaigns.base()
	bare()
	local item, put = keptcampaigns.item, keptcampaigns.put
	local x, y = keptcampaigns.at()
	local core = keptcampaigns.core()
	core.items:clear()
	core.items:set(item("copper"), 1000)
	core.items:set(item("lead"), 700)
	local from = put("container", x + 3, y)
	from.items:set(item("titanium"), 200)
	put("unloader", x + 2, y):configure(item("titanium"))
	local far = put("vault", x + 10, y + 10)
	far.items:set(item("silicon"), 300)
	far.items:set(item("graphite"), 100)
	for i = 0, 9 do
		local belt = put("conveyor", x - 11 + i, y, 0)
		belt:handleStack(item("sand"), 2, nil)
	end
	put("graphite-press", x + 10, y - 6).items:set(item("graphite"), 8)
	put("duo", x + 14, y - 6):handleStack(item("graphite"), 5, nil)
	put("sorter", x + 14, y - 8):configure(item("lead"))
	put("launch-pad", x + 16, y).items:set(item("copper"), 40)
	put("ground-factory", x - 8, y - 8)
	local carrier = keptcampaigns.unit("mega", x + 20, y + 6)
	carrier:pickup(put("container", x + 20, y + 6))
	carrier.payloads:first().build.items:set(item("titanium"), 50)
	keptcampaigns.unit("poly", x + 6, y + 6).stack:set(item("lead"), 12)
end

-- The newest state that a data store has, as CampaignStore keeps it. Nil if there is none.
function keptcampaigns.newest(data: any): buffer?
	local state = data.campaign_ana.state
	if state == nil then
		return nil
	end
	local parts = {}
	for part = 1, state.count do
		parts[part] = data[`campaign_ana/{state.number}/{part}`]
	end
	return Base64Coder.decode(table.concat(parts))
end

-- A save without what is another each time that it is written: its date, and the order of the rules' set of what is researched, which in Java, too, is as
-- its content's identity hashes have it.
local function plainly(bytes: buffer): string
	local text = string.gsub(
		buffer.tostring(bytes),
		"(researched:{values:%[)([^%]]*)",
		function(before: string, names: string): string
			local all = string.split(names, ",")
			table.sort(all)
			return before .. table.concat(all, ",")
		end
	)
	return (string.gsub(text, "(%z\5saved%z.)%d+", "%1", 1))
end

-- What files a state has, by name, each as a hash of what is in it. How it is deflated doesn't count.
function keptcampaigns.files(state: buffer): { [string]: string }
	local file = Fi.new("/tmp/counted.zip")
	file:writeBytes(state, false)
	local zip = ZipFile.new(File.new("/tmp/counted.zip"))
	local out = {}
	for _, entry in zip:entries() do
		local name = entry:getName()
		local stream = zip:getInputStream(entry)
		local bytes = Streams.copyBytes(stream)
		stream:close()
		if string.sub(name, -5) == ".msav" then
			bytes = Zlib.inflate(bytes)
		end
		out[name] = serde.hash("sha256", plainly(bytes))
	end
	zip:close()
	file:delete()
	return out
end

-- Has a server go on with what a data store has. Returns what is there as it begins, the files of what it has saved by itself within half a minute, and
-- those of what saveCampaign() gives right then. No time passes here while it writes, so nothing in it is older than the rest.
function keptcampaigns.goesOn(data: any): (Count, { [string]: string }, { [string]: string })
	local count: any, files: any, now: any = nil, nil, nil
	campaigns.setup(function(it: any)
		it.data = data
		savefiles.begin(3)
		it.start(campaigns.campaign(it))
		count = keptcampaigns.count(it.server:campaignStatus())
		local number = data.campaign_ana.state.number
		it.enter("ana")
		while data.campaign_ana.state.number == number do
			campaigns.pass(it, 5)
			assert.truthy(it.server:status().tick < 100, "it doesn't save")
		end
		files = keptcampaigns.files(keptcampaigns.newest(data) :: buffer)
		now = keptcampaigns.files(it.server:saveCampaign())
	end)()
	return count, files, now
end

-- What a server finds that begins with what a data store has, as after a crash. Its own data store is a copy.
function keptcampaigns.found(data: any): Count
	local count: any = nil
	campaigns.setup(function(it: any)
		it.data = table.clone(data)
		it.start(campaigns.campaign(it))
		count = keptcampaigns.count(it.server:campaignStatus())
	end)()
	return count
end

-- Seconds that go by each time that somebody looks at the clock: with it a save takes many ticks.
keptcampaigns.LOOK = 0.002

function keptcampaigns.counted(it: any): Count
	return keptcampaigns.count(it.server:campaignStatus())
end

-- A server that has saved once, on groundZero with a base, and Ana, its owner.
function keptcampaigns.begun(it: any, options: any?): any
	it.start(options or campaigns.campaign(it))
	local ana = it.enter("ana")
	it.beat(2)
	campaigns.capture()
	keptcampaigns.base()
	campaigns.pass(it, 35)
	it.beat(1)
	it.look = keptcampaigns.LOOK
	return ana
end

-- Goes on until the next save begins to be written.
function keptcampaigns.due(it: any)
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
function keptcampaigns.written(it: any, each: (beat: number) -> ()): (number, Count)
	local game, capture = it.server.game, SaveIO.capture
	local beat, took, live = 0, nil :: number?, nil :: any
	SaveIO.capture = function(options: any): any
		local raw = capture(options)
		if options ~= nil and options.ahead ~= nil then
			took, live = beat, keptcampaigns.counted(it)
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
function keptcampaigns.same(found: Count, live: Count, what: string)
	for _, field in
		{ "items", "plain", "blocks", "units", "configs", "researched", "sectors", "sector", "wave", "tick" }
	do
		assert.equal((found :: any)[field], (live :: any)[field], `{what}: {field}`)
	end
end

-- A data store that takes its time: from slow.seconds on, each request takes so many seconds, and is told of once it is done. To be asked for before the
-- campaign's store is made.
export type Slow = { seconds: number, done: (request: string) -> () }

function keptcampaigns.slowly(it: any): Slow
	local slow: Slow = { seconds = 0, done = function() end }
	local world = it.place.server
	local service = world.services.DataStoreService
	local get = service.GetDataStore
	service.GetDataStore = function(...: any): any
		local store = get(...)
		for request, run in table.clone(store) do
			store[request] = function(...: any): any
				if slow.seconds > 0 then
					world.task.wait(slow.seconds)
				end
				local out = run(...)
				slow.done(request)
				return out
			end
		end
		return store
	end
	return slow
end

-- As Roblox closes the server: what waits for that, in a thread of its own, goes on until it is through. Returns how many seconds that took.
function keptcampaigns.closes(it: any): number
	local thread = coroutine.create(it.closing[#it.closing])
	local began = it.place.now
	assert.truthy(coroutine.resume(thread))
	while coroutine.status(thread) ~= "dead" do
		it.beat(1)
		assert.truthy(it.place.now < began + 1000, "it never closes")
	end
	return it.place.now - began
end

return keptcampaigns
