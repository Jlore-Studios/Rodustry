--!strict
-- Rodustry: original file (GPL-3.0).
-- One of the two clients that tools/frame/pair compares, which starts it: `lune run tools/frame/turn <folder> <server's port> <script>
-- <pair's port> <name>`. It plays the script as tools/play's client does, and in what that measures asks for leave before each frame.
local net = require("@lune/net") :: any
local process = require("@lune/process") :: any
local serde = require("@lune/serde") :: any

local checkout = require("./checkout")
local loader = require("../../bench/loader")
local Profiler = require("../../bench/Profiler")
local pulse: () -> number = loader.new("none")("bench/pulse")
local side = require("./side")
local standins = require("./standins")
local still = require("../garbage/still")

local folder, port, script, turns, me = table.unpack(process.args :: { string })
-- How many times as many frames as the script says: loading takes most of a run, so more cost little and say more.
local TIMES = 3

-- What PARTS names has a clock of its own, in both clients: how long each takes in a frame says more of a small change than the frame does.
local parts: { [string]: boolean }? = nil
for _, name in string.split(process.env.PARTS or "", ",") do
	if name ~= "" then
		parts = parts or {}
		(parts :: any)[name] = true
	end
end
local profiler = Profiler.new()

local given = checkout(folder, { port, script })
local client = side((process.env.KIND or "none") :: loader.Kind, folder, given, function(file: string, module: any)
	if parts ~= nil then
		profiler:watch(file, module, parts)
	end
end, standins.tell, true)

-- Answered once it is this one's turn.
local function ask(what: string, body: any?)
	local answer = net.request({
		url = `http://127.0.0.1:{turns}/{what}`,
		method = "POST",
		headers = { name = me },
		body = serde.encode("json", body or {}),
	})
	assert(answer.ok, answer.body)
	table.clear(standins.told)
end

local measuring = false
local meter = client.meter
meter.told = nil
-- TRIAL is for the new one alone.
meter.side = me
function meter.frame(seconds: number)
	if measuring then
		ask("frame", { took = seconds * 1000, pulse = pulse(), told = table.clone(standins.told) })
	end
end
function meter.measure(_name: string, count: number, play: (count: number) -> ())
	if process.env.STOPPED == me then
		still.stop()
	end
	ask("begin")
	measuring = true
	if parts ~= nil then
		profiler:start()
	end
	play(count * TIMES)
	profiler:stop()
	measuring = false
	local took: { [string]: number } = {}
	if parts ~= nil then
		for _, row in profiler.rows do
			took[row.name] = (took[row.name] or 0) + row.total * 1000 / (count * TIMES)
		end
	end
	ask("end", took)
end
client.start()
