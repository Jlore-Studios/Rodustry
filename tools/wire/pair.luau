--!strict
-- Rodustry: original file (GPL-3.0).
-- What a change saves the server as a player joins: this checkout and another one, in one process, in turn.
--
--   lune run tools/wire/pair build/before [base|sector|fight|hex] [--settle 3] [--pairs 15] [--as server|none|native] [--swap 1]
--
-- `build/before` is another checkout, inside of this one: sh tools/before.sh makes it. Both make the world of tools/wire's by that name,
-- take the same ticks, and write it for its first player `pairs` times, once here and once there, and who comes first alternates. It
-- prints the middle of what each took: to write upstream's stream, to pack that for a player who comes into a world that nobody else
-- did just before, and to pack it for the next one. Both have to come to the same bytes and the same hash. With `--swap 1` the other one
-- makes its world last.
local fs = require("@lune/fs")
local process = require("@lune/process")
local loader = require("../../bench/loader")
local stats = require("../../bench/stats")
local worlds = require("./worlds")

local options: { [string]: string } = { settle = "3", pairs = "15", as = "server", swap = "0" }
local words: { string } = {}
do
	local i = 1
	while i <= #process.args do
		local name = string.match(process.args[i], "^%-%-(%l+)$")
		if name == nil then
			table.insert(words, process.args[i])
		else
			i += 1
			assert(options[name], `no option --{name}`)
			options[name] = assert(process.args[i], `--{name} takes a value`)
		end
		i += 1
	end
end
local folder, name = words[1], words[2] or "base"
if folder == nil or not fs.isDir(`{folder}/src/core`) then
	print("pair takes the folder of another checkout, inside of this one")
	process.exit(2)
end

type Side = {
	name: string,
	world: any,
	step: (tick: number) -> (),
	write: () -> (),
	raw: string,
	packet: string,
	times: { [string]: { number } },
	stop: () -> (),
}

local STAGES = { "write", "pack, the first", "pack, the next" }

local function make(side: string, from: string): Side
	local own = loader.new(options.as :: any)
	local function load(path: string): any
		return own(from .. path)
	end
	local it = worlds.make(load, name)
	load("src/api").settleClasses()
	local ByteArrayOutputStream = load("src/core/java/ByteArrayOutputStream")
	local Groups, Vars = load("src/core/gen/Groups"), load("src/core/Vars")
	local NetworkIO, WorldPack = load("src/core/net/NetworkIO"), load("src/net/WorldPack")
	local id = WorldPack.id(WorldPack.names())
	local function sizeOf(block: number): number
		return Vars.content:block(block).size
	end
	local out: Side = {
		name = side,
		world = it.world,
		step = function(tick)
			it.act(tick)
			it.world:step()
		end,
		write = function() end,
		raw = "",
		packet = "",
		times = {},
		stop = it.stop,
	}
	for _, stage in STAGES do
		out.times[stage] = {}
	end
	-- As Connection.sendWorld does it.
	function out.write()
		local kept = {}
		local began = os.clock()
		local stream, marks = ByteArrayOutputStream.new(), {}
		NetworkIO.writeWorld(Groups.player:index(0), stream, function()
			table.insert(marks, stream:size())
		end)
		local raw = stream:toByteArray()
		table.insert(out.times.write, (os.clock() - began) * 1000)
		for i = 2, #STAGES do
			began = os.clock()
			-- Older code takes no `kept`.
			local packet = WorldPack.pack(raw, marks, sizeOf, id, kept)
			table.insert(out.times[STAGES[i]], (os.clock() - began) * 1000)
			local bytes = buffer.tostring(packet)
			assert(i == 2 or bytes == out.packet, `{side}: the next player's packet is another`)
			out.packet = bytes
		end
		out.raw = buffer.tostring(raw)
	end
	return out
end

local before: Side, now: Side
if options.swap == "0" then
	before = make("before", `{folder}/`)
	now = make("now", "")
else
	now = make("now", "")
	before = make("before", `{folder}/`)
end
for tick = 1, assert(tonumber(options.settle), "--settle takes a number") * 60 do
	before.step(tick)
	now.step(tick)
end
for i = 1, assert(tonumber(options.pairs), "--pairs takes a number") do
	local first, second = before, now
	if i % 2 == 0 then
		first, second = now, before
	end
	first.write()
	second.write()
	assert(before.raw == now.raw, "the streams differ")
	assert(before.packet == now.packet, "the packets differ")
end
print(`{name}: {#now.raw} bytes, packed {#now.packet}. ms, the middle of {options.pairs}:`)
for _, stage in STAGES do
	local was, is = stats.percentile(before.times[stage], 0.5), stats.percentile(now.times[stage], 0.5)
	print(string.format("  %-16s %7.1f before, %7.1f now: %.2f of it", stage, was, is, is / was))
end
local was, is = before.world:hash(), now.world:hash()
print(`the world after it: {is}`)
if was ~= is then
	print(`ANOTHER WORLD: {was} before`)
	process.exit(1)
end
before.stop()
now.stop()
