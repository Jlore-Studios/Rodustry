--!strict
-- Rodustry: original file (GPL-3.0).
-- What clients cost a server: the scenarios' own players have none. Some join a world late, as people do, and stay to be
-- sent its snapshots. Gives how long the server stands still for each and what goes over the wire.
local Profiler = require("./Profiler")

local clients = {}

-- How many join, and the ticks they are watched for, after a second in which they get what they missed.
clients.COUNT = 4
clients.SETTLE, clients.TICKS = 60, 300

export type Sent = { name: string, bytes: number, packets: number }
export type Result = {
	-- ms that each join() took, and the bytes that its client was sent in answer
	joins: { number },
	world: number,
	-- what one client was sent in TICKS, by call, the most bytes first
	sent: { Sent },
	bytes: number,
	-- ms a tick in NetServer.sync, for all the clients, if a profiler watches NetServer
	sync: number,
}

local function drain(world: any, id: string): number
	local bytes = 0
	for _, packet in world:packets(id) do
		bytes += buffer.len(packet.data)
	end
	return bytes
end

-- One more client in the world, and how long join() took, in ms.
function clients.join(world: any, id: string): number
	local first = world:players()[1]
	local team = first and first.team
	local started = os.clock()
	local ok, why = world:join({ id = id, name = id, team = team, client = true })
	local took = (os.clock() - started) * 1000
	assert(ok, why)
	return took
end

-- Plays on from tick `at`, which `act` gets as the scenario's does.
function clients.measure(
	world: any,
	readPacket: (data: buffer) -> any,
	act: (world: any, tick: number) -> (),
	at: number,
	profiler: Profiler.Profiler?
): Result
	local result: Result = { joins = {}, world = 0, sent = {}, bytes = 0, sync = 0 }
	local ids: { string } = {}
	for i = 1, clients.COUNT do
		local id = `client {i}`
		ids[i] = id
		result.joins[i] = clients.join(world, id)
		act(world, at)
		world:step()
		at += 1
		result.world = drain(world, id)
		assert(world:apply(id, { type = "connectConfirm" }))
	end
	local byName: { [string]: Sent } = {}
	for tick = 1, clients.SETTLE + clients.TICKS do
		if profiler ~= nil and tick == clients.SETTLE + 1 then
			profiler:start()
		end
		act(world, at)
		world:step()
		at += 1
		for i, id in ids do
			if i > 1 or tick <= clients.SETTLE then
				drain(world, id)
				continue
			end
			for _, packet in world:packets(id) do
				local read = readPacket(packet.data)
				local name = read.call or read.kind.name
				local sent = byName[name]
				if sent == nil then
					sent = { name = name, bytes = 0, packets = 0 }
					byName[name] = sent
					table.insert(result.sent, sent)
				end
				sent.bytes += buffer.len(packet.data)
				sent.packets += 1
				result.bytes += buffer.len(packet.data)
			end
		end
	end
	if profiler ~= nil then
		profiler:stop()
		for _, one in profiler.rows do
			if one.name == "NetServer.sync" then
				result.sync = one.total * 1000 / clients.TICKS
			end
		end
	end
	table.sort(result.sent, function(a, b)
		return if a.bytes == b.bytes then a.name < b.name else a.bytes > b.bytes
	end)
	return result
end

return clients
