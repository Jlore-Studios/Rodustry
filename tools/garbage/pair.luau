--!strict
-- Rodustry: original file (GPL-3.0).
-- What Luau's collector takes of a server's tick: the same world in two processes that take turns tick by tick, one with the collector
-- working and one with it stopped.
--
--   lune run tools/garbage/pair hex [--ticks 1400] [--as server] [--control 1] [--swap 1]
--
-- The collector goes over everything once for each time that as much was allocated as is in use, and rests in between: in the bench's hex
-- that is once in some 1,400 ticks, and fewer say little. With `--control 1` it is stopped in both, so what is told then is chance.
-- `--swap 1` has the one with it stopped begin. Both have to end in the same world.
local fs = require("@lune/fs")
local net = require("@lune/net") :: any
local process = require("@lune/process") :: any
local task = require("@lune/task")
local stats = require("../../bench/stats")

local options: { [string]: string } = { ticks = "1400", as = "server", control = "0", swap = "0" }
local name = "hex"
do
	local i = 1
	while i <= #process.args do
		local option = string.match(process.args[i], "^%-%-(%l+)$")
		if option == nil then
			name = process.args[i]
		else
			i += 1
			assert(options[option], `no option --{option}`)
			options[option] = assert(process.args[i], `--{option} takes a value`)
		end
		i += 1
	end
end

-- How many ticks each has begun, and whether it has ended.
local begun, ended = { 0, 0 }, { false, false }
local port = 20000 + math.floor(os.clock() * 1e6) % 12000
local serving = net.serve(port, function(request: any): any
	local me = tonumber(string.sub(request.path, 2)) :: number
	local other = 3 - me
	begun[me] += 1
	-- The other one waits for its next turn once it has begun as many, or one more. Who is first alternates.
	while not ended[other] do
		local first = (begun[me] % 2 == 1) == (me == 1)
		if begun[other] > begun[me] or (first and begun[other] == begun[me]) then
			break
		end
		task.wait()
	end
	return { status = 200 }
end)

local sides = if options.swap == "1" then { "stopped", "working" } else { "working", "stopped" }
if options.control == "1" then
	sides = { "stopped", "stopped" }
end
fs.writeDir("build/garbage")
local said, times = {}, {} :: { { number } }
for me, collector in sides do
	task.spawn(function()
		local out = `build/garbage/{port}-{me}.txt`
		local args = { "run", "tools/garbage", name, "--by", "time", "--ticks", options.ticks, "--as", options.as }
		for _, more in { "--collector", collector, "--out", out, "--turns", tostring(port), "--side", tostring(me) } do
			table.insert(args, more)
		end
		local result = process.exec("lune", args)
		ended[me] = true
		if not result.ok then
			print(result.stdout, result.stderr)
			process.exit(1)
		end
		said[me] = result.stdout
		times[me] = {}
		for line in string.gmatch(fs.readFile(out), "[^\n]+") do
			table.insert(times[me], tonumber(line) :: number)
		end
		fs.removeFile(out)
	end)
end
while times[1] == nil or times[2] == nil do
	task.wait(0.05)
end
serving.stop()

print(said[1] .. said[2])
local worlds = { string.match(said[1], "after them: (%S+)"), string.match(said[2], "after them: (%S+)") }
assert(worlds[1] == worlds[2], "two worlds")
local ratios = {}
for tick, took in times[1] do
	ratios[tick] = took / times[2][tick]
end
-- The means without the one tick in fifty that differs most: something else had the machine.
local kept = table.clone(ratios)
table.sort(kept)
local low, high = stats.percentile(kept, 0.01), stats.percentile(kept, 0.99)
local sums = { 0, 0 }
for tick, ratio in ratios do
	if ratio >= low and ratio <= high then
		sums[1] += times[1][tick]
		sums[2] += times[2][tick]
	end
end
print(
	string.format(
		"{%s} over {%s}: %.3f by the middle one of the ratios, %.3f by the means",
		sides[1],
		sides[2],
		stats.percentile(ratios, 0.5),
		sums[1] / sums[2]
	)
)
-- In fourteen parts: where the collector was at work.
local parts = {}
local each = math.max(1, #ratios // 14)
for from = 1, #ratios - each + 1, each do
	table.insert(parts, string.format("%.2f", stats.percentile(table.move(ratios, from, from + each - 1, 1, {}), 0.5)))
end
print("part by part: " .. table.concat(parts, " "))
