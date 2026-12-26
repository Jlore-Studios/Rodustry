--!strict
-- Rodustry: original file (GPL-3.0).
-- Hours of play: a place's server and its players' clients, each the port in a set of modules of its own (bench/loader.luau), in
-- one process, with players who do something at random from a seed (acts.luau). Every so often all of them pause, and once the
-- snapshots have come, each client has to have the world that the server has (look.luau).
--
--   local soak = Soak.new({ mode = "survival", players = 2, seed = 1 })
--   soak:run(3600)       ticks
--   soak:hold()          the players pause, and the clients are held to the server
--   soak.problems        what went wrong, by its text: how often, and the first time
--   soak:close()
local Check = require("../bases/check")
local Fresh = require("./fresh")
local loader = require("../../bench/loader")
local asking = require("./owner")
local place = require("./place")
local Rand = require("../../src/core/arc/math/Rand") :: any

local Soak = {}
Soak.__index = Soak

export type Options = {
	mode: string?,
	maps: string?,
	players: number?,
	seed: number?,
	-- Ticks in an update: 1 to 4, or 0 for updates that come late, each by chance.
	length: number?,
	-- Whether the clients' frames are of any length, as a player's machine has them, and not of whole ticks.
	uneven: boolean?,
	loss: number?,
	delay: number?,
	rules: { [string]: any }?,
	config: { [string]: any }?,
	sector: any,
	planets: { string }?,
	-- What the cores are filled up to every ten seconds, so that there is something to build with; 0 for nothing.
	fill: number?,
	-- How many buildings of any kind the server puts down near each player's core every ten seconds, with sources among
	-- them, so that what players seldom build runs too; 0 for none. Of those that it did, 400 are left standing at most.
	plots: number?,
	-- Whether units of any kind come, up to the largest, with any status, and not only small ones.
	zoo: boolean?,
	-- How many units there may be before no more come by themselves.
	units: number?,
	-- Every how many ticks the owner's scripts do something (place.luau); 0 for never.
	place: number?,
	-- Whether every update that a resting building is spared is held to what is made up for it, all the time and not only
	-- while the players pause (rests). It takes longer.
	watch: boolean?,
	-- From how many teams on the server's looks go by lists and squares, while each short way is held to the long one (fresh.luau); 0 for not.
	fresh: number?,
	-- From how many entities on the server doesn't tell of units that go on as they went (src/net/Steady); 0 for never.
	steady: number?,
	-- In how many parts it writes each snapshot (Connections.PARTS), however few entities there are; 1 for whole.
	parts: number?,
	-- Every how many ticks a campaign's owner asks for something besides (owner.luau); 0 for never.
	owner: number?,
	-- Every how many ticks somebody leaves, or comes back.
	turnover: number?,
	as: string?,
	-- What a player has for a screen, by their number: what tools/mirror/sight.luau is told, or nil for none.
	sight: ((number) -> { [string]: any }?)?,
	-- What the loader keeps apart for each: given where the caller has made some already.
	loads: { (path: string) -> any }?,
}

type Problem = { count: number, tick: number, text: string }

type Seat = {
	name: string,
	id: number,
	machine: any,
	client: any,
	acts: any,
	look: () -> any,
	sight: any?,
	-- When they come back, if they are away.
	back: number?,
	-- Since when they have been on their way into a world.
	waits: number?,
	-- What their machine keeps: as they had it last, and whether the server has given it to this machine.
	files: { [string]: buffer },
	has: boolean,
	-- The place or an admin has just sent them out of the world: when, and how long they stay away.
	sent: { at: number, away: number }?,
}

export type Soak = any

local UNITS = {
	"dagger",
	"mace",
	"nova",
	"pulsar",
	"crawler",
	"atrax",
	"flare",
	"horizon",
	"zenith",
	"mono",
	"poly",
	"mega",
	"risso",
	"retusa",
	"fortress",
	"quad",
	"stell",
	"merui",
	"elude",
}
-- Those that come against the players: a round is to last for some minutes.
local ENEMIES = { "dagger", "nova", "crawler", "flare", "horizon", "mono", "risso", "retusa", "poly" }
local NAMES = { "ana", "ben", "cleo", "dan" }
-- How long the clients have to have the server's world once nobody does anything: a block snapshot comes every six seconds.
local SETTLE = 60 * 14
-- A round has to follow within so many ticks of its end, and a player has to be in it as soon.
local PATIENCE = 60 * 40

-- Starts a server, in a set of modules of its own.
function Soak.serve(self: Soak, load: (string) -> any, stores: any)
	local options = self.options
	self.load = load
	self.servers += 1
	self.server = load("tools/soak/server").start({
		mode = options.mode or "survival",
		maps = options.maps,
		seed = options.seed or 1,
		rules = options.rules,
		config = options.config,
		sector = options.sector,
		planets = options.planets,
		loss = options.loss or 0,
		delay = options.delay or 0,
		stores = stores,
		number = self.servers,
	})
	self.look = load("tools/soak/look")
	self.EntityGroup = load("src/core/entities/EntityGroup")
	self.overAt = nil
	self:watch("the server", load)
	if (self.options.steady or 0) > 0 then
		load("src/net/Steady").FROM = self.options.steady
	end
	if (self.options.parts or 1) > 1 then
		local Connections = load("src/api/Connections")
		Connections.PARTS, Connections.PARTS_FROM = self.options.parts, 1
	end
end

-- With the option of that name: from here on the buildings of that side are held to their updates.
function Soak.watch(self: Soak, whose: string, load: (string) -> any)
	if self.options.watch then
		self:watched(whose)
		self.checks[whose] = Check(load)
	end
	if (self.options.fresh or 0) > 0 then
		self:refreshed(whose)
		self.fresh[whose] = Fresh(load, self.options.fresh)
	end
end

-- What fresh.luau found on that side.
function Soak.refreshed(self: Soak, whose: string)
	local fresh = self.fresh[whose]
	if fresh == nil then
		return
	end
	fresh:stop()
	self.fresh[whose] = nil
	for name, wrong in fresh.wrong do
		self:problem(`{name} is otherwise on {whose} if it is asked anew, {wrong.count} times: {wrong.first}`)
	end
	for name, count in fresh.checked do
		self.asked[name] = (self.asked[name] or 0) + count
	end
end

-- What was found of that side.
function Soak.watched(self: Soak, whose: string)
	local check = self.checks[whose]
	if check ~= nil then
		check:stop()
		self.checks[whose] = nil
		self:found(whose, check)
	end
end

function Soak.found(self: Soak, whose: string, check: any)
	for name, wrong in check.wrong do
		self:problem(`a building that rests on {whose}, {name}, {wrong.count} times: {wrong.first}`)
	end
	for name, count in check.checked do
		self.spared[name] = (self.spared[name] or 0) + count
	end
end

function Soak.new(options: Options): Soak
	local as: any = options.as or "native"
	local loads = table.clone(options.loads or {})
	local function load(i: number): (string) -> any
		loads[i] = loads[i] or loader.new(as)
		return loads[i]
	end
	local seed = options.seed or 1
	local self: any = setmetatable({
		options = options,
		problems = {} :: { [string]: Problem },
		order = {} :: { string },
		ticks = 0,
		rounds = 0,
		seats = {} :: { Seat },
		took = 0,
		clientsTook = 0,
		updates = 0,
		overAt = nil,
		heardOf = {},
		servers = 0,
		-- What the place has done, and how often.
		placed = {},
		-- The checks of what rests, by whose it is, and how many updates were held, by block.
		checks = {},
		spared = {},
		-- The same of fresh.luau, by what was asked.
		fresh = {},
		-- What enemies were given beside turrets last.
		provoked = {},
		asked = {},
	}, Soak)
	self.rand = Rand.new(seed)
	self:serve(load(1), nil)
	self.unitNames = UNITS
	if options.mode == "campaign" then
		-- What takes a campaign hours to come by, but for some, which are left to research.
		for _, block in self.server.Vars.content:blocks() do
			if block.techNode ~= nil and self:part(4) ~= 0 then
				block:unlock()
			end
		end
	end
	for i = 1, options.players or 1 do
		local own = load(i + 1)
		local parts = own("tools/soak/player")
		local seat: any = { name = NAMES[i], id = 100 + i, look = parts.look, load = own, files = {}, has = false }
		-- What goes over the wire is the machine's, which is another one each time they come.
		local link: any = {}
		for _, name in { "enter", "leave", "send", "about", "interval", "making", "held" } do
			link[name] = function(_link: any, ...: any): any
				return if seat.machine ~= nil then seat.machine.link[name](seat.machine.link, ...) else nil
			end
		end
		local options_ = if options.sight ~= nil then options.sight(i) else nil
		if options_ ~= nil then
			seat.sight = own("tools/mirror/sight")
		end
		seat.client = parts.client.new(
			NAMES[i],
			seed * 10 + i,
			link,
			if options_ ~= nil then { module = seat.sight, options = options_ } else nil
		)
		seat.acts = parts.acts.new(seed * 100 + i)
		self.seats[i] = seat
		self:watch(seat.name, own)
		self:come(seat)
	end
	return self
end

function Soak.problem(self: Soak, text: string)
	-- The same fault says other numbers each time.
	local key = string.gsub(string.sub(text, 1, 300), "%d+", "#")
	for _, name in NAMES do
		key = string.gsub(key, `^{name}`, "")
	end
	local known = self.problems[key]
	if known ~= nil then
		known.count += 1
		return
	end
	self.problems[key] = { count = 1, tick = self.ticks, text = text }
	table.insert(self.order, key)
end

function Soak.did(self: Soak, what: string)
	self.placed[what] = (self.placed[what] or 0) + 1
end

-- Whether the server keeps a player out, as after a vote. It lets them in again: an hour is too long for those that play here.
local function votedOut(self: Soak, name: string): boolean
	local now = self.load("src/core/arc/util/Time").millis()
	local admins, out = self.server.Vars.netServer.admins, false
	for _, info in admins:findByName(name) do
		if info.lastKicked > now then
			info.lastKicked = 0
			out = true
		end
	end
	if out then
		admins.kickedIPs:clear()
	end
	return out
end

function Soak.part(self: Soak, most: number): number
	return self.rand:randomInt(most - 1)
end

function Soak.come(self: Soak, seat: Seat)
	seat.back = nil
	if seat.machine == nil then
		local machine = self.server.machine(seat.name, seat.id)
		seat.machine, seat.has = machine, false
		self.server.files(machine, function(files: { [string]: buffer }, saving: boolean)
			if seat.machine ~= machine then
				return
			elseif not saving then
				self:problem(`{seat.name}'s files aren't kept`)
				return
			end
			for _, sides in { { files, seat.files }, { seat.files, files } } do
				for name, bytes in sides[1] do
					local other = sides[2][name]
					if other == nil or buffer.tostring(other) ~= buffer.tostring(bytes) then
						self:problem(`{seat.name}'s files aren't what they were: {name}`)
					end
				end
			end
			seat.has = true
		end)
	end
	seat.waits = self.ticks
	seat.client.enter()
end

-- how: "menu" to the main menu, else out of the place.
function Soak.go(self: Soak, seat: Seat, how: string, ticks: number)
	seat.client.leave()
	if how ~= "menu" then
		self.server.gone(seat.machine)
		seat.machine = nil
	end
	seat.back = self.ticks + ticks
end

local function hear(self: Soak)
	for _, event in self.server.heard() do
		self.heardOf[event.type] = (self.heardOf[event.type] or 0) + 1
		if event.type == "world" or event.type == "sectorStarted" then
			self.rounds += 1
			self.overAt = nil
			for _, seat in self.seats do
				-- Who is away waits for none.
				seat.waits = if seat.back == nil then self.ticks else nil
			end
		elseif event.type == "roundOver" or event.type == "hexRoundOver" or event.type == "towerRoundOver" then
			self.overAt = self.ticks
		elseif event.type == "failed" then
			self:problem(`the game stands still: {event.problem}`)
		end
	end
end

function Soak.collect(self: Soak, from: { string })
	for _, text in from do
		self:problem(text)
	end
	table.clear(from)
end

local function fill(self: Soak)
	local Vars, most = self.server.Vars, self.options.fill or 2000
	if most == 0 then
		return
	end
	for _, player in self.server.Groups.player do
		local core = player.team:core()
		if core ~= nil then
			for _, item in Vars.content:items() do
				local least = math.min(most, core:getMaximumAccepted(item))
				if core.items:get(item) < least then
					core.items:set(item, least)
				end
			end
		end
	end
end

-- What a soak has happen in the world besides, for something to go on in it: units come for the players and against them.
local function happen(self: Soak)
	local Vars = self.server.Vars
	local alive = self.server.Groups.unit:size()
	local Units = self.unitNames
	-- One of any kind, but for those that a building makes for itself.
	local function any(): any
		local all = Vars.content:units()
		for _ = 1, 20 do
			local kind = all:get(self:part(all.size))
			if not kind.internal and not kind:isHidden() then
				return kind
			end
		end
		return Vars.content:unit("dagger")
	end
	local function come(kind: any, team: any, x: number, y: number)
		if self.options.zoo and self:part(4) ~= 0 then
			kind = any()
		end
		local unit = kind:spawn(team, x, y)
		if self.options.zoo and self:part(3) == 0 then
			local effects = Vars.content:statusEffects()
			unit:apply(effects:get(self:part(effects.size)), 60 + self:part(1200))
		end
	end
	for _, seat in self.seats do
		if alive > (self.options.units or 40) or not seat.client.playing() then
			continue
		end
		local player: any = nil
		for _, one in self.server.Groups.player do
			if one.name == seat.name then
				player = one
			end
		end
		local core = if player ~= nil then player.team:core() else nil
		if core == nil then
			continue
		end
		local enemy = if Vars.state.rules.waveTeam == player.team then nil else Vars.state.rules.waveTeam
		if self:part(3) == 0 and enemy ~= nil then
			local angle = self:part(628) / 100
			local kind = Vars.content:unit(ENEMIES[1 + self:part(#ENEMIES)])
			come(kind, enemy, core.x + math.cos(angle) * 300, core.y + math.sin(angle) * 300)
		else
			local kind = Vars.content:unit(Units[1 + self:part(#Units)])
			come(kind, player.team, core.x + self:part(80) - 40, core.y + self:part(80) - 40)
		end
	end
end

local SOURCES = { "item-source", "liquid-source", "power-source", "heat-source", "payload-source" }

-- The server puts down buildings of every kind (the option `plots`), next to what is there, and takes some away.
local function plot(self: Soak)
	local most = self.options.plots or 0
	if most == 0 then
		return
	end
	local Vars = self.server.Vars
	local Build, Blocks = self.load("src/core/world/Build"), self.load("src/core/content/Blocks")
	if self.kinds == nil or self.kindsOf ~= Vars.content then
		self.kinds, self.kindsOf = {}, Vars.content
		for _, block in Vars.content:blocks() do
			if block:isPlaceable() and block:hasBuilding() and block.size <= 5 then
				table.insert(self.kinds, block)
			end
		end
	end
	for _, player in self.server.Groups.player do
		local core = player.team:core()
		if core == nil then
			continue
		end
		local all = player.team:data().buildings
		for _ = 1, most do
			local at = if self:part(4) == 0 then core else all:get(self:part(all.size))
			local block = if self:part(5) == 0
				then Vars.content:block(SOURCES[1 + self:part(#SOURCES)])
				else self.kinds[1 + self:part(#self.kinds)]
			local reach = (at.block.size + block.size) // 2 + 1
			for _ = 1, 8 do
				local x = at.tile.x + self:part(2 * reach + 1) - reach
				local y = at.tile.y + self:part(2 * reach + 1) - reach
				local rotation = self:part(4)
				if Build.validPlace(block, player.team, x, y, rotation, false) then
					local tile = Vars.world:tile(x, y)
					tile:setNet(block, player.team, rotation)
					local config = nil
					if block.name == "item-source" then
						config = Vars.content:items():get(self:part(Vars.content:items().size))
					elseif block.name == "liquid-source" then
						config = Vars.content:liquids():get(self:part(Vars.content:liquids().size))
					elseif block.name == "payload-source" then
						config = Vars.content:unit(UNITS[1 + self:part(#UNITS)])
					end
					if config ~= nil and tile.build ~= nil then
						tile.build:configureAny(config)
					end
					break
				end
			end
		end
		while all.size > 400 do
			local one = all:get(self:part(all.size))
			if one ~= core then
				one.tile:setNet(Blocks.air)
			end
		end
	end
end

local CHEAP = { "copper-wall", "duo", "router", "battery", "conveyor" }

-- With `fresh`: beside some turrets a building of an enemy comes, and is gone again after some seconds, near and far, so that what
-- turrets keep has to end. Any place that is free does.
local function provoke(self: Soak)
	local Blocks = self.load("src/core/content/Blocks")
	local Vars = self.server.Vars
	for _, tile in self.provoked do
		-- Another round may have begun.
		if tile.build ~= nil and tile.build.tile == tile and Vars.world:tile(tile.x, tile.y) == tile then
			tile:setNet(Blocks.air)
		end
	end
	table.clear(self.provoked)
	local turrets, active = {}, Vars.state.teams.active.items
	for _, build in self.server.Groups.build do
		if build.findTarget ~= nil and build.block.range ~= nil then
			table.insert(turrets, build)
		end
	end
	if #turrets == 0 or Vars.state.teams.active.size < 2 then
		return
	end
	for _ = 1, 8 do
		local turret = turrets[1 + self:part(#turrets)]
		local team = active[1 + self:part(Vars.state.teams.active.size)].team
		local reach = math.floor(turret.block.range / 8) + 2
		local tile = Vars.world:tile(
			turret.tile.x + self:part(2 * reach + 1) - reach,
			turret.tile.y + self:part(2 * reach + 1) - reach
		)
		if tile ~= nil and team ~= turret.team and tile.build == nil and tile:block() == Blocks.air then
			tile:setNet(Vars.content:block(CHEAP[1 + self:part(#CHEAP)]), team, 0)
			table.insert(self.provoked, tile)
		end
	end
end

-- A player changes one of their files, or throws it away.
local function keep(self: Soak)
	for _, seat in self.seats do
		if seat.has and seat.machine ~= nil then
			local name = `{if self:part(2) == 0 then "schematics" else "saves"}/{self:part(30)}`
			local bytes = nil
			if self:part(4) ~= 0 then
				bytes = buffer.create(1 + self:part(3000))
				buffer.fill(bytes, 0, self:part(255))
			end
			seat.files[name] = bytes :: any
			self.server.keep(seat.machine, name, bytes)
		end
	end
end

-- An update of the server, and a frame of each client.
function Soak.step(self: Soak, quiet: boolean?)
	local length = self.options.length or 1
	if length == 0 then
		length = if self:part(3) == 0 then 1 + self:part(9) else 1 + self:part(3)
	end
	local before = os.clock()
	self.server.beat(length / 60)
	self.took += os.clock() - before
	self:collect(self.server.problems)
	before = os.clock()
	for _, seat in self.seats do
		if seat.machine ~= nil then
			local came = seat.machine.packets
			seat.machine.packets = {}
			for _, data in came do
				seat.client.receive(data)
			end
		end
		local frame = math.min(length, 6)
		if self.options.uneven then
			frame *= (40 + self:part(121)) / 100
		end
		seat.client.frame(frame, function()
			seat.acts.act(length)
		end)
		self:collect(seat.client.problems)
		if seat.client.playing() then
			seat.waits = nil
		elseif seat.waits ~= nil and self.ticks - seat.waits > PATIENCE then
			self:problem(`{seat.name} waits for a world that doesn't come`)
			seat.waits = self.ticks
		end
	end
	self.clientsTook += os.clock() - before
	self.ticks += length
	self.updates += 1
	if self.updates % 8 == 0 then
		for _, fresh in self.fresh do
			fresh:squares()
		end
	end
	hear(self)
	if self.overAt ~= nil and self.ticks - self.overAt > PATIENCE then
		self:problem("a round is over, and none begins")
		self.overAt = nil
	end
	for _, seat in self.seats do
		if seat.sent ~= nil and self.ticks - seat.sent.at > 60 * 20 then
			-- They may have left by themselves, or loaded another round.
			if seat.back == nil and seat.client.playing() then
				self:problem(`{seat.name} was to be out of the world, and is in it`)
			end
			seat.sent = nil
		end
		if seat.back ~= nil and self.ticks >= seat.back and not quiet then
			self:come(seat)
		elseif seat.back == nil and not seat.client.connected() then
			local sent = seat.sent
			if sent == nil then
				-- Voted out, or the connection failed.
				if votedOut(self, seat.name) then
					self:did("votedOut")
				else
					self:problem(`{seat.name} isn't connected any more`)
				end
			end
			self:go(seat, "place", if sent ~= nil then sent.away else 60 * 15)
			seat.sent = nil
		end
	end
end

function Soak.run(self: Soak, ticks: number)
	local till = self.ticks + ticks
	local filled, turned = 0, self.ticks
	local turnover, every = self.options.turnover or 60 * 90, self.options.place or 0
	if every > 0 and self.placedAt == nil then
		self.placedAt = self.ticks + every
	end
	local asks, asked = self.options.owner or 0, self.ticks
	while self.ticks < till do
		self:step()
		if (self.options.fresh or 0) > 0 and self.updates % 60 == 0 then
			provoke(self)
		end
		if asks > 0 and self.options.mode == "campaign" and self.ticks - asked >= asks then
			asked = self.ticks
			local what = asking.act(self)
			if what ~= nil then
				self:did(what)
			end
		end
		if self.ticks >= filled then
			filled = self.ticks + 600
			fill(self)
			happen(self)
			plot(self)
			keep(self)
		end
		if self.placedAt ~= nil and self.ticks >= self.placedAt then
			self.placedAt = self.ticks + every
			place.act(self)
		end
		if turnover > 0 and self.ticks - turned >= turnover then
			turned = self.ticks
			local seat = self.seats[1 + self:part(#self.seats)]
			if seat.client.playing() then
				self:go(seat, if self:part(2) == 0 then "menu" else "place", 60 * (11 + self:part(20)))
			end
		end
	end
end

--#region the server's world and a client's

local function differ(self: Soak, seat: Seat, what: string, key: string, text: string)
	-- The first look only notes it, and the second counts what is still so.
	local which = `{seat.name} {what} {key}`
	if self.seen == nil then
		self.noted[which] = true
		return
	elseif not self.seen[which] then
		return
	end
	local all = self.differences[what]
	if all == nil then
		all = { count = 0, by = {} }
		self.differences[what] = all
	end
	all.count += 1
	if all.by[key] == nil then
		all.by[key] = { count = 0, first = `tick {self.ticks}, {seat.name}: {text}` }
	end
	all.by[key].count += 1
end

-- before: what the server had a moment earlier. What is still on the move there can't be the same here.
local function hold(self: Soak, seat: Seat, server: any, client: any, before: any)
	local function at(pos: number): string
		return `{bit32.arshift(pos, 16)}, {bit32.band(pos, 0xffff)}`
	end
	for side, ghosts in { [self.server] = server.ghosts, [seat] = client.ghosts } do
		for _, ghost in ghosts do
			self:problem(`{if side == seat then "a client" else "the server"} has a building on no tile: {ghost}`)
		end
	end
	-- Where the server has begun a building and a unit stood on this client, as in Java: it has the tile once it is built.
	local refused, width = {}, server.state.width
	for pos in seat.client.refused do
		local build = server.builds[pos]
		if build ~= nil and string.match(build.block, "^build%d+$") ~= nil and client.builds[pos] == nil then
			local size = tonumber(string.sub(build.block, 6)) :: number
			local from = (size - 1) // 2
			for dx = -from, size - 1 - from do
				for dy = -from, size - 1 - from do
					refused[bit32.arshift(pos, 16) + dx + (bit32.band(pos, 0xffff) + dy) * width] = true
				end
			end
		end
	end
	-- A boulder that a tank or a legged unit crushed on one side: each does it by itself (TankComp, LegsComp), as upstream.
	local content = self.server.Vars.content
	local function crushed(mine: string, theirs: string?): boolean
		local one, two = string.match(mine, "^(.*) (%S+) 0$")
		local other, three = string.match(theirs or "", "^(.*) (%S+) 0$")
		return one == other
			and two ~= nil
			and three ~= nil
			and (two == "air" or three == "air")
			and content:block(if two == "air" then three else two).unitMoveBreakable
	end
	for i, tile in server.tiles do
		if client.tiles[i] ~= tile and not refused[i] and not crushed(tile, client.tiles[i]) then
			local key =
				`{string.match(tile, "%S+ %S+$")} / {string.match(client.tiles[i] or "nothing nothing", "%S+ %S+$")}`
			differ(
				self,
				seat,
				"tile",
				key,
				`{i % server.state.width}, {i // server.state.width}: {tile}, client {client.tiles[i]}`
			)
		end
	end
	-- What a player wrote is on their machine already while the server has it wait (Texts).
	local waiting = {}
	for _, one in self.server.started.game.options.texts.later do
		waiting[one.build:pos()] = true
	end
	for pos, build in server.builds do
		local other, earlier = client.builds[pos], before.builds[pos]
		if earlier == nil or earlier.block ~= build.block then
			continue
		end
		if other == nil then
			if not refused[bit32.arshift(pos, 16) + bit32.band(pos, 0xffff) * width] then
				differ(self, seat, "building", `{build.block} missing`, at(pos))
			end
			continue
		elseif other.block ~= build.block or other.team ~= build.team then
			differ(self, seat, "building", `{build.block} is {other.block}`, at(pos))
			continue
		end
		for _, field in { "rotation", "config", "enabled", "links", "graph" } do
			if
				build[field] ~= other[field]
				and build[field] == earlier[field]
				and not (field == "config" and waiting[pos])
			then
				differ(
					self,
					seat,
					`building's {field}`,
					build.block,
					`{at(pos)}: {tostring(build[field])}, client {tostring(other[field])}`
				)
			end
		end
		-- A client heals what the bullets that it sees hit, and the server says what it has once that changes there, as upstream.
		-- Healers that chase something fast heal much on a client that they don't on the server.
		if build.health == earlier.health and other.health < build.health - 1 then
			differ(self, seat, "building's health", build.block, `{at(pos)}: {build.health}, client {other.health}`)
		end
		if build.synced and build.items ~= nil and other.items ~= nil then
			for item, amount in build.items do
				if math.abs(amount - (other.items[item] or 0)) > 3 + amount * 0.02 then
					differ(
						self,
						seat,
						"building's items",
						build.block,
						`{at(pos)}: {amount} {item}, client {other.items[item] or 0}`
					)
					break
				end
			end
		end
	end
	for pos, build in client.builds do
		if server.builds[pos] == nil and before.builds[pos] == nil then
			differ(self, seat, "building", `{build.block} is only the client's`, at(pos))
		end
	end
	local viewer: any = nil
	for _, one in self.server.Groups.player do
		if one.name == seat.name then
			viewer = one.team
		end
	end
	for id, unit in server.units do
		local other = client.units[id]
		-- What fog hides from a player their client isn't told of, and of one that shows itself by shooting there, far from what they see,
		-- it is told within a second only (src/net/EntityDeltas.luau).
		local entity = self.server.Groups.unit:getByID(id)
		local hidden = entity ~= nil and viewer ~= nil and entity:inFogTo(viewer)
		if other == nil then
			if not unit.dead and before.units[id] ~= nil and not hidden then
				differ(self, seat, "unit", `{unit.type} missing`, `{id}`)
			end
			continue
		end
		-- Each side has a miner dig by itself between two snapshots (MinerComp), so one can be ahead.
		local mine, more = string.match(unit.item or "", "^(%d+) (%S+)$")
		local theirs, moreHere = string.match(other.item or "", "^(%d+) (%S+)$")
		local dug = (more == moreHere or mine == nil or theirs == nil)
			and math.abs((tonumber(mine) or 0) - (tonumber(theirs) or 0)) <= 2
		for _, field in { "type", "team", "item", "payloads", "player" } do
			-- One that has just emptied into the core has nothing a moment earlier.
			local moving = field == "item" and (dug or before.units[id] == nil or before.units[id].item ~= unit.item)
			if unit[field] ~= other[field] and not moving then
				differ(
					self,
					seat,
					`unit's {field}`,
					unit.type,
					`{id}: {tostring(unit[field])}, client {tostring(other[field])}`
				)
			end
		end
		-- One that moves is where it was a moment ago.
		local earlier = before.units[id] or unit
		local moved = math.abs(unit.x - earlier.x) + math.abs(unit.y - earlier.y)
		if not hidden and math.abs(unit.x - other.x) + math.abs(unit.y - other.y) > 60 + moved then
			differ(
				self,
				seat,
				"unit's place",
				unit.type,
				`{id}: {unit.x}, {unit.y}, client {other.x}, {other.y}{if unit.player then " (a player's)" else ""}`
			)
		end
		if
			before.units[id] ~= nil
			and before.units[id].health == unit.health
			and math.abs(unit.health - other.health) > 1 + unit.health * 0.1
		then
			differ(self, seat, "unit's health", unit.type, `{id}: {unit.health}, client {other.health}`)
		end
	end
	for id, unit in client.units do
		if server.units[id] == nil and before.units[id] == nil then
			differ(self, seat, "unit", `{unit.type} is only the client's`, `{id}{if unit.dead then ", dead" else ""}`)
		end
	end
	for team, items in server.cores do
		local others = client.cores[team]
		if others == nil then
			differ(self, seat, "core", "missing", team)
			continue
		end
		for item, amount in items do
			if math.abs(amount - (others[item] or 0)) > 60 then
				differ(self, seat, "core's items", item, `{team}: {amount}, client {others[item] or 0}`)
			end
		end
	end
	for team in client.cores do
		if server.cores[team] == nil then
			differ(self, seat, "core", "only the client's", team)
		end
	end
	for _, sides in { { server.rules, client.rules }, { client.rules, server.rules } } do
		for field in sides[1] do
			local mine, theirs = server.rules[field] or "nothing", client.rules[field] or "nothing"
			if mine ~= theirs and (sides[2][field] == nil or sides[1] == server.rules) then
				local n = 1
				while string.byte(mine, n) == string.byte(theirs, n) do
					n += 1
				end
				n = math.max(1, n - 40)
				differ(
					self,
					seat,
					"rules",
					field,
					`{string.sub(mine, n, n + 100)}, client {string.sub(theirs, n, n + 100)}`
				)
			end
		end
	end
	for _, field in { "wave", "enemies", "gameOver", "paused", "width", "height" } do
		-- One more or less has come or gone since the last snapshot.
		local near = field == "enemies" and math.abs(server.state.enemies - client.state.enemies) <= 3
		if server.state[field] ~= client.state[field] and not near then
			differ(self, seat, "state", field, `{server.state[field]}, client {client.state[field]}`)
		end
	end
	if math.abs(server.state.wavetime - client.state.wavetime) > 60 then
		differ(self, seat, "state", "wavetime", `{server.state.wavetime}, client {client.state.wavetime}`)
	end
	for _, field in { "fires", "puddles", "weather" } do
		if math.abs(server[field] - client[field]) > 2 + server[field] * 0.2 then
			differ(self, seat, "effects", field, `{server[field]}, client {client[field]}`)
		end
	end
	for id, player in server.players do
		local other = client.players[id]
		if other == nil then
			differ(self, seat, "player", "missing", player.name)
			continue
		end
		-- Whose unit is in the fog has none there.
		local unit = self.server.Groups.unit:getByID(player.unit)
		local hidden = other.unit == -1 and unit ~= nil and viewer ~= nil and unit:inFogTo(viewer)
		for _, field in { "name", "team", "unit" } do
			if player[field] ~= other[field] and not (field == "unit" and hidden) then
				differ(self, seat, "player", field, `{player.name}: {player[field]}, client {other[field]}`)
			end
		end
	end
	for id, player in client.players do
		if server.players[id] == nil then
			differ(self, seat, "player", "only the client's", player.name)
		end
	end
end

-- Has the players pause until the snapshots have settled, and holds each client's world to the server's. Returns whether it was
-- done: not if a round began or ended meanwhile.
function Soak.hold(self: Soak, settle: number?): boolean
	for _, seat in self.seats do
		if seat.client.playing() then
			seat.acts.rest()
		end
	end
	local till, round = self.ticks + (settle or SETTLE), self.rounds
	while self.ticks < till do
		self:step(true)
	end
	self.differences = self.differences or {}
	self.seen = nil
	local held = 0
	for _ = 1, 2 do
		local before = self.look()
		for _ = 1, 30 do
			self:step(true)
		end
		self.noted, held = {}, 0
		if self.rounds == round and self.overAt == nil then
			local server = self.look()
			for _, seat in self.seats do
				if seat.client.playing() then
					held += 1
					hold(self, seat, server, seat.look(), before)
				end
			end
		end
		if next(self.noted) == nil then
			break
		end
		self.seen = self.noted
	end
	for _, seat in self.seats do
		seat.acts.busy = true
	end
	self.held = (self.held or 0) + held
	return held > 0
end

--#endregion

-- Has every update that a resting building is spared held to what is made up for it (tools/bases/check.luau), on each side.
function Soak.rests(self: Soak, updates: number)
	if self.options.watch then
		return
	end
	local checks: { [string]: any } = { ["the server"] = Check(self.load) }
	for _, seat in self.seats do
		checks[seat.name] = Check(seat.load)
	end
	for _ = 1, updates do
		self:step(true)
	end
	for whose, check in checks do
		check:stop()
		self:found(whose, check)
	end
end

-- The players lose: their cores fall. With `team`, that team's do.
function Soak.lose(self: Soak, team: any?)
	local cores = {}
	for _, data in self.server.Vars.state.teams.active do
		if if team ~= nil then data.team == team else data.players.size > 0 then
			for _, core in data.cores do
				table.insert(cores, core)
			end
		end
	end
	for _, core in cores do
		core:kill()
	end
end

-- A team with a core and no players, that these can win against, or nil.
function Soak.enemy(self: Soak): any
	for _, data in self.server.Vars.state.teams.active do
		if data.players.size == 0 and data.cores.size > 0 and data.team.id ~= 0 then
			return data.team
		end
	end
	return nil
end

-- A campaign goes on: its owner wins the sector or loses it, researches what they can pay, and goes to another one.
function Soak.travel(self: Soak)
	local Vars = self.server.Vars
	local owner = self.seats[1]
	if not owner.client.playing() then
		return
	end
	if self:part(3) == 0 then
		self:lose()
	else
		self.load("src/core/gen/Call").sectorCapture()
	end
	local presets: { any } = {}
	for _, preset in Vars.content:sectors() do
		if preset.planet == Vars.state:getPlanet() then
			preset:unlock()
			table.insert(presets, preset.name)
		end
	end
	-- What is still to be taken in goes with the world.
	for _ = 1, 4 * 60 do
		self:step(true)
	end
	for _ = 1, 40 do
		local blocks = Vars.content:blocks()
		local block = blocks:get(self:part(blocks.size))
		if block.techNode ~= nil and block:locked() then
			owner.machine.link:send({ type = "research", content = block.name })
			self:step(true)
		end
	end
	-- Some can't be launched to from here. And with 9,000 buildings an hour of play takes one.
	local from = Vars.state:getSector()
	if from ~= nil then
		for _, sector in from:near() do
			table.insert(presets, { planet = sector.planet.name, id = sector.id })
		end
	end
	local planet, rounds = Vars.state:getPlanet(), self.rounds
	for i = 1, 25 do
		-- The last is where a campaign begins, which is free if all is lost.
		local to = if i < 25
			then presets[1 + self:part(#presets)]
			else { planet = planet.name, id = planet.startSector }
		owner.machine.link:send({ type = "playSector", sector = to })
		for _ = 1, 20 do
			self:step(true)
		end
		if self.rounds ~= rounds and self.server.Groups.build:size() < 4000 then
			return
		end
	end
end

function Soak.print(self: Soak)
	for i, key in self.order do
		if i > 12 then
			print(`and {#self.order - 12} other problems`)
			break
		end
		local problem = self.problems[key]
		-- The fault, and where it was.
		local lines = string.split(problem.text, "\n")
		local text = table.concat(lines, "\n    ", 1, math.min(#lines, 12))
		print(`PROBLEM, {problem.count} times, first at tick {problem.tick}: {text}`)
	end
	for what, all in self.differences or {} do
		print(`DIFFERENT {what}, {all.count} times:`)
		local keys = {}
		for key in all.by do
			table.insert(keys, key)
		end
		table.sort(keys, function(a, b)
			return all.by[a].count > all.by[b].count
		end)
		for i = 1, math.min(8, #keys) do
			print(`    {all.by[keys[i]].count} {keys[i]}: {all.by[keys[i]].first}`)
		end
	end
end

function Soak.close(self: Soak)
	for whose in table.clone(self.checks) do
		self:watched(whose)
	end
	for whose in table.clone(self.fresh) do
		self:refreshed(whose)
	end
	for _, seat in self.seats do
		if seat.back == nil then
			seat.client.leave()
		end
	end
	self.server.close()
	self:collect(self.server.problems)
end

return Soak
