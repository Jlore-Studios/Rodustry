--!strict
-- Rodustry: original file (GPL-3.0).
-- A full round of Hex PvP as a place's server has it: the API's own mode, 16 players whose clients are sent everything and say what
-- came, and the world as a round that was really played had it after some minutes (tools/hexserver/play kept them, in
-- bench/rounds). The players fly over their bases, shoot, build and send their armies on. bench/scenarios/hex5, hex15 and
-- hex30 are three of them.
local fs = require("@lune/fs")
local serde = require("@lune/serde")
local Api = require("../src/api")
local Build: any = require("../src/core/world/Build")
local EntityDeltas = require("../src/net/EntityDeltas")
local Files = require("../src/api/Files")
local GameState: any = require("../src/core/core/GameState")
local Groups: any = require("../src/core/gen/Groups")
local HexPvp: any = require("../src/core/modes/HexPvp")
local players = require("./players")
local Team: any = require("../src/core/game/Team")
local Vars: any = require("../src/core/Vars")

local round = {}

-- Ticks between two orders to an army, and how many of its units one names.
local MARCH, MOST = 600, 200
-- Ticks that a packet and the word that it came take together: 100 ms.
local ANSWER = 6
local WALLS = 10

export type Round = {
	world: Api.World,
	mode: any,
	-- What the players do in a tick, and what their clients answer.
	act: (tick: number) -> (),
	stop: () -> (),
	-- What each client was sent, in bytes, since it was last put back to 0.
	bytes: { number },
}

export type Options = {
	seed: number?,
	-- How many of the 16 bases there are, with their players and armies: the others' go before it begins.
	among: number?,
	-- Whether they have clients, which is so if nil.
	clients: boolean?,
	-- Whether they do anything, which is so if nil.
	idle: boolean?,
}

-- The numbers of the packets that a client has to say came: the first and the last of each run, as its reader gives them.
local function answers(sent: { any }): { number }
	local ranges: { number } = {}
	for _, packet in sent do
		if EntityDeltas.is(packet.data) then
			local number = buffer.readu16(packet.data, 1)
			if #ranges > 0 and (number - ranges[#ranges]) % 65536 == 1 then
				ranges[#ranges] = number
			else
				table.insert(ranges, number)
				table.insert(ranges, number)
			end
		end
	end
	return ranges
end

-- Free places for walls near a core.
local function walls(team: any, x: number, y: number): { { [string]: any } }
	local out, wall = {}, Vars.content:block("copper-wall")
	for away = 6, 18 do
		for turn = 0, 23 do
			local angle = turn / 24 * 2 * math.pi
			local wx, wy = math.round(x + math.cos(angle) * away), math.round(y + math.sin(angle) * away)
			if #out < WALLS and Build.validPlace(wall, team, wx, wy, 0) then
				table.insert(out, { block = "copper-wall", x = wx, y = wy })
			end
		end
	end
	return out
end

-- The round of bench/rounds/NAME.
function round.start(name: string, options: Options?): Round
	local given: Options = options or {}
	local kept = serde.decode("json", fs.readFile(`bench/rounds/{name}.json`))
	local save = buffer.fromstring(fs.readFile(`bench/rounds/{name}.msav`))
	local clients = given.clients ~= false
	local seed = given.seed or 1601

	-- The world keeps its mode to itself.
	local make, mode = HexPvp.new, nil :: any
	HexPvp.new = function(...: any): any
		mode = make(...)
		return mode
	end
	local world = Api.createWorld({ mode = "hexPvp", seed = seed, round = seed })
	HexPvp.new = make

	local ids: { string } = {}
	for i, entry in kept.entries do
		ids[i] = entry.id
		local names = if clients then (Api :: any).packetReader().names else nil
		assert(world:join({ id = entry.id, name = entry.id, client = clients, deltas = clients, names = names } :: any))
		if clients then
			world:packets(entry.id)
			assert(world:apply(entry.id, { type = "connectConfirm" }))
		end
	end

	-- The next round is the one that was kept: everyone is sent it as they would be a new one.
	local start = mode.start
	mode.start = function(self: any)
		Files.load(save)
		Vars.state:set(GameState.State.playing)
		local byId = {}
		for _, player in self.players do
			byId[player:uuid()] = player
		end
		self.entries, self.taken, self.strays, self.elapsed = {}, {}, {}, kept.elapsed
		for i, entry in kept.entries do
			self.entries[i] = {
				player = byId[entry.id],
				uuid = entry.id,
				name = entry.id,
				team = Team.get(entry.team),
				fell = if entry.fell >= 0 then entry.fell else nil,
				gone = if entry.fell >= 0 then true else nil,
			}
		end
		for hex, team in kept.owners do
			self.owners[hex] = Team.get(team)
		end
		self.running = true
	end
	world:startRound()
	mode.start = start
	for i = #ids, (given.among or #ids) + 1, -1 do
		local hexes: { number } = {}
		for hex, owner in mode.owners do
			if owner == mode.entries[i].team then
				table.insert(hexes, hex - 1)
			end
		end
		world:leave(ids[i])
		for _, hex in hexes do
			mode:clear(hex)
		end
		ids[i] = nil
	end
	if clients then
		for _, id in ids do
			world:packets(id)
			assert(world:apply(id, { type = "connectConfirm" }))
		end
	end

	local bots: { players.Bot } = {}
	local bytes: { number } = {}
	for i, id in ids do
		local team = mode.entries[i].team
		local core = team:core()
		-- One who is out watches from the middle.
		local x, y = mode.grid:middle(0)
		local plans = nil
		if core ~= nil and mode.entries[i].fell == nil then
			x, y = core.tile.x, core.tile.y
			plans = walls(team, x, y)
		end
		bots[i] = { id = id, x = x * 8, y = y * 8, plans = plans, shoots = plans ~= nil }
		bytes[i] = 0
	end

	local function march(i: number)
		local entry = mode.entries[i]
		local core = entry.team:core()
		if entry.fell ~= nil or core == nil then
			return
		end
		local mine: { number } = {}
		for _, unit in Groups.unit do
			if unit.team == entry.team and unit:isCommandable() and #mine < MOST then
				table.insert(mine, unit.id)
			end
		end
		-- The nearest core that isn't theirs.
		local target, best = nil :: any, math.huge
		for _, data in Vars.state.teams.active do
			if data.team ~= entry.team then
				for _, other in data.cores do
					local dst = core:dst2(other)
					if dst < best then
						target, best = other, dst
					end
				end
			end
		end
		if #mine > 0 and target ~= nil then
			world:apply(entry.uuid, {
				type = "commandUnits",
				unitIds = mine,
				posTarget = { x = target.x, y = target.y },
			})
		end
	end

	local coming: { { at: number, id: string, ranges: { number } } } = {}
	return {
		world = world,
		mode = mode,
		bytes = bytes,
		act = function(tick: number)
			if clients then
				for i, id in ids do
					local sent = world:packets(id)
					for _, packet in sent do
						bytes[i] += buffer.len(packet.data)
					end
					local ranges = answers(sent)
					if #ranges > 0 then
						table.insert(coming, { at = tick + ANSWER, id = id, ranges = ranges })
					end
				end
				while #coming > 0 and coming[1].at <= tick do
					local one = table.remove(coming, 1) :: any
					world:apply(one.id, { type = "packetsReceived", ranges = one.ranges })
				end
			end
			if given.idle then
				return
			end
			players.act(world, bots, tick)
			for i in ids do
				if (tick + i * 7) % MARCH == 1 then
					march(i)
				end
			end
		end,
		stop = function()
			world:close()
		end,
	}
end

return round
