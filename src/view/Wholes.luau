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
--   its legs              turned by up to 15 degrees otherwise (an insect's by up to 30), and in 8 places of a step in place of 32
--   its weapons           aren't drawn back as they shoot
--   its shadow            fainter, and an insect's feet have none of their own
--   its health            all of it is darker, in 4 steps, where a small crowd's cell pulses
--   a hit's flash         as ever: a second sprite over it, for as long
--   what flies            has two sprites, one for the shadow that it casts, where it can have six and more. Its engines don't pulse, and as it is
--                         hit it is drawn as ever. A tall insect casts one too
--   who lies on whom      one unit is over another with its legs too, where all bodies are over all legs
--
-- Turned by half a turn, a mech's legs are the same: the one that was in front is behind on the other side. So its turns go over half a turn only.
local Bodies = require("./Bodies")
local Draw = require("../core/arc/graphics/g2d/Draw") :: any
local Pal = require("../core/graphics/Pal") :: any
local Rough = require("./Rough")
local Sheets = require("./Sheets")
local Strides = require("./Strides")
local Threads = require("../core/arc/util/Threads") :: any

local UnitType = require("../core/type/UnitType") :: any

local floor, min, cos, sin, rad = math.floor, math.min, math.cos, math.sin, math.rad

local Wholes = {}
Wholes.__index = Wholes

-- Whether a crowd that is too large for a client is drawn so (Rough), which is for a host to say, and whether any crowd is, to compare the two.
Wholes.on, Wholes.always = false, false
-- How many more of a crowd's units go over from one way to the other with each picture, as a part of them: so nobody sees them do it.
Wholes.STEP = 1 / 16

local STEPS, TURNS = 8, 6
Wholes.STEPS, Wholes.TURNS = STEPS, TURNS
-- How many pixels of a cell go to a unit of the world: fewer than the sprites have, for the sheet to be there sooner. That is as many as a small screen
-- shows, and a crowd isn't seen from near.
local SHARP = 3
-- How much of its shadow each has. It lies on the units under it here, and in a dense crowd all of it would make those dark.
Wholes.SHADE = 0.35
-- How far a cell goes to each side at most: what is larger stays two sprites.
local FURTHEST = 30
-- How many of a type and team are in view for them to have a sheet, in how many pictures.
local MANY, WORTH = 6, 20
-- What it is worth at most, in the sprites that it saves.
local MODEST = 150
Wholes.MANY = MANY
-- The colors of a hurt one, white being a whole one's, as a file has them (DrawList.File), by quarters of its health.
Wholes.HURT = { 0xfe9c9c9c, 0xfebcbcbc, 0xfedadada, 0xfef0f0f0 }

export type Its = Sheets.Asked & {
	-- The sheets of the parts that it was made for: it goes with them.
	strides: any,
	bodies: any,
	-- Half a turn, or a whole one for an insect.
	span: number,
	-- Whether it casts a shadow, which is the last cell then.
	casts: boolean,
	-- Whether it was asked for before it was wanted.
	ahead: boolean,
	-- Whether there can be one.
	able: boolean,
	-- What part of the units are drawn so now.
	share: number,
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
	Rough.begin()
end

-- A piece turned around the middle of its cell.
local function turned(piece: Sheets.Piece, c: number, s: number): Sheets.Piece
	local other = table.clone(piece)
	other.x, other.y = piece.x * c - piece.y * s, piece.x * s + piece.y * c
	other.acrossX, other.acrossY = piece.acrossX * c - piece.acrossY * s, piece.acrossX * s + piece.acrossY * c
	other.downX, other.downY = piece.downX * c - piece.downY * s, piece.downX * s + piece.downY * c
	return other
end

-- Whether one that flies can be a cell with its weapons at rest. One that turns and is large would be seen to aim elsewhere.
local function soars(kind: any): boolean
	if kind.cellColor ~= UnitType.cellColor or not kind.drawBody or not kind.region:found() then
		return false
	end
	for _, weapon in kind.weapons do
		if
			weapon.layerOffset ~= 0
			or weapon.shadow > 0
			or (weapon.rotate and weapon.region.width * weapon.region:scl() * 2 > kind.region.width * kind.region:scl())
		then
			return false
		end
	end
	return true
end

-- The shadow that a type casts where it is up in the air, or nil.
local function castOf(self: Wholes, kind: any): { Sheets.Piece }?
	return self.sheets:draw(function()
		-- As UnitType.drawShadow has it.
		Draw.color(Pal.shadow, Pal.shadow.a)
		Draw.rect(kind.shadowRegion, 0, 0, 0)
		Draw.color()
	end)
end

-- One that flies: its first cell is all of it.
local function askFlier(self: Wholes, its: Its, kind: any, team: any)
	local body, shadow = Bodies.rest(self.sheets, kind, team, Wholes.SHADE), castOf(self, kind)
	local ofTeams = self.kinds[kind]
	if body ~= nil and shadow ~= nil and ofTeams ~= nil and ofTeams[team] == its then
		self.sheets:bake({ body, shadow }, FURTHEST, "\0whole", its, nil, SHARP)
	end
end

local function ask(self: Wholes, its: Its, kind: any, team: any, insect: boolean)
	local swayX, swayY = table.create(STEPS, 0), table.create(STEPS, 0)
	local legs: { { Sheets.Piece } }?
	if insect then
		legs = Strides.insects(self.sheets, kind, STEPS)
	else
		legs = Strides.mechs(self.sheets, kind, STEPS, nil, function(step: number, x: number, y: number)
			swayX[step + 1], swayY[step + 1] = x, y
		end)
	end
	local body = Bodies.rest(self.sheets, kind, team)
	local soft = self.sheets:draw(function()
		kind:drawUnitSoftShadow(0, 0, 90, Wholes.SHADE)
	end)
	local ofTeams = self.kinds[kind]
	if legs == nil or body == nil or soft == nil or ofTeams == nil or ofTeams[team] ~= its then
		return
	end
	-- The body is turned as the unit in all of them, and only sways.
	local cells: { { Sheets.Piece } } = {}
	local xs: { [number]: number }, ys: { [number]: number } = {}, {}
	for turn = 0, TURNS - 1 do
		local angle = -rad(turn * its.span / TURNS)
		local c, s = cos(angle), sin(angle)
		for step = 1, STEPS do
			local all: { Sheets.Piece } = {}
			for _, piece in legs[step] do
				-- What is black and lets through what is under it is the shadow of a foot. An insect's are four large ones, and more work than all else.
				if piece.color % 0x1000000 ~= 0 then
					table.insert(all, turned(piece, c, s))
				end
			end
			local x, y = swayX[step], swayY[step]
			table.insert(cells, all)
			xs[#cells], ys[#cells] = x * c - y * s, x * s + y * c
		end
		Threads.rest()
	end
	if its.casts then
		local shadow = castOf(self, kind)
		if shadow == nil then
			return
		end
		table.insert(cells, shadow)
	end
	self.sheets:bake(cells, FURTHEST, "\0whole", its, nil, SHARP, { pieces = body, under = soft, xs = xs, ys = ys })
end

-- Whether a crowd's units are to be one sprite each now.
function Wholes.wanted(): boolean
	return Wholes.on and (Wholes.always or Rough.now)
end

export type Way = "mech" | "insect" | "flier"

-- What a crowd of `count` units is drawn from, if some of them are one sprite each (share). strides and bodies are what those
-- have of them (Pictures.join).
function Wholes.crowd(self: Wholes, kind: any, team: any, way: Way, strides: any, bodies: any, count: number): Its?
	local ofTeams, wanted = self.kinds[kind], Wholes.wanted()
	if
		not wanted
		and not (Wholes.on and Rough.soon)
		and (ofTeams == nil or ofTeams[team] == nil or ofTeams[team].share <= 0)
	then
		return nil
	end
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
			casts = way == "flier" or kind.shadowElevation > 0,
			span = if way == "insect" then 360 else 180,
			able = Draw.sclField > 0 and (if way == "flier" then soars(kind) else kind.drawSoftShadow),
			share = 0,
			drawn = 0,
			asked = false,
			ahead = false,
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
	if known.sheet == nil then
		known.share = 0
	else
		known.share = math.clamp(known.share + (if wanted then Wholes.STEP else -Wholes.STEP), 0, 1)
	end
	if wanted then
		known.early = nil
	end
	if known.sheet == nil and known.able and count >= MANY and (wanted or not known.ahead) then
		known.drawn += 1
		if known.drawn >= WORTH and not known.asked then
			known.asked = true
			if not wanted then
				-- Not yet, but soon. It has less room, and doesn't ask for that twice.
				known.ahead, known.early = true, 1
			end
			Threads.beside(
				function()
					if way == "flier" then
						askFlier(self, known, kind, team)
					else
						ask(self, known, kind, team, way == "insect")
					end
				end,
				Sheets.SHARE,
				function(): number
					-- Never so much that a frame gives it a larger share (Breaks.DEAR): it is made while frames are late already.
					return min(self.sheets:worth(known), MODEST)
				end
			)
		end
	end
	return if known.share > 0 then known else nil
end

-- The number of the cell for legs that are turned so many degrees from the body's, after so much of a step, from 0 to 1.
function Wholes.cell(its: Its, off: number, part: number): number
	local span = its.span
	return floor(off % span / span * TURNS + 0.5) % TURNS * STEPS + floor(part * STEPS) % STEPS + 1
end

return Wholes
