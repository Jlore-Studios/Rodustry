--!strict
-- Rodustry: original file (GPL-3.0).
-- Hex PvP (docs/PLAN.md, M13). The map is a grid of hexes, each with a core, generated anew each round. A player who joins
-- gets a random free hex and a team of their own, or spectates if none is free. Whoever destroys a hex's core has the
-- hex. The round ends on its timer, or when one player is left, with everyone's place.
--
-- The host makes one HexPvp for its Logic and calls start, join and leave. The rest follows the game's own updates. Of a
-- player it uses name, uuid(), setTeam(team) and clearUnit(). The core then gives the player a unit as in any game.
--
-- What the plan leaves open, and what this does:
--   - A free hex has a core too. It belongs to a team that no player gets (HexConfig.neutralTeam), so a player may take
--     one by destroying it, as they would another player's.
--   - A player builds only in their own hexes: Rules.polygonCoreProtection gives a tile to the nearest core.
--   - The hex goes to the last enemy to damage its core, or is free again if they are out. What its last owner built there
--     turns derelict. Upstream's coreCapture rule isn't used: with it, turrets and units also fire at derelict blocks.
--   - A player who leaves is out, and their hexes are free. Coming back in the same round, they spectate.
--   - A team is used once a round: what upstream does to a dead team goes on for some seconds after it falls.
--   - The timer starts when the first player joins, and "one player is left" needs two to have played.
local Events = require("../arc/Events")
local EventType = require("../game/EventType")
local Gamemode = require("../game/Gamemode")
local HexConfig = require("./HexConfig")
local HexGenerator = require("./HexGenerator")
local HexGrid = require("./HexGrid")
local Mathf = require("../arc/math/Mathf")
local ModeEvents = require("./ModeEvents")
local ModeRules = require("./ModeRules")
local Rand = require("../arc/math/Rand")
local Seq = require("../arc/struct/Seq")
local Team = require("../game/Team")
local Time = require("../arc/util/Time")

-- Num.f32, which the compiler inlines only from its own module.
local function f32(x: number): number
	return vector.create(x, 0, 0).x
end

local HexPvp = {}
HexPvp.__index = HexPvp

HexPvp.name = "hexPvp"

-- How long the units of a player who is out last at most, in ticks (TeamData.destroyToDerelict).
local FALLING = 5 * 60

-- One player's part in the round.
type Entry = {
	player: any,
	uuid: string,
	name: string,
	team: any,
	-- When they were out, in ticks of the round, or nil.
	fell: number?,
	-- Whether the last of their units is gone.
	gone: boolean?,
}

-- A player's place at the end: 1 is best, and players who did as well share one. hexes is what they held then, and
-- fell when they were out, or nil.
export type Placement = { uuid: string, name: string, team: number, place: number, hexes: number, fell: number? }

type Fields = {
	config: HexConfig.HexConfig,
	grid: HexGrid.HexGrid,
	logic: any,
	-- Whether a round is on.
	running: boolean,
	-- The round's ticks so far.
	elapsed: number,
	rand: Rand.Rand,
	-- Everyone connected, in the order they came.
	players: { any },
	-- Everyone who has played this round, in the order they joined it.
	entries: { Entry },
	-- Each hex's team, from 1, and who destroyed the core of one that has none now.
	owners: { any },
	taken: { [number]: any },
	-- What was built in another's hex since the last update.
	strays: { any },
	drop: () -> (),
}

export type HexPvp = typeof(setmetatable({} :: Fields, HexPvp))

-- Required on first use: these modules' own requires reach Vars, which the headless tools load after this one.
local function vars(): any
	return (require :: any)("../Vars")
end

local function isCore(build: any): boolean
	local CoreBlock = (require :: any)("../world/blocks/storage/CoreBlock")
	return build ~= nil and (require :: any)("../entities/Building").instanceOf(build, CoreBlock.CoreBuild)
end

local function isSite(build: any): boolean
	return ((require :: any)("../world/blocks/ConstructBlock")).instanceOf(build.block)
end

function HexPvp.new(logic: any, config: HexConfig.HexConfig?): HexPvp
	local used = config or HexConfig.with()
	local self: HexPvp
	self = setmetatable(
		{
			config = used,
			grid = HexGrid.new(used),
			logic = logic,
			running = false,
			elapsed = 0,
			rand = Rand.new(0),
			players = {},
			entries = {},
			owners = {},
			taken = {},
			strays = {},
			drop = Events.collect(function()
				Events.on(EventType.BlockDestroyEvent, function(e: any)
					self:coreDestroyed(e.tile.build)
				end)
				Events.on(EventType.BlockBuildEndEvent, function(e: any)
					self:built(e)
				end)
				Events.run(EventType.Trigger.afterGameUpdate, function()
					self:update()
				end)
			end),
		} :: Fields,
		HexPvp
	)
	return self
end

-- Takes the mode off the game. The world stays as it is.
function HexPvp.stop(self: HexPvp)
	self.running = false
	self.drop()
end

function HexPvp.neutral(self: HexPvp): any
	return Team.get(self.config.neutralTeam)
end

-- The rules of a round.
function HexPvp.applyRules(self: HexPvp, rules: any)
	ModeRules.apply(rules, self.config.planet, self.config.loadout)
	Gamemode.pvp:apply(rules)
	rules.modeName = "Hex PvP"
	rules.waves = false
	rules.waveTimer = false
	rules.polygonCoreProtection = true
	-- The mode says what becomes of a team without a core.
	rules.cleanupDeadTeams = false
	rules.coreDestroyClear = false
	rules.coreCapture = false
end

-- Starts a round on a new map, with everyone who is connected. A seed makes the same map and the same draws; without
-- one, the game's own Rand gives it.
function HexPvp.start(self: HexPvp, seed: number?)
	local Vars = vars()
	local from = seed or Mathf.rand:nextInt()
	self.rand = Rand.new(from)
	self.elapsed = 0
	self.entries = {}
	self.taken = {}
	self.strays = {}
	self.running = false

	self.logic:reset()
	self:applyRules(Vars.state.rules)
	local content, grid = Vars.content, self.grid
	Vars.world:loadGenerator(grid.size, grid.size, function(tiles: any)
		HexGenerator.generate(tiles, self.config, grid, self.rand, function(name: string): any
			return assert(content:block(name), name)
		end)
		for hex = 0, grid.count - 1 do
			tiles:get(grid:middle(hex)):setBlock(content:block(self.config.core), self:neutral())
		end
	end)
	for hex = 0, grid.count - 1 do
		self.owners[hex + 1] = self:neutral()
	end
	self.logic:play()
	self.running = true
	Events.fire(ModeEvents.RoundStartEvent.new(HexPvp.name, from))

	for _, player in self.players do
		self:admit(player)
	end
end

-- The team holding a hex.
function HexPvp.owner(self: HexPvp, hex: number): any
	return self.owners[hex + 1]
end

-- How many hexes a team holds.
function HexPvp.hexes(self: HexPvp, team: any): number
	local held = 0
	for _, owner in self.owners do
		if owner == team then
			held += 1
		end
	end
	return held
end

function HexPvp.entryOf(self: HexPvp, uuid: string): Entry?
	for _, entry in self.entries do
		if entry.uuid == uuid then
			return entry
		end
	end
	return nil
end

-- Whether a team is that of a player who is still in.
function HexPvp.playing(self: HexPvp, team: any): boolean
	for _, entry in self.entries do
		if entry.team == team then
			return entry.fell == nil
		end
	end
	return false
end

-- A player's team now: their own while they are in, and derelict otherwise.
function HexPvp.teamOf(self: HexPvp, player: any): any
	local entry = self:entryOf(player:uuid())
	return if entry ~= nil and entry.player == player and entry.fell == nil then entry.team else Team.derelict
end

-- A player connects. Returns their team: one of their own with a hex, or derelict, which spectates.
function HexPvp.join(self: HexPvp, player: any): any
	if table.find(self.players, player) ~= nil then
		error("HexPvp.join: the player is already here", 2)
	end
	table.insert(self.players, player)
	return self:admit(player)
end

-- A random team that no one has had this round, or nil.
function HexPvp.freeTeam(self: HexPvp): any?
	local free = {}
	for id = self.config.firstTeam, #Team.all - 1 do
		local team = Team.get(id)
		local used = false
		for _, entry in self.entries do
			used = used or entry.team == team
		end
		if not used then
			table.insert(free, team)
		end
	end
	return if #free == 0 then nil else free[self.rand:randomInt(#free - 1) + 1]
end

-- Gives a player a place in the round, if there is one for them.
function HexPvp.admit(self: HexPvp, player: any): any
	local free = {}
	if self.running and self:entryOf(player:uuid()) == nil then
		for i, owner in self.owners do
			if owner == self:neutral() and self.taken[i - 1] == nil then
				table.insert(free, i - 1)
			end
		end
	end
	local team = if #free == 0 then nil else self:freeTeam()
	player:clearUnit()
	if team == nil then
		player:setTeam(Team.derelict)
		return Team.derelict
	end

	local hex = free[self.rand:randomInt(#free - 1) + 1]
	table.insert(self.entries, { player = player, uuid = player:uuid(), name = player.name, team = team })
	self:clear(hex)
	local core = self:placeCore(hex, team)
	for _, stack in vars().state.rules.loadout do
		core.items:add(stack.item, math.min(stack.amount, core.storageCapacity))
	end
	self:setOwner(hex, team)
	player:setTeam(team)
	return team
end

-- A player disconnects, which puts them out of the round.
function HexPvp.leave(self: HexPvp, player: any)
	local index = table.find(self.players, player)
	if index == nil then
		return
	end
	table.remove(self.players, index)
	local entry = self:entryOf(player:uuid())
	if self.running and entry ~= nil and entry.fell == nil then
		local held = self:hexes(entry.team)
		self:eliminate(entry, held)
		for i, owner in table.clone(self.owners) do
			-- One whose core has just been destroyed is its destroyer's, at the next update.
			if owner == entry.team and self.taken[i - 1] == nil then
				self:placeCore(i - 1, self:neutral())
				self:setOwner(i - 1, self:neutral())
			end
		end
		entry.team:data():destroyToDerelict()
		self:checkEnd()
	end
end

-- Puts a core in a hex, in place of any it has.
function HexPvp.placeCore(self: HexPvp, hex: number, team: any): any
	local Vars = vars()
	local tile = Vars.world:tile(self.grid:middle(hex))
	tile:setNet(Vars.content:block(self.config.core), team, 0)
	return tile.build
end

-- Clears what earlier owners left in a free hex, all but its core. It looks only as far as a hex reaches, row by row as
-- the world has its tiles.
function HexPvp.clear(self: HexPvp, hex: number)
	local world, reach = vars().world, self.grid.reach
	local cx, cy = self.grid:middle(hex)
	for y = cy - reach, cy + reach do
		for x = cx - reach, cx + reach do
			local tile = world:tile(x, y)
			local build = if tile ~= nil then tile.build else nil
			if build ~= nil and build.tile == tile and build.team == Team.derelict and self:hexOf(build) == hex then
				tile:removeNet()
			end
		end
	end
end

function HexPvp.hexOf(self: HexPvp, build: any): number
	return self.grid:hexAt(build.tile.x, build.tile.y)
end

-- Where every core stands and whose it is, for mayStand. Good until one comes or goes.
type Cores = { xs: { number }, ys: { number }, teams: { any } }

local function coresNow(): Cores
	local cores: Cores = { xs = {}, ys = {}, teams = {} }
	for _, data in vars().state.teams.active do
		for _, core in data.cores do
			table.insert(cores.xs, core.x)
			table.insert(cores.ys, core.y)
			table.insert(cores.teams, data.team)
		end
	end
	return cores
end

-- Whether a building stands where its team may build (Rules.polygonCoreProtection in Build.validPlace): no core is nearer
-- than one of its own. Between two that are as near, either team may. A team that loses a hex has this asked of
-- everything that it has.
function HexPvp.mayStand(_self: HexPvp, build: any, cores: Cores?): boolean
	local all: Cores = cores or coresNow()
	local x, y, team, ys, teams = build.x, build.y, build.team, all.ys, all.teams
	local own, other = math.huge, math.huge
	for i, cx in all.xs do
		-- core:dst2(build)
		local dx, dy = f32(cx - x), f32(ys[i] - y)
		local dst = f32(f32(dx * dx) + f32(dy * dy))
		if teams[i] == team then
			own = math.min(own, dst)
		else
			other = math.min(other, dst)
		end
	end
	return own <= other
end

-- A block is done. Anyone may take down what is no one's, wherever it stands, and could then have it built up again as
-- their own.
function HexPvp.built(self: HexPvp, e: any)
	local build = e.tile.build
	if self.running and not e.breaking and build ~= nil and not isCore(build) and not self:mayStand(build) then
		-- Not yet: clients are told of the block only after this event.
		table.insert(self.strays, build)
	end
end

-- Notes who takes the hex of a core as it is destroyed. The next update, later in the same frame, gives it to them.
function HexPvp.coreDestroyed(self: HexPvp, build: any)
	if not self.running or not isCore(build) then
		return
	end
	local hex = self:hexOf(build)
	if hex ~= -1 then
		self.taken[hex] = build.lastDamage
	end
end

function HexPvp.setOwner(self: HexPvp, hex: number, team: any)
	local former = self.owners[hex + 1]
	if former == team then
		return
	end
	self.owners[hex + 1] = team

	-- What the former owner built there is no one's now, and what they were building there goes: a site without an owner is
	-- anyone's to finish, and would be a building of theirs.
	local data = former:data()
	local builds = Seq.new()
	if data.buildingTree ~= nil then
		data.buildingTree:getObjects(builds)
	end
	-- None of what goes below is a core.
	local cores = coresNow()
	for _, build in builds do
		if build.block.privileged or isCore(build) or self:mayStand(build, cores) then
			continue
		elseif isSite(build) then
			build.tile:removeNet()
		else
			data:scheduleDerelict(build)
		end
	end
	data:finishScheduleDerelict()

	Events.fire(ModeEvents.HexCaptureEvent.new(hex, former, team))
end

-- Puts a player out of the round. What is left of their team falls.
function HexPvp.eliminate(self: HexPvp, entry: Entry, hexes: number)
	entry.fell = self.elapsed
	entry.player:clearUnit()
	entry.player:setTeam(Team.derelict)
	Events.fire(ModeEvents.PlayerEliminatedEvent.new(entry.player, entry.team, hexes))
end

-- After each update of the game: the hexes that fell, the players out for it, and the timer.
function HexPvp.update(self: HexPvp)
	if not self.running then
		return
	end

	for _, build in self.strays do
		if build:isAdded() then
			build.tile:removeNet()
		end
	end
	table.clear(self.strays)

	-- Every hex first: a player whose last core falls in the frame they take another's is still in.
	for hex = 0, self.grid.count - 1 do
		local by = self.taken[hex]
		if by ~= nil then
			self.taken[hex] = nil
			local to = if self:playing(by) then by else self:neutral()
			local core = self:placeCore(hex, to)
			core.iframes = core.block.captureInvicibility
			self:setOwner(hex, to)
		end
	end

	for _, entry in self.entries do
		if entry.fell == nil and self:hexes(entry.team) == 0 then
			self:eliminate(entry, 0)
			entry.team:data():destroyToDerelict()
		end
	end

	-- A team's units fall within five seconds, all that it had counted. One that came in the frame its player was out isn't
	-- among them.
	for _, entry in self.entries do
		if entry.fell ~= nil and not entry.gone and self.elapsed - entry.fell > FALLING then
			entry.gone = true
			for _, unit in ((require :: any)("../gen/Groups")).unit do
				if unit.team == entry.team then
					unit:kill()
				end
			end
		end
	end

	if #self.entries > 0 then
		self.elapsed += Time.delta
	end
	self:checkEnd()
end

function HexPvp.checkEnd(self: HexPvp)
	local left = 0
	for _, entry in self.entries do
		if entry.fell == nil then
			left += 1
		end
	end
	if #self.entries >= 2 and left == 1 then
		self:finish("lastPlayer")
	elseif #self.entries >= 1 and left == 0 then
		self:finish("empty")
	elseif self.elapsed >= self.config.roundTicks then
		self:finish("timer")
	end
end

-- Everyone's place so far: those still in by the hexes they hold, then those out, the last to fall first.
function HexPvp.placements(self: HexPvp): { Placement }
	local rows: { Placement } = {}
	local joined: { [Placement]: number } = {}
	for i, entry in self.entries do
		local row: Placement = {
			uuid = entry.uuid,
			name = entry.name,
			team = entry.team.id,
			place = 0,
			hexes = if entry.fell == nil then self:hexes(entry.team) else 0,
			fell = entry.fell,
		}
		rows[i] = row
		joined[row] = i
	end

	-- Whether a did better than b.
	local function better(a: Placement, b: Placement): boolean
		if a.fell == nil and b.fell == nil then
			return a.hexes > b.hexes
		elseif a.fell == nil or b.fell == nil then
			return a.fell == nil
		end
		return (a.fell :: number) > (b.fell :: number)
	end
	table.sort(rows, function(a, b)
		if better(a, b) then
			return true
		end
		return not better(b, a) and joined[a] < joined[b]
	end)
	for i, row in rows do
		row.place = if i > 1 and not better(rows[i - 1], row) then rows[i - 1].place else i
	end
	for _, row in rows do
		table.freeze(row)
	end
	return table.freeze(rows)
end

function HexPvp.finish(self: HexPvp, reason: string)
	self.running = false
	Events.fire(ModeEvents.RoundEndEvent.new(HexPvp.name, reason, self.elapsed, self:placements()))
end

return HexPvp
