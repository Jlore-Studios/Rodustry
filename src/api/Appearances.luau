--!strict
-- Rodustry: original file (GPL-3.0).
-- The appearances that a world's host has given its units, buildings and players (docs/API.md, "Appearance"). The game never
-- reads them: they are in no save and not in the world's hash. They only go to the players' clients.
local Appearance = require("../net/Appearance")
local Connections = require("./Connections")
local Groups: any = require("../core/gen/Groups")
local Vars: any = require("../core/Vars")

local Appearances = {}
Appearances.__index = Appearances

export type Look = Appearance.Look
-- One of the three: a unit by its id, a building by a tile it is on, a player by the host's id for them.
export type Target = { unit: number?, building: { x: number, y: number }?, player: string? }

type Entry = {
	-- what it is of, for this side: "player ana", and otherwise as clients are told
	key: string,
	-- the unit or the building, or the player's connection, which is another one if they come back
	unit: any?,
	building: any?,
	con: any?,
	player: string?,
	look: Look,
}

export type Appearances = typeof(setmetatable(
	{} :: {
		connections: any,
		-- in the order they were given
		list: { Entry },
		byKey: { [string]: Entry },
	},
	Appearances
))

function Appearances.new(connections: any): Appearances
	return setmetatable({ connections = connections, list = {}, byKey = {} }, Appearances) :: any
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

-- As clients know it: a player's entity has an id that all of them have.
local function toldOf(entry: Entry): Appearance.Told
	return { of = if entry.con ~= nil then `P {entry.con.player.id}` else entry.key, look = entry.look }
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
	table.remove(self.list, table.find(self.list, entry) :: number)
end

-- Gives a target this look, or takes the one it has if that is empty. Returns whether there is such a target, or why not.
function Appearances.set(self: Appearances, target: Target, look: Look): (boolean, string?)
	local entry, why = find(self, target)
	if entry == nil then
		return false, why
	end
	local before: Entry? = self.byKey[entry.key]
	if before ~= nil and not stands(self, before) then
		-- Another building on that tile.
		remove(self, before)
		before = nil
	end
	local old: Look = if before ~= nil then before.look else entry.look
	if old.skin == look.skin and old.nameStyle == look.nameStyle and old.title == look.title then
		return true, nil
	end
	if before ~= nil then
		entry = before
	else
		self.byKey[entry.key] = entry
		table.insert(self.list, entry)
	end
	entry.look = table.freeze({ skin = look.skin, nameStyle = look.nameStyle, title = look.title })
	tellAll(self, { toldOf(entry) })
	if next(entry.look) == nil then
		remove(self, entry)
	end
	return true, nil
end

function Appearances.get(self: Appearances, target: Target): Look?
	local entry = find(self, target)
	local known = if entry ~= nil then self.byKey[entry.key] else nil
	return if known ~= nil and stands(self, known) then known.look else nil
end

-- Forgets what is gone, here and on the clients. What has come to stand on a building's tile looks like itself.
function Appearances.sweep(self: Appearances)
	local gone: { Appearance.Told } = {}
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
	send(con, Appearance.write(told))
end

return table.freeze(Appearances)
