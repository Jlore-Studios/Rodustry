--!strict
-- Rodustry: original file (GPL-3.0).
-- The moments of Hex PvP at which its server stands still for longer than a tick: a round begins and everyone is sent it, a hex
-- falls, a player's last hexes fall, a player leaves, and one comes into a running round (docs/lanes/hexserver.md).
--
--   lune run tools/hexserver/moments [full-5] [--from build/before]
--
-- The world is one of bench/rounds. --from is another checkout inside of this one (tools/before.sh) that has bench/round too.
-- Each world's hash says whether two checkouts still play the same.
local process = require("@lune/process")
local loader = require("../../bench/loader")

local name, from = "full-5", ""
do
	local i = 1
	while i <= #process.args do
		if process.args[i] == "--from" then
			i += 1
			from = `{assert(process.args[i], "--from takes a folder")}/`
		else
			name = process.args[i]
		end
		i += 1
	end
end
local own = loader.new((process.env.AS or "server") :: any)
local function load(path: string): any
	return own(from .. path)
end
local Api = load("src/api")

local function clock(run: () -> ()): number
	local started = os.clock()
	run()
	return (os.clock() - started) * 1000
end
local function say(what: string, time: number)
	print(string.format("%8.1f ms  %s", time, what))
end

-- A round with 16 players begins.
do
	local world = Api.createWorld({ mode = "hexPvp", seed = 5, round = 5 })
	local ids = {}
	local names = Api.packetReader().names
	for i = 1, 16 do
		local id = `p{i}`
		ids[i] = id
		assert(world:join({ id = id, name = id, client = true, deltas = true, names = names }))
		world:packets(id)
		assert(world:apply(id, { type = "connectConfirm" }))
	end
	Api.settleClasses()
	world:step(10)
	for _ = 1, 2 do
		say(
			"the next round begins",
			clock(function()
				world:startRound()
			end)
		)
		for _, id in ids do
			world:packets(id)
			assert(world:apply(id, { type = "connectConfirm" }))
		end
		world:step(10)
	end
	print(`             {world:hash()}`)
	world:close()
end

local round = load("bench/round").start(name, {})
local world, mode = round.world, round.mode
local tick = 0
local function step()
	tick += 1
	round.act(tick)
	world:step()
end
local function steps(count: number): number
	local longest = 0
	for _ = 1, count do
		longest = math.max(longest, clock(step))
	end
	return longest
end
steps(60)
say("the longest of 30 ticks", steps(30))

local function entry(hexes: number, but: any): any
	for _, one in mode.entries do
		if one.fell == nil and one ~= but and mode:hexes(one.team) >= hexes then
			return one
		end
	end
	return error(`nobody holds {hexes}`)
end
local one = entry(3, nil)
local other = entry(1, one)
local function falls(all: boolean)
	local cores = {}
	for _, core in one.team:cores() do
		table.insert(cores, core)
	end
	for i, core in cores do
		if all or i == 1 then
			core.lastDamage = other.team
			core:kill()
		end
	end
end
falls(false)
say("one hex of several falls", steps(20))
falls(true)
say("a player's last hexes fall", steps(20))
local third = entry(2, other)
say(
	"a player leaves",
	clock(function()
		world:leave(third.uuid)
	end)
)
steps(20)
local names = Api.packetReader().names
for i = 1, 3 do
	local id = `late {i}`
	say(
		"a player comes",
		clock(function()
			assert(world:join({ id = id, name = id, client = true, deltas = true, names = names }))
		end)
	)
	-- A host spreads this over several updates (`enough`). Here it is all at once.
	say(
		"and their world is packed",
		clock(function()
			world:packets(id)
		end)
	)
	say(
		"and their client is ready",
		clock(function()
			assert(world:apply(id, { type = "connectConfirm" }))
		end)
	)
	steps(10)
end
print(`             {world:hash()}`)
round.stop()
