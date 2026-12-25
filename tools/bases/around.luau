--!strict
-- Rodustry: original file (GPL-3.0).
-- What the updates of a large base cost around the buildings' own work (docs/lanes/dispatch.md): for each kind of block the time of its own
-- updateTile, of updateConsumption, of what is left of BuildingComp.update, and of the questions whether it can rest.
--
--   lune run tools/bases/around [--length 3] [--settle 90] [--ticks 60] [--rows 25] [--from build/late.campaign] [--sector serpulo-27]
--
-- In a building's turn there is a clock around one of the four only, and which one goes by the building and the update. So none sees what another's
-- clock costs, and what its own costs is taken off. Everything is interpreted.
local process = require("@lune/process")
local loader = require("../../bench/loader")
local start = require("./start")

local options: { [string]: string } =
	{ length = "3", settle = "90", ticks = "60", rows = "25", from = "", sector = "serpulo-27" }
for i = 1, #process.args, 2 do
	local name = string.match(process.args[i], "^%-%-(%l+)$") or ""
	assert(options[name], `no option {process.args[i]}`)
	options[name] = process.args[i + 1]
end
local function number(name: string): number
	return assert(tonumber(options[name]), `--{name} takes a number`)
end

local PARTS = { "update", "updateTile", "updateConsumption", "ask" }
type Kind = { name: string, count: { number }, seconds: { number } }

local clock = os.clock
local load = loader.new("none")
local host = load("tests/hostcampaign")
host.closing(function()
	local world = start(load, host, options.sector, options.from)
	local builds, Idle = load("src/core/gen/Groups").build, load("src/core/entities/Idle")
	local length = number("length")
	for _ = 1, number("settle") do
		world:step(length, length)
	end

	local on, found = false, {} :: { [any]: Kind }
	-- which of the four has its clock in this building's turn
	local function turnOf(build: any): number
		return if on then (build.id * 7 + builds.idle.pass) % 4 + 1 else 0
	end
	local function note(block: any, part: number, took: number)
		local kind = found[block]
		if kind == nil then
			kind = { name = block.name, count = { 0, 0, 0, 0 }, seconds = { 0, 0, 0, 0 } }
			found[block] = kind
		end
		kind.count[part] += 1
		kind.seconds[part] += took
	end
	-- The same method of two classes stays the same one, since the game goes by that (LiquidFlow).
	local clocked: { [any]: any } = {}
	local function wrap(class: any, part: number)
		local method = PARTS[part]
		local does = class[method]
		if clocked[does] == nil then
			local with = function(self: any)
				if turnOf(self) ~= part then
					does(self)
					return
				end
				local began = clock()
				does(self)
				note(self.block, part, clock() - began)
			end
			clocked[does], clocked[with] = with, with
		end
		class[method] = clocked[does]
	end
	local seen: { [any]: boolean } = {}
	for _, class in { load("src/core/entities/comp/BuildingComp"), load("src/core/entities/Building") } do
		for part = 1, 3 do
			wrap(class, part)
		end
	end
	for _, build in builds do
		local class = getmetatable(build)
		if not seen[class] then
			seen[class] = true
			for part = 1, 3 do
				wrap(class, part)
			end
		end
	end
	-- the rest of the pass over the group, which has a clock of its own in every other update of the world
	local others = { "ask", "more", "settle", "calm", "begin", "cheating" }
	local parts: { [string]: { number } } = {}
	local ask, depth = Idle.ask, 0
	for _, name in others do
		local does, part = Idle[name], { 0, 0 }
		parts[name] = part
		Idle[name] = function(idle: any, build: any, place: any, more: any): any
			local clocks = if name == "ask" then turnOf(build) == 4 else on and depth == 0
			if not clocks then
				return does(idle, build, place, more)
			end
			depth += 1
			local began = clock()
			local result = does(idle, build, place, more)
			local took = clock() - began
			depth -= 1
			if name == "ask" then
				note(build.block, 4, took)
			else
				part[1] += 1
				part[2] += took
			end
			return result
		end
	end
	local whole, passes = 0, 0
	local update = builds.update
	builds.update = function(group: any, filter: any)
		local began = clock()
		update(group, filter)
		if on then
			whole += clock() - began
			passes += 1
		end
	end
	-- what a call through such a clock costs that the clock itself sees
	local cost = math.huge
	local function nothing(_self: any) end
	for _ = 1, 5 do
		local sum = 0
		for _ = 1, 20000 do
			local began = clock()
			nothing(ask)
			sum += clock() - began
		end
		cost = math.min(cost, sum / 20000)
	end
	local ticks = number("ticks")
	-- whose turn it is goes by the building and the update, so that each part has the same buildings and the same moods of the machine
	on = true
	for _ = 1, ticks do
		world:step(length, length)
	end
	on = false

	local kinds: { Kind } = {}
	for _, kind in found do
		for part = 1, 4 do
			-- each part had its clock in one of four turns
			kind.seconds[part] = math.max(kind.seconds[part] - kind.count[part] * cost, 0) * 4
			kind.count[part] *= 4
		end
		table.insert(kinds, kind)
	end
	table.sort(kinds, function(a, b): boolean
		return if a.seconds[1] == b.seconds[1] then a.name < b.name else a.seconds[1] > b.seconds[1]
	end)
	print(
		string.format(
			"  %-24s %8s %8s | us each: %7s %7s %7s %7s | ms: %7s %7s",
			"by kind, an update of the world",
			"updates",
			"ms",
			"own",
			"consume",
			"rest",
			"ask",
			"around",
			"asks"
		)
	)
	local function line(name: string, kind: Kind)
		local count, all, own = kind.count[1], kind.seconds[1], kind.seconds[2]
		local consume = kind.seconds[3]
		local each = 1e6 / math.max(count, 1)
		print(
			string.format(
				"  %-31s %8.1f %8.2f |          %7.1f %7.1f %7.1f %7.1f |     %7.2f %7.2f",
				name,
				count / ticks,
				all / ticks * 1000,
				own / math.max(kind.count[2], 1) * 1e6,
				consume / math.max(kind.count[3], 1) * 1e6,
				(all - own - consume) * each,
				kind.seconds[4] / math.max(kind.count[4], 1) * 1e6,
				(all - own) / ticks * 1000,
				kind.seconds[4] / ticks * 1000
			)
		)
	end
	local all: Kind = { name = "all", count = { 0, 0, 0, 0 }, seconds = { 0, 0, 0, 0 } }
	for i, kind in kinds do
		for part = 1, 4 do
			all.count[part] += kind.count[part]
			all.seconds[part] += kind.seconds[part]
		end
		if i <= number("rows") then
			line(kind.name, kind)
		end
	end
	line("all", all)
	print(
		string.format("  %.1f calls of updateConsumption, %.1f questions", all.count[3] / ticks, all.count[4] / ticks)
	)
	for _, name in others do
		local part = parts[name]
		if name ~= "ask" then
			local took = math.max(part[2] - part[1] * cost, 0) / ticks * 1000
			print(string.format("  Idle.%-10s %8.1f calls, %6.2f ms", name, part[1] / ticks, took))
		end
	end
	print(string.format("  the pass over the group, with the clocks in it: %.2f ms", whole / passes * 1000))
	world:close()
end)()
