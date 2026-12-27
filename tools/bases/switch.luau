--!strict
-- Rodustry: original file (GPL-3.0).
-- What the lists of some kinds of buildings save (Idle.pouring: LiquidFlow, UnloadFlow, WorkFlow), in one game that has them on and off in turns.
--
--   lune run tools/bases/switch unloader[,blast-drill ...] [--length 2] [--settle 100] [--rounds 10] [--updates 15] [--keep 1] [--from <file>]
--
-- The world is the same with and without them, to the bit, so what differs is the time. Each round is on, off, off, on, and the next one off, on, on, off,
-- with so many updates each: a world that grows, and what comes round in it, costs both as much. One round
-- is within some 15 in 100, all of them within 5: `pair` is much finer. Everything is interpreted, as in Studio.
--
-- To switch them off takes two things: that flowFor has none begin, and that those which have begun end. A building is asked flowFor only after an
-- update of its own, and one in a list has none, so it goes on for as long as nobody wakes it. With `--keep 1` that second half is left
-- out, which shows what a switch without it measures: nothing.
local process = require("@lune/process")
local loader = require("../../bench/loader")
local start = require("./start")

local options: { [string]: number } = { length = 2, settle = 100, rounds = 10, updates = 15, keep = 0 }
local kinds: { [string]: boolean }, from: string? = {}, nil
do
	local i = 1
	while i <= #process.args do
		local name = string.match(process.args[i], "^%-%-(%w+)$")
		if name == nil then
			for _, kind in string.split(process.args[i], ",") do
				kinds[kind] = true
			end
		elseif name == "from" then
			i += 1
			from = process.args[i]
		else
			i += 1
			assert(options[name], `no option --{name}`)
			options[name] = assert(tonumber(process.args[i]), `--{name} takes a number`)
		end
		i += 1
	end
end
if next(kinds) == nil then
	print("switch takes the names of blocks")
	process.exit(2)
end

local load = loader.new("none")
local host = load("tests/hostcampaign")
host.closing(function()
	local world = start(load, host, "serpulo-27", from)
	local Groups, Idle = load("src/core/gen/Groups"), load("src/core/entities/Idle")
	local length = options.length
	for _ = 1, options.settle do
		world:step(length, length)
	end

	local classes: { [any]: any } = {}
	local count = 0
	for _, build in Groups.build do
		if kinds[build.block.name] then
			count += 1
			classes[getmetatable(build)] = build.flowFor
		end
	end
	local function none(_build: any): any
		return nil
	end
	-- Of these kinds, how many are in a list now.
	local function listed(): number
		local now = 0
		for _, build in Groups.build do
			if kinds[build.block.name] and build.pours then
				now += 1
			end
		end
		return now
	end
	local function turn(on: boolean)
		for class, flowFor in classes do
			class.flowFor = if on then flowFor else none
		end
		if options.keep == 0 then
			for _, build in Groups.build do
				-- one that rests may have a list to go on with
				if kinds[build.block.name] and (build.pours or Groups.build.idle.pauses[build.index__build + 1]) then
					Idle.wake(build)
				end
			end
		end
		-- until they are in it, or out
		for _ = 1, 4 do
			world:step(length, length)
		end
	end

	local ratios, sums, lists = {}, { 0, 0 }, { 0, 0 }
	for round = 1, options.rounds do
		local took = { 0, 0 }
		for _, first in { true, false, false, true } do
			local on = first == (round % 2 == 1)
			turn(on)
			local side = if on then 1 else 2
			local began = os.clock()
			for _ = 1, options.updates do
				world:step(length, length)
			end
			took[side] += (os.clock() - began) * 1000 / (2 * options.updates)
			lists[side] += listed() / (2 * options.rounds)
		end
		sums[1] += took[1] / options.rounds
		sums[2] += took[2] / options.rounds
		table.insert(ratios, took[1] / took[2])
	end
	turn(true)
	local shown = {}
	for _, ratio in ratios do
		table.insert(shown, string.format("%.3f", ratio))
	end
	print(string.format("%d of them, in lists %.0f when on, %.0f when off", count, lists[1], lists[2]))
	print(string.format("on %.1f ms an update, off %.1f ms", sums[1], sums[2]))
	print(string.format("on takes %.3f of the time, by round: %s", sums[1] / sums[2], table.concat(shown, " ")))
end)()
