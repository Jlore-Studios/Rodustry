--!strict
-- Rodustry: original file (GPL-3.0).
-- The appearances that a world's host has given its units, buildings and players (docs/API.md, "Appearance"). The game never
-- reads them: they are in no save and not in the world's hash. They only go to the players' clients.
--
-- A player's look can also say how what they make looks: `units`, those that come out of a factory they built, and `turrets`, those
-- they built. A team's says so of all of its own whose maker isn't known here, as those of a save. Such a unit or turret has a
-- skin like one that the host gave it, until the host gives it another. A player's things stay as they are when they leave.
local Appearance = require("../net/Appearance")
local Connections = require("./Connections")
local Events = require("../core/arc/Events")
local EventType = require("../core/game/EventType")
local Groups: any = require("../core/gen/Groups")
local Turret: any = require("../core/world/blocks/defense/turrets/Turret")
local Vars: any = require("../core/Vars")

local Appearances = {}
Appearances.__index = Appearances

-- units, turrets: a player's or a team's, the skins of what they make.
export type Look = { skin: string?, nameStyle: string?, title: string?, units: string?, turrets: string? }
-- One of the four: a unit by its id, a building by a tile it is on, a player by the host's id for them, a team by its name.
export type Target = { unit: number?, building: { x: number, y: number }?, player: string?, team: string? }

-- So many of the things that players made are asked in a step whether they are still there, and so many units that no factory
-- has let out yet are waited for.
local ASKED, WAITING = 24, 400

type Entry = {
	-- what it is of, for this side: "player ana", and otherwise as clients are told
	key: string,
	-- the unit or the building, or the player's connection, which is another one if they come back
	unit: any?,
	building: any?,
	con: any?,
	player: string?,
	look: Look,
	-- where it is among those that have their skin from who made them, or nil: the host gave it
	at: number?,
}

-- What a player's or a team's things look like.
type Making = { units: string?, turrets: string? }

export type Appearances = typeof(setmetatable(
	{} :: {
		connections: any,
		-- in the order they were given
		list: { Entry },
		byKey: { [string]: Entry },
		-- those with a skin from who made them, in no order, and which of them is asked next
		made: { Entry },
		next: number,
		-- by "player ana" or "team sharded"
		makings: { [string]: Making },
		-- which player built a building, and whose factory made a unit, by the host's id for them
		makers: { [any]: string },
		-- the units that aren't in the world yet, as their factory still holds them
		coming: { any },
		-- another world was loaded
		loaded: boolean,
	},
	Appearances
))

function Appearances.new(connections: any): Appearances
	local self: Appearances = setmetatable({
		connections = connections,
		list = {},
		byKey = {},
		made = {},
		next = 1,
		makings = {},
		makers = setmetatable({}, { __mode = "k" }) :: any,
		coming = {},
		loaded = false,
	}, Appearances) :: any
	return self
end

-- What a target is now, without a look, or nil and why there is none.
local function find(self: Appearances, target: Target): (Entry?, string?)
	local none: Look = table.freeze({})
	if target.unit ~= nil then
		local unit = Groups.unit:getByID(target.unit)
		if unit == nil then
			return nil, "no unit has this id"
		end
		return { key = `U {unit.id}`, unit = unit, look = none }, nil
	elseif target.building ~= nil then
		local build = Vars.world:build(target.building.x, target.building.y)
		if build == nil then
			return nil, "no building is there"
		end
		return { key = `B {build.tile.x} {build.tile.y}`, building = build, look = none }, nil
	end
	local con = self.connections:find(target.player)
	if con == nil then
		return nil, "no player has this id"
	end
	return { key = `player {target.player}`, con = con, player = target.player, look = none }, nil
end

-- Whether what it is of is still there.
local function stands(self: Appearances, entry: Entry): boolean
	if entry.unit ~= nil then
		return rawequal(Groups.unit:getByID(entry.unit.id), entry.unit)
	elseif entry.building ~= nil then
		-- Another round has other tiles, and an old one keeps its building.
		local tile = entry.building.tile
		return rawequal(Vars.world:build(tile.x, tile.y), entry.building)
	end
	return rawequal(self.connections:find(entry.player), entry.con)
end

-- What clients are told of a look: what someone makes is told of each thing.
local function shownOf(look: Look): Look
	return { skin = look.skin, nameStyle = look.nameStyle, title = look.title }
end

-- As clients know it: a player's entity has an id that all of them have.
local function toldOf(entry: Entry): Appearance.Told
	return { of = if entry.con ~= nil then `P {entry.con.player.id}` else entry.key, look = shownOf(entry.look) }
end

local function send(con: any, texts: { string })
	for _, text in texts do
		con:send({ call = "clientPacketReliable", type = Appearance.TYPE, contents = text }, true)
	end
end

local function tellAll(self: Appearances, told: { Appearance.Told })
	if #told == 0 then
		return
	end
	local texts = Appearance.write(told)
	for _, con in self.connections:getConnections() do
		-- Those who still load are told everything once they are in.
		if con.sent ~= nil and Connections.isIn(con) then
			send(con, texts)
		end
	end
end

local function remove(self: Appearances, entry: Entry)
	self.byKey[entry.key] = nil
	local at = entry.at
	if at ~= nil then
		-- The last one takes its place.
		local made = self.made
		local last = made[#made]
		made[at], last.at = last, at
		made[#made] = nil
		entry.at = nil
		return
	end
	table.remove(self.list, table.find(self.list, entry) :: number)
end

-- The skin that a unit or a building has from who made it, or nil.
local function skinOf(self: Appearances, thing: any): string?
	local maker = self.makers[thing]
	local making = self.makings[if maker ~= nil then `player {maker}` else `team {thing.team.name}`]
	if making == nil then
		return nil
	elseif thing.block == nil then
		-- What a core gives its players isn't made by anyone.
		return if maker == nil and thing.spawnedByCore then nil else making.units
	end
	return if Turret.instanceOf(thing.block) then making.turrets else nil
end

-- Has a unit or a building look as who made it says, unless the host said how. What clients are to be told of it goes into `told`.
local function follow(self: Appearances, thing: any, told: { Appearance.Told })
	local tile = thing.tile
	local isBuilding = thing.block ~= nil
	local key = if isBuilding then `B {tile.x} {tile.y}` else `U {thing.id}`
	local skin = skinOf(self, thing)
	local known: Entry? = self.byKey[key]
	if known ~= nil then
		if stands(self, known) then
			if known.at == nil or known.look.skin == skin then
				return
			end
		end
		remove(self, known)
		table.insert(told, { of = key, look = { skin = skin } })
	elseif skin == nil then
		return
	else
		table.insert(told, { of = key, look = { skin = skin } })
	end
	if skin ~= nil then
		local entry: Entry = {
			key = key,
			unit = if isBuilding then nil else thing,
			building = if isBuilding then thing else nil,
			look = table.freeze({ skin = skin }) :: Look,
			at = #self.made + 1,
		}
		self.byKey[key] = entry
		table.insert(self.made, entry)
	end
end

-- Goes through all that a player made, or that a team has and nobody here made. maker: the player, or nil for the team's.
local function followAll(self: Appearances, maker: string?, team: string?)
	local told = {}
	local function each(thing: any)
		local its = self.makers[thing]
		if its == maker and (maker ~= nil or thing.team.name == team) then
			follow(self, thing, told)
		end
	end
	for _, unit in Groups.unit do
		each(unit)
	end
	for _, build in Groups.build do
		if Turret.instanceOf(build.block) then
			each(build)
		end
	end
	tellAll(self, told)
end

-- Hears who builds what, for a world that has just been made.
function Appearances.listen(self: Appearances)
	Events.on(EventType.BlockBuildEndEvent, function(e: any)
		local build = e.tile.build
		if e.breaking or build == nil then
			return
		end
		local unit = e.unit
		local player = if unit ~= nil and unit:isPlayer() then unit:getPlayer() else nil
		self.makers[build] = if player ~= nil and player.con ~= nil then player.con.uuid else nil :: any
		if next(self.makings) ~= nil and Turret.instanceOf(build.block) then
			local told = {}
			follow(self, build, told)
			tellAll(self, told)
		end
	end)
	Events.on(EventType.UnitCreateEvent, function(e: any)
		local factory = e.spawner or e.spawnerUnit
		self.makers[e.unit] = if factory ~= nil then self.makers[factory] else nil :: any
		if next(self.makings) ~= nil then
			if #self.coming >= WAITING then
				table.remove(self.coming, 1)
			end
			table.insert(self.coming, e.unit)
		end
	end)
	Events.on(EventType.WorldLoadEvent, function()
		table.clear(self.coming)
		self.loaded = true
	end)
end

-- Notes what a player's or a team's things are to look like, and has those that are there look so.
local function making(self: Appearances, key: string, look: Look, maker: string?, team: string?)
	local before = self.makings[key]
	local units, turrets = look.units, look.turrets
	if
		(if before ~= nil then before.units else nil) == units
		and (if before ~= nil then before.turrets else nil) == turrets
	then
		return
	end
	self.makings[key] = if units ~= nil or turrets ~= nil then { units = units, turrets = turrets } else nil :: any
	followAll(self, maker, team)
end

-- Gives a target this look, or takes the one it has if that is empty. Returns whether there is such a target, or why not.
function Appearances.set(self: Appearances, target: Target, look: Look): (boolean, string?)
	if target.team ~= nil then
		making(self, `team {target.team}`, look, nil, target.team)
		return true, nil
	end
	local entry, why = find(self, target)
	if entry == nil then
		if target.player ~= nil and self.makings[`player {target.player}`] ~= nil then
			-- What they made before they left is still there.
			making(self, `player {target.player}`, look, target.player, nil)
		end
		return false, why
	end
	if target.player ~= nil then
		making(self, entry.key, look, target.player, nil)
	end
	local before: Entry? = self.byKey[entry.key]
	if before ~= nil and (before.at ~= nil or not stands(self, before)) then
		-- Another building on that tile, or what it had from who made it.
		if before.at ~= nil and stands(self, before) then
			entry.look = before.look
		end
		remove(self, before)
		before = nil
	end
	local old: Look = if before ~= nil then before.look else entry.look
	if
		old.skin == look.skin
		and old.nameStyle == look.nameStyle
		and old.title == look.title
		and old.units == look.units
		and old.turrets == look.turrets
		and (before ~= nil or next(look :: any) == nil)
	then
		return true, nil
	end
	local same = old.skin == look.skin and old.nameStyle == look.nameStyle and old.title == look.title
	if before ~= nil then
		entry = before
	else
		self.byKey[entry.key] = entry
		table.insert(self.list, entry)
	end
	entry.look = table.freeze({
		skin = look.skin,
		nameStyle = look.nameStyle,
		title = look.title,
		units = look.units,
		turrets = look.turrets,
	})
	if not same then
		tellAll(self, { toldOf(entry) })
	end
	if next(entry.look :: any) == nil then
		remove(self, entry)
		local thing = entry.unit or entry.building
		if thing ~= nil then
			-- As who made it says again.
			local told = {}
			follow(self, thing, told)
			tellAll(self, told)
		end
	end
	return true, nil
end

function Appearances.get(self: Appearances, target: Target): Look?
	if target.team ~= nil then
		local known = self.makings[`team {target.team}`]
		return if known ~= nil then table.freeze(table.clone(known)) :: any else nil
	end
	local entry = find(self, target)
	local known = if entry ~= nil then self.byKey[entry.key] else nil
	return if known ~= nil and stands(self, known) then known.look else nil
end

-- Forgets what is gone, here and on the clients. What has come to stand on a building's tile looks like itself. And has what is new look
-- as who made it says.
function Appearances.sweep(self: Appearances)
	local gone: { Appearance.Told } = {}
	if self.loaded then
		self.loaded = false
		for i = #self.made, 1, -1 do
			remove(self, self.made[i])
		end
		local teams = {}
		for key in self.makings do
			local team = string.match(key, "^team (.+)$")
			if team ~= nil then
				table.insert(teams, team)
			end
		end
		table.sort(teams)
		for _, team in teams do
			followAll(self, nil, team)
		end
	end
	local coming = self.coming
	for i = #coming, 1, -1 do
		local unit = coming[i]
		if unit:isAdded() then
			table.remove(coming, i)
			follow(self, unit, gone)
		elseif unit.dead then
			table.remove(coming, i)
		end
	end
	local made = self.made
	for _ = 1, math.min(ASKED, #made) do
		if self.next > #made then
			self.next = 1
		end
		local entry = made[self.next]
		if entry == nil then
			break
		elseif stands(self, entry) then
			self.next += 1
		else
			remove(self, entry)
			table.insert(gone, { of = entry.key, look = {} })
		end
	end
	for i = #self.list, 1, -1 do
		local entry = self.list[i]
		if not stands(self, entry) then
			remove(self, entry)
			-- A player who left takes their entity along on every client.
			if entry.con == nil then
				table.insert(gone, { of = entry.key, look = {} })
			end
		end
	end
	tellAll(self, gone)
end

-- Tells a client that has just loaded the world everything.
function Appearances.greet(self: Appearances, con: any)
	if con.sent == nil then
		return
	end
	local told = {}
	for _, entry in self.list do
		if stands(self, entry) then
			table.insert(told, toldOf(entry))
		end
	end
	for _, entry in self.made do
		if stands(self, entry) then
			table.insert(told, toldOf(entry))
		end
	end
	send(con, Appearance.write(told))
end

return table.freeze(Appearances)
