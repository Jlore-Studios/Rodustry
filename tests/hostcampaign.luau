--!strict
-- Rodustry: original file (GPL-3.0).
-- For the specs of a campaign with a server as its host (src/api/Campaign.luau): closing(body) runs a test with the game's
-- files at hand, the base parts of tests/baseparts.luau and upstream's own maps, and closes its worlds after it.
-- create(options) makes a world that is a campaign. events(world, ...) are those of the types named, without their ticks.
-- twoBases(planets) makes one that has groundZero, captured, and frozenForest, where it is played.
local fs = require("@lune/fs")
local Api = require("../src/api")
local Call: any = require("../src/core/gen/Call")
local ContentType: any = require("../src/core/ctype/ContentType")
local FileSystem = require("../src/core/java/FileSystem")
local Team: any = require("../src/core/game/Team")
local Vars: any = require("../src/core/Vars")
local assert = require("./assert")
local baseparts = require("./baseparts")

local hostcampaign = {}

local open: { any } = {}

-- What was read, and false for what isn't there. The files don't change, and Lune yields for each time it reads one.
local files: { [string]: buffer | false } = {}

-- The game's files, as useFiles takes them.
function hostcampaign.read(path: string): buffer?
	local known = files[path]
	if known == nil then
		local source = `upstream/mindustry/core/assets/{path}`
		known = if string.sub(path, 1, 5) == "maps/" and fs.isFile(source)
			then buffer.fromstring(fs.readFile(source))
			else baseparts.read(path) or false
		files[path] = known
	end
	return known or nil
end

function hostcampaign.create(options: any?): any
	local all = table.clone(options or {})
	all.campaign = all.campaign or {}
	all.planets = all.planets or { "serpulo" }
	all.seed = all.seed or 3
	local world = Api.createWorld(all)
	table.insert(open, world)
	return world
end

function hostcampaign.closing(body: () -> ()): () -> ()
	return function()
		local before = FileSystem.current.resource
		Api.useFiles(hostcampaign.read)
		local ok, err = pcall(body)
		for _, world in open do
			world:close()
		end
		table.clear(open)
		Api.useFiles(before)
		if not ok then
			error(err, 0)
		end
	end
end

function hostcampaign.events(world: any, ...: string): { any }
	local types, out = { ... }, {}
	for _, event in world:events() do
		if #types == 0 or table.find(types, event.type) ~= nil then
			local plain = table.clone(event)
			plain.tick = nil
			table.insert(out, plain)
		end
	end
	return out
end

function hostcampaign.core(): any
	return Vars.state.rules.defaultTeam:core()
end

-- Gives the core what would take minutes to mine.
function hostcampaign.stock(amounts: { [string]: number })
	for name, amount in amounts do
		hostcampaign.core().items:set(Vars.content:item(name), amount)
	end
end

function hostcampaign.put(name: string, x: number, y: number, config: any?): any
	Vars.world:tile(x, y):setNet(Vars.content:block(name), Team.sharded, 0)
	local build = Vars.world:build(x, y)
	if config ~= nil then
		build:configure(config)
	end
	return build
end

-- A sector of the campaign, by its preset.
function hostcampaign.of(world: any, name: string): any
	for _, sector in world:campaign().sectors do
		if sector.preset == name then
			return sector
		end
	end
	error(`no {name}`)
end

-- To make a sector takes longer than to load it, so the first world of a spec that has them is the state of the others.
local bases: buffer? = nil

-- groundZero, captured and left for frozenForest. Ana is its owner, whose intents the function returned applies, and Ben is
-- a guest with a client.
function hostcampaign.twoBases(planets: { string }?): (any, (intent: any) -> { any })
	if bases == nil then
		local world = hostcampaign.create({ planets = { "serpulo", "erekir" } })
		world:join({ id = "a", name = "Ana", owner = true })
		world:step(2)
		Call.sectorCapture()
		Vars.content:getByName(ContentType.sector, "frozenForest"):unlock()
		world:step(2)
		hostcampaign.stock({ copper = 4000, lead = 4000 })
		assert.equal(
			{ world:apply("a", { type = "playSector", sector = "frozenForest", items = { copper = 500 } }) },
			{ true }
		)
		bases = world:saveCampaign()
		world:close()
	end
	local world = hostcampaign.create({ planets = planets, campaign = { state = bases } })
	world:join({ id = "a", name = "Ana", owner = true })
	world:join({ id = "b", name = "Ben", client = true })
	assert.equal(world:campaign().sector.items, { copper = 500 })
	hostcampaign.events(world)
	return world, function(intent: any): { any }
		return { world:apply("a", intent) }
	end
end

return hostcampaign
