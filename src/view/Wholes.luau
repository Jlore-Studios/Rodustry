--!strict
-- Rodustry: original file (GPL-3.0).
-- A unit of a large crowd as one sprite: its legs, its soft shadow, its body and its weapons, which are two in a small one (Strides, Bodies), and a
-- third where it is hurt. Every sprite is a part for Roblox to move in each of its frames, and that is most of what a crowd costs a client.
--
-- What it looks like goes by two numbers: how far it is in its step, and how its legs are turned to its body. A type has a sheet for each team, with a
-- cell for each of STEPS places of the step at each of TURNS turns, painted from what upstream's own methods draw. The cell turns with the body.
-- So this is rougher than what is drawn in a small crowd, and only for one that is too large for a client (src/view/Rough):
--
--   its body              where it is and turned as it is, as ever
--   its legs              turned by up to 11 degrees otherwise (an insect's by up to 23), and in 8 places of a step in place of 32
--   its weapons           aren't drawn back as they shoot
--   its health            all of it is darker, in 4 steps, where a small crowd's cell pulses
--   a hit's flash         as ever: a second sprite over it, for as long
--   who lies on whom      one unit is over another with its legs too, where all bodies are over all legs
--
-- Turned by half a turn, a mech's legs are the same: the one that was in front is behind on the other side. So its turns go over half a turn only.
local Bodies = require("./Bodies")
local Draw = require("../core/arc/graphics/g2d/Draw") :: any
local Sheets = require("./Sheets")
local Strides = require("./Strides")
local Threads = require("../core/arc/util/Threads") :: any

local floor, cos, sin, rad = math.floor, math.cos, math.sin, math.rad

local Wholes = {}
Wholes.__index = Wholes

Wholes.on = false

local STEPS, TURNS = 8, 8
Wholes.STEPS, Wholes.TURNS = STEPS, TURNS
-- How far a cell goes to each side at most: what is larger stays two sprites.
local FURTHEST = 30
-- How many of a type and team are in view for them to have a sheet, in how many pictures.
local MANY, WORTH = 6, 20
Wholes.MANY = MANY
-- The colors of a hurt one, white being a whole one's, as a file has them (DrawList.File), by quarters of its health.
Wholes.HURT = { 0xfe9c9c9c, 0xfebcbcbc, 0xfedadada, 0xfef0f0f0 }

export type Its = Sheets.Asked & {
	-- The sheets of the parts that it was made for: it goes with them.
	strides: any,
	bodies: any,
	-- Half a turn, or a whole one for an insect.
	span: number,
	-- Whether there can be one.
	able: boolean,
}

export type Wholes = typeof(setmetatable(
	{} :: { sheets: Sheets.Sheets, kinds: { [any]: { [any]: Its } }, picture: number },
	Wholes
))

function Wholes.new(sheets: Sheets.Sheets): Wholes
	return setmetatable({ sheets = sheets, kinds = {} :: any, picture = 0 }, Wholes)
end

-- Before each picture.
function Wholes.begin(self: Wholes)
	self.picture += 1
	self.sheets.picture = self.picture
end

-- A piece turned around the middle of its cell, and then moved.
local function turned(piece: Sheets.Piece, c: number, s: number, x: number, y: number): Sheets.Piece
	local other = table.clone(piece)
	other.x, other.y = piece.x * c - piece.y * s + x, piece.x * s + piece.y * c + y
	other.acrossX, other.acrossY = piece.acrossX * c - piece.acrossY * s, piece.acrossX * s + piece.acrossY * c
	other.downX, other.downY = piece.downX * c - piece.downY * s, piece.downX * s + piece.downY * c
	return other
end

local function ask(self: Wholes, its: Its, kind: any, team: any, insect: boolean)
	local swayX, swayY = table.create(STEPS, 0), table.create(STEPS, 0)
	local legs: { { Sheets.Piece } }?
	if insect then
		legs = Strides.insects(self.sheets, kind, STEPS)
	else
		legs = Strides.mechs(self.sheets, kind, STEPS, function(step: number, x: number, y: number)
			swayX[step + 1], swayY[step + 1] = x, y
		end)
	end
	local body = Bodies.rest(self.sheets, kind, team)
	local ofTeams = self.kinds[kind]
	if legs == nil or body == nil or ofTeams == nil or ofTeams[team] ~= its then
		return
	end
	local cells: { { Sheets.Piece } } = {}
	for turn = 0, TURNS - 1 do
		local angle = -rad(turn * its.span / TURNS)
		local c, s = cos(angle), sin(angle)
		for step = 1, STEPS do
			local all: { Sheets.Piece } = {}
			for _, piece in legs[step] do
				table.insert(all, turned(piece, c, s, 0, 0))
			end
			local x, y = swayX[step], swayY[step]
			x, y = x * c - y * s, x * s + y * c
			for _, piece in body do
				table.insert(all, turned(piece, 1, 0, x, y))
			end
			table.insert(cells, all)
		end
		Threads.rest()
	end
	self.sheets:bake(cells, FURTHEST, "\0whole", its)
end

-- What a crowd of `count` units is drawn from, if each can be one sprite. strides and bodies are what those have of them (Pictures.join).
function Wholes.crowd(
	self: Wholes,
	kind: any,
	team: any,
	insect: boolean,
	strides: any,
	bodies: any,
	count: number
): Its?
	local ofTeams = self.kinds[kind]
	if ofTeams == nil then
		ofTeams = {}
		self.kinds[kind] = ofTeams
	end
	local before: Its? = ofTeams[team]
	local known: Its
	if before ~= nil and before.strides == strides and before.bodies == bodies then
		known = before
	else
		if before ~= nil then
			self.sheets:free(before)
		end
		known = {
			strides = strides,
			bodies = bodies,
			span = if insect then 360 else 180,
			able = kind.drawSoftShadow and Draw.sclField > 0,
			drawn = 0,
			asked = false,
			pixels = 0,
			sheet = nil,
			saves = 1,
			last = 0,
			early = nil,
			wanted = 0,
			picture = self.picture,
		} :: Its
		ofTeams[team] = known
	end
	known.picture, known.last = self.picture, count
	if known.sheet == nil and known.able and count >= MANY then
		known.drawn += 1
		if known.drawn >= WORTH and not known.asked then
			known.asked = true
			Threads.beside(
				function()
					ask(self, known, kind, team, insect)
				end,
				Sheets.SHARE,
				function(): number
					return self.sheets:worth(known)
				end
			)
		end
	end
	return if known.sheet ~= nil then known else nil
end

-- The number of the cell for legs that are turned so many degrees from the body's, after so much of a step, from 0 to 1.
function Wholes.cell(its: Its, off: number, part: number): number
	local span = its.span
	return floor(off % span / span * TURNS + 0.5) % TURNS * STEPS + floor(part * STEPS) % STEPS + 1
end

return Wholes
