--!strict
-- Rodustry: original file (GPL-3.0).
-- What a long campaign weighs, for whoever keeps one (docs/API.md, "The campaign"):
--
--   lune run tools/weight [sectors] [buildings] [mixed]      10 and 1500 without
--
-- It goes from sector to sector as an owner does, puts that many buildings around each core, lets them run for ten seconds,
-- and says after each how large saveCampaign()'s buffer is, how long it took, and captureCampaign()'s two halves, with the
-- modules compiled as a Roblox server does (bench/loader). A base is in rows, which compress well. With "mixed" each building is any of them, turned any way,
-- which is worse than what a player builds. It needs upstream's files (tools/fetch-upstream.sh).
local loader = require("../bench/loader")
local process = require("@lune/process")

local load = loader.new("server")
local hostcampaign = load("tests/hostcampaign")
local Base64Coder = load("src/core/arc/util/serialization/Base64Coder")
local Call = load("src/core/gen/Call")
local ContentType = load("src/core/ctype/ContentType")
local Rand = load("src/core/arc/math/Rand")
local Vars = load("src/core/Vars")

local SECTORS, BUILDINGS = tonumber(process.args[1]) or 10, tonumber(process.args[2]) or 1500
local MIXED = process.args[3] == "mixed"
local TICKS = 600
local rand = Rand.new(1)

-- The rows of a base: drills that fill a line of conveyors, what makes something of it, power, and turrets behind walls.
local ROWS = {
	{ "pneumatic-drill" },
	{ "" },
	{ "conveyor", "conveyor", "conveyor", "conveyor", "conveyor", "router" },
	{ "duo", "hail", "copper-wall", "power-node", "solar-panel", "battery" },
	{ "conveyor", "conveyor", "conveyor", "junction", "conveyor", "sorter" },
	{ "graphite-press", "silicon-smelter", "container" },
	{ "" },
	{ "" },
	{ "titanium-conveyor", "titanium-conveyor", "titanium-conveyor", "bridge-conveyor" },
	{ "copper-wall", "titanium-wall", "mender", "combustion-generator" },
}
local ITEMS = { "copper", "lead", "sand", "coal" }

local function free(block: any, x: number, y: number): boolean
	local offset = (block.size - 1) // 2
	for dx = -offset, block.size - 1 - offset do
		for dy = -offset, block.size - 1 - offset do
			local tile = Vars.world:tile(x + dx, y + dy)
			if tile == nil or tile.build ~= nil or tile:floor():isDeep() or not tile:floor().placeableOn then
				return false
			end
		end
	end
	return true
end

local function build(count: number)
	local core = hostcampaign.core()
	local team, placed = core.team, 0
	for radius = 4, 200 do
		for x = core.tile.x - radius, core.tile.x + radius do
			for y = core.tile.y - radius, core.tile.y + radius do
				if math.max(math.abs(x - core.tile.x), math.abs(y - core.tile.y)) ~= radius then
					continue
				elseif placed >= count then
					return
				end
				local row = ROWS[if MIXED then rand:randomInt(#ROWS - 1) + 1 else y % #ROWS + 1]
				local name = row[if MIXED then rand:randomInt(#row - 1) + 1 else x % #row + 1]
				local block = if name == "" then nil else Vars.content:block(name)
				if block ~= nil and free(block, x, y) then
					local tile = Vars.world:tile(x, y)
					tile:setNet(block, team, if MIXED then rand:randomInt(3) else (x // 12) % 4)
					placed += 1
					local made = tile.build
					if made ~= nil and made.items ~= nil then
						local item = Vars.content:item(ITEMS[(x + y) % #ITEMS + 1])
						if made:acceptItem(made, item) then
							made:handleItem(made, item)
						end
					end
				end
			end
		end
	end
end

local function report(world: any, name: string)
	local best, state = math.huge, nil :: any
	local captured, finished = math.huge, math.huge
	for _ = 1, 3 do
		local at = os.clock()
		state = world:saveCampaign()
		best = math.min(best, os.clock() - at)
		at = os.clock()
		local finish = world:captureCampaign()
		captured = math.min(captured, os.clock() - at)
		at = os.clock()
		finish()
		finished = math.min(finished, os.clock() - at)
	end
	local at = os.clock()
	local text = Base64Coder.encode(state)
	local encoded = os.clock() - at
	print(string.format(
		"%-22s %3d by %3d  %5d buildings  %8d bytes  %8d as base64 (%.2f s)  saveCampaign %.2f s, captureCampaign %.2f and %.2f s",
		name,
		Vars.world:width(),
		Vars.world:height(),
		-- Those that stand, the core among them.
		hostcampaign.core().team:data().buildings.size,
		buffer.len(state),
		#text,
		encoded,
		best,
		captured,
		finished
	))
end

hostcampaign.closing(function()
	local world = hostcampaign.create()
	world:join({ id = "owner", name = "Owner", owner = true })
	world:step(5)
	Vars.logic:play()
	local kept = 0
	local function settle(name: string)
		build(BUILDINGS)
		world:step(TICKS)
		kept += 1
		report(world, name)
		-- What the next launch costs, and what upstream's planet map wants of the last sector.
		for _, item in Vars.content:items() do
			hostcampaign.core().items:set(item, 4000)
		end
		if not Vars.state:getSector():isCaptured() then
			Call.sectorCapture()
		end
		world:step(5)
	end
	for _, kind in { ContentType.item, ContentType.block, ContentType.sector, ContentType.unit, ContentType.liquid } do
		for _, content in Vars.content:getBy(kind) do
			if content.unlock ~= nil then
				content:unlock()
			end
		end
	end
	settle("groundZero")
	local serpulo = Vars.content:getByName(ContentType.planet, "serpulo")
	-- Its presets first, as far as they can be reached, and then whatever is near.
	for pass = 1, 2 do
		for _, sector in serpulo.sectors do
			if kept >= SECTORS then
				return
			elseif sector:hasBase() or (sector.preset ~= nil) ~= (pass == 1) then
				continue
			end
			local ok = world:apply("owner", { type = "playSector", sector = { planet = "serpulo", id = sector.id } })
			if ok then
				settle(sector:name())
			end
		end
	end
end)()
