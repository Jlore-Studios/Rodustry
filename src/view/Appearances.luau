--!strict
-- Rodustry: original file (GPL-3.0).
-- A client's end of the appearances that a server gives units, buildings and players (docs/API.md, "Appearance"): it keeps
-- what the server says, and marks what each of them draws, so that a renderer finds it in the draw list (DrawList.look).
--
--   Vars.netClient = NetClient.new()
--   local appearances = Appearances.listen(Vars.netClient)
--   appearances:update()          before each frame's Vars.renderer:update()
--   appearances:of(entity)        the look of a unit, a building or a player, or nil
--   appearances:named(player)     what gives their name in their style, or nil if they have none
--   appearances:titled(player)    their title as markup, or nil
--
-- styles, listen's second, are the name styles that the server has said there are (src/net/NameStyles). A name in one of them is
-- drawn in its colors here, and a renderer needn't know of it. Nor of a skin that the client paints itself: paints, the third, are those
-- (src/view/Paints).
--
-- The ported drawing code knows nothing of it. An entity that has a look gets draw functions of its own, in front of its
-- class's, that say in DrawList.who whose the drawing is. A unit in a skin that is painted has only its paint, as `paint`: what keeps units'
-- pictures goes on with those (src/view/Pictures), and a building draws its sprites in that. One without a look costs nothing.
local Align: any = require("../core/arc/util/Align")
local Appearance = require("../net/Appearance")
local Core: any = require("../core/arc/Core")
local Draw: any = require("../core/arc/graphics/g2d/Draw")
local DrawList = require("./DrawList")
local Events = require("../core/arc/Events")
local EventType = require("../core/game/EventType")
local Fill: any = require("../core/arc/graphics/g2d/Fill")
local Fonts: any = require("../core/ui/Fonts")
local GlyphLayout: any = require("../core/arc/graphics/g2d/GlyphLayout")
local Groups: any = require("../core/gen/Groups")
local NameStyles = require("../net/NameStyles")
local Paints = require("./Paints")
local Time: any = require("../core/arc/util/Time")
local Title = require("../net/Title")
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
		-- What has draw functions of its own, or a paint: of a building, how much of its paint was there as it was drawn last.
		dressed: { [any]: number },
		paints: Paints.Paints?,
	},
	Appearances
))

-- The look of every entity that has one now, on whichever client this is.
local lookOf: { [any]: Look } = setmetatable({}, { __mode = "k" }) :: any

-- The name styles there are on this client, and each player's name in theirs, as it was drawn last.
local styles: NameStyles.Styles = {}
type Named = { name: string, style: NameStyles.Style, moment: number, text: string }
local namedOf: { [any]: Named } = setmetatable({}, { __mode = "k" }) :: any

-- A player's name in the style that they have, or nil if there is none of that id.
local function named(player: any): string?
	local look = lookOf[player]
	local style = if look ~= nil and look.nameStyle ~= nil then styles[look.nameStyle] else nil
	if style == nil or player.name == nil then
		return nil
	end
	local moment = if style.moves ~= nil then NameStyles.moment(Time.globalTime / 60) else 0
	local known = namedOf[player]
	if known == nil or known.name ~= player.name or known.style ~= style or known.moment ~= moment then
		local text = NameStyles.markup(player.name, style, moment)
		known = { name = player.name, style = style, moment = moment, text = text }
		namedOf[player] = known
	end
	return known.text
end

-- The paint of every unit and building that has a skin the client paints.
local paintOf: { [any]: Paints.Paint } = setmetatable({}, { __mode = "k" }) :: any

type Draws = { [string]: (self: any, ...any) -> () }

-- What draws a unit or a building: drawCached is for those that are drawn once and kept.
local OWN: Draws = {}
for _, method in { "draw", "drawCached" } do
	OWN[method] = function(self: any, ...: any)
		local before, paint = DrawList.who, paintOf[self]
		if paint == nil then
			DrawList.who = lookOf[self]
			getmetatable(self)[method](self, ...)
			DrawList.who = before
			return
		end
		local was = DrawList.setPaint(paint)
		getmetatable(self)[method](self, ...)
		DrawList.setPaint(if was ~= nil then { of = was } else nil)
	end
end

-- What a title is measured with. Nothing of it is read later.
local measured: any = nil

local function sizeOf(font: any, text: string): (number, number)
	measured = measured or GlyphLayout.new()
	measured:setText(font, text)
	return measured.width, measured.height
end

-- How far behind a name its backing goes, and the sign of an admin (PlayerComp.drawName).
local BACKING, SIGN = 1, 4.5

-- Draws a player's title behind their name, whose middle is at x and whose top is at y, on a backing as the name's. Where it
-- would go over the edge of the view or over another player's name, there is none.
local function drawTitle(self: any, font: any, title: string, x: number, y: number, nameWidth: number)
	local text = Title.markup(title)
	local width, height = sizeOf(font, text)
	local left = x + nameWidth / 2 + (if self.admin then SIGN else BACKING) + 2 * BACKING
	local right = left + width + BACKING
	local camera = Core.camera
	if right > camera.position.x + camera.width / 2 then
		return
	end
	local ours, viewer = self.unit, Vars.player
	for _, other in Groups.player do
		local unit = other.unit
		if other == self or unit == nil or other.name == nil or other:isLocal() then
			continue
		elseif math.abs(unit.y - ours.y) > height + 3 or unit:inFogTo(viewer.team) then
			continue
		end
		local half = sizeOf(font, other.name) / 2
		if
			unit.x - half - BACKING < right
			and unit.x + half + (if other.admin then SIGN else BACKING) > left - BACKING
		then
			return
		end
	end
	Draw.color(0, 0, 0, 0.3)
	Fill.rect(left + width / 2, y - height / 2, width + 2 * BACKING, height + 3)
	Draw.color()
	font:draw(text, left, y, 0, Align.left, false)
end

-- What draws a player: their name, and in the same function what they said last, which isn't in the name's style. The name is
-- the first text it draws, but on their own screen, where it isn't drawn. Their title comes with it.
local PLAYERS_OWN: Draws = {
	drawName = function(self: any)
		local font, drawName = Fonts.outline, getmetatable(self).drawName
		if self:isLocal() then
			drawName(self)
			return
		end
		function font.draw(own: any, name: string, x: number, y: number, ...: any): any
			own.draw = nil
			local text, look = named(self), lookOf[self]
			if text == nil then
				DrawList.who = look
			end
			local layout = own:draw(text or name, x, y, ...)
			DrawList.who = nil
			if look ~= nil and look.title ~= nil then
				drawTitle(self, own, look.title, x, y, layout.width)
			end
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
	if entity.mounts ~= nil then
		entity.paint = nil
	end
	lookOf[entity], paintOf[entity] = nil, nil
end

local function dress(self: Appearances, entity: any, look: Look)
	undress(entity)
	lookOf[entity] = look
	local paints = self.paints
	local paint = if paints ~= nil and look.skin ~= nil and entity.drawName == nil then paints:of(look.skin) else nil
	if paint ~= nil then
		paintOf[entity] = paint
		if entity.mounts ~= nil then
			entity.paint = paint
			return
		end
	end
	for method, own in ownOf(entity) do
		if entity[method] ~= nil then
			entity[method] = own
		end
	end
end

-- Hears what the server of this NetClient says.
function Appearances.listen(netClient: any, named_: NameStyles.Styles?, paints: Paints.Paints?): Appearances
	styles = named_ or {}
	local self: Appearances =
		setmetatable({ looks = {}, targets = {}, dressed = {}, paints = paints }, Appearances) :: any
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
			now[player] = { skin = mine.skin, nameStyle = its.nameStyle, title = mine.title }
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
		if
			before == nil
			or before.skin ~= look.skin
			or before.nameStyle ~= look.nameStyle
			or before.title ~= look.title
		then
			dress(self, entity, look)
			local paint = paintOf[entity]
			self.dressed[entity] = if paint ~= nil then paint.version else 0
			drawAnew(entity)
		else
			local paint = paintOf[entity]
			if paint ~= nil and self.dressed[entity] ~= paint.version then
				-- More of its sprites are painted now.
				self.dressed[entity] = paint.version
				drawAnew(entity)
			end
		end
	end
end

function Appearances.of(_self: Appearances, entity: any): Look?
	return lookOf[entity]
end

-- What gives a player's name in their style, for whatever shows it longer than a frame. Nil for one without.
function Appearances.named(_self: Appearances, player: any): (() -> string)?
	if named(player) == nil then
		return nil
	end
	return function(): string
		return named(player) or player.name
	end
end

-- A player's title in the markup of the game's fonts, or nil.
function Appearances.titled(_self: Appearances, player: any): string?
	local look = lookOf[player]
	return if look ~= nil and look.title ~= nil then Title.markup(look.title) else nil
end

return table.freeze(Appearances)
