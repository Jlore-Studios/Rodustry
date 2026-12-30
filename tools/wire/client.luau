--!strict
-- Rodustry: original file (GPL-3.0).
-- What a client does with what came (tools/wire --client): a game of its own, as a player's computer runs it, is given in each
-- frame what came in it. It says what a frame takes, reading and handling, and how many entities it read, which is the same in
-- each run. The game isn't played between the frames: only its time goes on.
--
-- What HostNet does with a snapshot is done here too, in code that has it: src/net/Intake reads it over some frames.
--
local fs = require("@lune/fs")
local loader = require("../../bench/loader")
local stats = require("../../bench/stats")

local client = {}

export type Came = { tick: number, data: buffer }

-- before is how many ticks the world is played without being counted, and interval the milliseconds between two snapshots.
function client.play(kind: string, from: string, came: { Came }, before: number, interval: number)
	local own = loader.new(kind :: any)
	local function load(path: string): any
		return own(from .. path)
	end
	-- The specs' client, from here, and all else from there.
	local gameclient = load("tests/gameclient")
	local Api, EntityIO, Time, Vars =
		load("src/api"), load("src/core/entities/EntityIO"), load("src/core/arc/util/Time"), load("src/core/Vars")
	local NetClient = load("src/core/core/NetClient")
	local host = fs.readFile(`{from}roblox/client/host/HostNet.luau`)
	local APART: { [string]: boolean } = {}
	for call in string.gmatch(string.match(host, "\nHostNet%.APART = table%.freeze%((%b{})") or "", "(%a+) = true") do
		APART[call] = true
	end
	local share = tonumber(string.match(host, "\nHostNet%.SHARE = ([%d%.]+)"))
	local EntityDeltas = load("src/net/EntityDeltas")
	local intake = if share ~= nil then load("src/net/Intake").new(os.clock) else nil
	local reads = 0
	local readSyncEntity = NetClient.readSyncEntity
	function NetClient.readSyncEntity(...: any)
		reads += 1
		readSyncEntity(...)
	end

	local reader: any
	local times: { number }, entities: { number } = {}, {}
	local worst: { [string]: number } = {}
	-- the calls that had the rest of a snapshot read at once
	local flushes: { [string]: number } = {}
	local last = came[#came].tick
	local moments: { any } = { { sent = { came[1] } } }
	local at = 2
	for tick = came[1].tick, last do
		local list: { buffer } = {}
		while at <= #came and came[at].tick <= tick do
			table.insert(list, came[at].data)
			at += 1
		end
		table.insert(moments, {
			sent = {},
			look = function()
				Time.globalTime += 1
				reads = 0
				local began = os.clock()
				local named: { [string]: number } = {}
				local function take(data: buffer, hurried: boolean?)
					local started = os.clock()
					local packet = reader:read(data, true)
					if packet == nil then
						return
					end
					if intake ~= nil and hurried == nil and not APART[packet.call] then
						if tick > before and intake:busy() then
							flushes[packet.call or "a stream"] = (flushes[packet.call or "a stream"] or 0) + 1
						end
						intake:flush(take)
					end
					EntityIO.leastSpacing, EntityIO.spacing, EntityIO.hurried =
						interval, packet.spacing, hurried == true
					Vars.net:handleClientReceived(packet)
					EntityIO.spacing, EntityIO.hurried = nil, false
					local name = packet.call or packet.kind.name
					named[name] = (named[name] or 0) + os.clock() - started
				end
				for _, data in list do
					if intake ~= nil and EntityDeltas.is(data) and EntityDeltas.ofEntities(data) then
						intake:put(data, math.floor(interval * share * 60 / 1000))
					else
						take(data)
					end
				end
				if intake ~= nil then
					intake:run(take)
				end
				if tick > before then
					table.insert(times, (os.clock() - began) * 1000)
					table.insert(entities, reads)
					for name, took in named do
						worst[name] = math.max(worst[name] or 0, took * 1000)
					end
				end
			end,
		})
	end
	gameclient.play(moments, function() end, function(data: buffer): any
		if reader == nil then
			reader = Api.packetReader()
		end
		return reader:read(data)
	end)

	local all, count = 0, 0
	for i, took in times do
		all += took
		count += entities[i]
	end
	print(
		string.format(
			"the client, %s: %.3f ms a frame, %.2f in 1 of 100, %.2f at most; %.0f entities a second, %d at most in a frame",
			kind,
			all / #times,
			stats.percentile(times, 0.99),
			math.max(table.unpack(times)),
			count / #times * 60,
			math.max(table.unpack(entities))
		)
	)
	local names = {}
	for name in worst do
		table.insert(names, name)
	end
	table.sort(names, function(a, b)
		return worst[a] > worst[b]
	end)
	for i = 1, math.min(6, #names) do
		print(string.format("  %-32s %8.2f ms at most in a frame", names[i], worst[names[i]]))
	end
	for call, times in flushes do
		print(string.format("  %-32s %8d times had the rest of a snapshot read", call, times))
	end
end

return client
