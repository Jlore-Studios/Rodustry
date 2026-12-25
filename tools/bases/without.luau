--!strict
-- Rodustry: original file (GPL-3.0).
-- The most that a large base could gain from each family of buildings: its updates, and the questions whether they can rest, do nothing in
-- every other update of the world, and those two halves are compared (docs/lanes/update27.md). The world is another one after it.
--
--   lune run tools/bases/without [--length 2] [--settle 200] [--pairs 45]
local process = require("@lune/process")
local landing = require("./landing")
local loader = require("../../bench/loader")
local stats = require("../../bench/stats")

local options: { [string]: number } = { length = 2, settle = 200, pairs = 45 }
for i = 1, #process.args, 2 do
	local name = string.match(process.args[i], "^%-%-(%l+)$") or ""
	assert(options[name], `no option {process.args[i]}`)
	options[name] = assert(tonumber(process.args[i + 1]), `{process.args[i]} takes a number`)
end
local length = options.length

local FAMILIES: { { any } } = {
	{
		"what moves liquids",
		{
			"bridge-conduit",
			"phase-conduit",
			"liquid-router",
			"liquid-container",
			"liquid-tank",
			"conduit",
			"pulse-conduit",
		},
	},
	{ "pumps", { "water-extractor", "impulse-pump", "rotary-pump", "mechanical-pump" } },
	{ "unloaders", { "unloader" } },
	{ "crafters and drills", { "cryofluid-mixer", "blast-drill", "pneumatic-drill", "cultivator", "phase-weaver" } },
	{ "item bridges", { "bridge-conveyor", "phase-conveyor", "junction", "mass-driver" } },
	{ "overdrive domes", { "overdrive-dome", "overdrive-projector" } },
	{ "menders", { "mend-projector", "mender" } },
	{ "force projectors", { "force-projector" } },
	{ "landing pads", { "landing-pad" } },
	{ "all of these", {} },
}

local load = loader.new("none")
local host = load("tests/hostcampaign")
host.closing(function()
	landing.open(load("src/core/ui/dialogs/PlanetDialog"))
	local world = host.create({ campaign = { sector = landing.sector("serpulo-27") } })
	load("src/api").settleClasses()
	local Groups, Idle = load("src/core/gen/Groups"), load("src/core/entities/Idle")
	for _ = 1, options.settle do
		world:step(length, length)
	end
	local blocks: { [string]: any } = {}
	for _, build in Groups.build do
		blocks[build.block.name] = build.block
	end
	-- the last family is all of the others'
	for i = 1, #FAMILIES - 1 do
		table.move(FAMILIES[i][2], 1, #FAMILIES[i][2], #FAMILIES[#FAMILIES][2] + 1, FAMILIES[#FAMILIES][2])
	end
	local skipped: { [any]: boolean } = {}
	local ask = Idle.ask
	local wrapped: { [any]: boolean } = {}
	for _, build in Groups.build do
		local class = getmetatable(build)
		if not wrapped[class] then
			wrapped[class] = true
			local update = class.update
			class.update = function(self: any)
				if not skipped[self.block] then
					update(self)
				end
			end
		end
	end
	Idle.ask = function(idle: any, build: any, place: number)
		if not skipped[build.block] then
			ask(idle, build, place)
		end
	end
	for _, family in FAMILIES do
		local with, without = {}, {}
		-- in no even turns: every fourth update asks the same ones whether they can rest
		local seed = 7
		for _ = 1, options.pairs * 2 do
			table.clear(skipped)
			seed = (seed * 1103 + 12345) % 65536
			local skips = seed // 256 % 2 == 1
			if skips then
				for _, name in family[2] do
					if blocks[name] then
						skipped[blocks[name]] = true
					end
				end
			end
			local began = os.clock()
			world:step(length, length)
			table.insert(if skips then without else with, (os.clock() - began) * 1000)
		end
		local a, b = stats.percentile(with, 0.5), stats.percentile(without, 0.5)
		print(
			string.format(
				"%-24s the middle one %6.1f ms, without %6.1f: %.3f. The mean %.3f",
				family[1],
				a,
				b,
				b / a,
				stats.mean(without) / stats.mean(with)
			)
		)
	end
	world:close()
end)()
