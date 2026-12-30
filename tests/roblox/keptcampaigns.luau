--!strict
-- Rodustry: original file (GPL-3.0).
-- For the specs of what a campaign's save holds: base() makes a sector on bare ground with something of each kind in it, and count() sums up what there
-- is of all that can be counted, in the world that is played or in one that was just loaded.
--
-- goesOn(data) has a server go on with what a data store has, and says what is there, and what that server keeps in turn.
local serde = require("@lune/serde")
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
	local from = put("container", x + 4, y)
	from.items:set(item("titanium"), 200)
	put("unloader", x + 3, y):configure(item("titanium"))
	local far = put("vault", x + 10, y + 10)
	far.items:set(item("silicon"), 300)
	far.items:set(item("graphite"), 100)
	for i = 0, 9 do
		local belt = put("conveyor", x - 12 + i, y, 0)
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

-- The rules' set of what is researched, in order: in Java, too, it is written as its content's identity hashes have it, other ones each time.
local function sorted(bytes: buffer): string
	return (
		string.gsub(buffer.tostring(bytes), "(researched:{values:%[)([^%]]*)", function(before: string, names: string)
			local all = string.split(names, ",")
			table.sort(all)
			return before .. table.concat(all, ",")
		end)
	)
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
		out[name] = serde.hash("sha256", sorted(bytes))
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
			assert(it.server:status().tick < 100, "it doesn't save")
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

return keptcampaigns
