--!strict
-- Rodustry: original file (GPL-3.0).
-- A client's end of the appearances that a server gives units, buildings and players (docs/API.md, "Appearance"): it keeps
-- what the server says, and marks what each of them draws, so that a renderer finds it in the draw list (DrawList.look).
--
--   Vars.netClient = NetClient.new()
--   local appearances = Appearances.listen(Vars.netClient)
--   appearances:update()          before each frame's Vars.renderer:update()
--   appearances:of(entity)        the look of a unit, a building or a player, or nil
--
-- The ported drawing code knows nothing of it. An entity that has a look gets draw functions of its own, in front of its
-- class's, that say in DrawList.who whose the drawing is. One without costs nothing.
local Appearance = require("../net/Appearance")
local DrawList = require("./DrawList")
local Events = require("../core/arc/Events")
local EventType = require("../core/game/EventType")
local Fonts: any = require("../core/ui/Fonts")
local Groups: any = require("../core/gen/Groups")
local Vars: any = require("../core/Vars")

local Appearances = {}
Appearances.__index = Appearances

export type Look = Appearance.Look

export type Appearances = typeof(setmetatable(
	{} :: {
		-- What the server said, by what it is of: "U 5".
		looks: { [string]: Look },
		-- The same, taken apart.
		targets: { { kind: string, x: number, y: number, look: Look } },
		-- What has draw functions of its own.
		dressed: { [any]: boolean },
	},
	Appearances
))

-- The look of every entity that has one now, on whichever client this is.
local lookOf: { [any]: Look } = setmetatable({}, { __mode = "k" }) :: any

type Draws = { [string]: (self: any, ...any) -> () }

-- What draws a unit or a building: drawCached is for those that are drawn once and kept.
local OWN: Draws = {}
for _, method in { "draw", "drawCached" } do
	OWN[method] = function(self: any, ...: any)
		local before = DrawList.who
		DrawList.who = lookOf[self]
		getmetatable(self)[method](self, ...)
		DrawList.who = before
	end
end

-- What draws a player: their name, and in the same function what they said last, which isn't in the name's style. The name is
-- the first text it draws, but on their own screen, where it isn't drawn.
local PLAYERS_OWN: Draws = {
	drawName = function(self: any)
		local font, drawName = Fonts.outline, getmetatable(self).drawName
		if self:isLocal() then
			drawName(self)
			return
		end
		function font.draw(own: any, ...: any): any
			own.draw = nil
			DrawList.who = lookOf[self]
			local layout = own:draw(...)
			DrawList.who = nil
			return layout
		end
		local ok, why = pcall(drawName, self)
		font.draw = nil
		if not ok then
			error(why, 0)
		end
	end,
}

local function ownOf(entity: any): Draws
	return if entity.drawName ~= nil then PLAYERS_OWN else OWN
end

local function undress(entity: any)
	for method in ownOf(entity) do
		entity[method] = nil
	end
	lookOf[entity] = nil
end

local function dress(entity: any, look: Look)
	for method, own in ownOf(entity) do
		if entity[method] ~= nil then
			entity[method] = own
		end
	end
	lookOf[entity] = look
end

-- Hears what the server of this NetClient says.
function Appearances.listen(netClient: any): Appearances
	local self: Appearances = setmetatable({ looks = {}, targets = {}, dressed = {} }, Appearances) :: any
	netClient:addPacketHandler(Appearance.TYPE, function(text: string)
		Appearance.read(text, self.looks)
		table.clear(self.targets)
		for of, look in self.looks do
			local kind, x, y = string.match(of, "^(%u) (%-?%d+) ?(%-?%d*)$")
			if kind ~= nil then
				table.insert(self.targets, { kind = kind, x = tonumber(x) or 0, y = tonumber(y) or 0, look = look })
			end
		end
	end)
	-- Another world is about to load, or none: what the server says of the next one comes after it.
	Events.on(EventType.ResetEvent, function()
		table.clear(self.looks)
		table.clear(self.targets)
	end)
	return self
end

-- A chunk that is kept shows its buildings as they were drawn.
local function drawAnew(entity: any)
	if entity.recache ~= nil and rawequal(Vars.world:build(entity.tile.x, entity.tile.y), entity) then
		entity:recache()
	end
end

-- Has everything look as the server said last. A unit without a skin of its own has that of the player in it, and a player
-- without a name style that of their unit.
function Appearances.update(self: Appearances)
	if #self.targets == 0 and next(self.dressed) == nil then
		return
	end
	local now: { [any]: Look } = {}
	for _, target in self.targets do
		local entity: any = nil
		if target.kind == "U" then
			entity = Groups.unit:getByID(target.x)
		elseif target.kind == "P" then
			entity = Groups.player:getByID(target.x)
		else
			entity = Vars.world:build(target.x, target.y)
		end
		if entity ~= nil then
			now[entity] = target.look
		end
	end
	for _, player in Groups.player do
		local unit = if player:dead() then nil else player.unit
		local own, units = now[player], if unit ~= nil then now[unit] else nil
		if unit == nil or (own == nil and units == nil) then
			continue
		end
		local mine: Look, its: Look = own or {}, units or {}
		if mine.skin ~= nil and its.skin == nil then
			now[unit] = { skin = mine.skin, nameStyle = its.nameStyle }
		end
		if its.nameStyle ~= nil and mine.nameStyle == nil then
			now[player] = { skin = mine.skin, nameStyle = its.nameStyle }
		end
	end

	for entity in self.dressed do
		if now[entity] == nil then
			self.dressed[entity] = nil
			undress(entity)
			drawAnew(entity)
		end
	end
	for entity, look in now do
		local before = lookOf[entity]
		if before == nil or before.skin ~= look.skin or before.nameStyle ~= look.nameStyle then
			dress(entity, look)
			self.dressed[entity] = true
			drawAnew(entity)
		end
	end
end

function Appearances.of(_self: Appearances, entity: any): Look?
	return lookOf[entity]
end

return table.freeze(Appearances)
