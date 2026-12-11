--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/game/Team.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-11. Changes: partial: all but items(), rules(), data() and what reads them; Mathf.rand is restored.

-- One of the 256 teams.
--
-- Partial (port/status.json). items(), rules() and data() need ItemModule, Rules' TeamRules and Teams, which aren't
-- ported yet, and error "not yet ported"; core(), active(), isAlive(), isOnlyAI(), needsFlowField(),
-- activateUnitFactories() and cores() reach them through those. localized() needs Core.bundle and errors too.
--
-- Where the port differs from Java:
-- - Team(id, name, color) and Team(id, name, color, pal1, pal2, pal3) are new(id, name, color, pal1?, pal2?, pal3?),
--   and setPalette(color) and setPalette(pal1, pal2, pal3) are setPalette(pal1, pal2?, pal3?).
-- - all and baseTeams are Luau arrays, from 1: Java's all[id] is all[id + 1].
-- - Java's static block reseeds Mathf.rand from an unseeded Rand once it has drawn the placeholder teams' colors. The
--   port has no unseeded source (CLAUDE.md, Purity), so it puts Mathf.rand's state back as it was, and loading Team
--   leaves the shared generator where it found it.
-- - sense(Content) is Senseable's senseContent.
local Color = require("../arc/graphics/Color")
local LAccess = require("../logic/LAccess")
local Mathf = require("../arc/math/Mathf")
local Num = require("../java/Num")
local Pal = require("../graphics/Pal")
local Senseable = require("../logic/Senseable")

local f32 = Num.f32

local Team = {}
Team.__index = Team

type Fields = {
	id: number,
	color: Color.Color,
	palette: { Color.Color },
	palettei: { number },
	ignoreUnitCap: boolean,
	emoji: string,
	hasPalette: boolean,
	name: string,
}
export type Team = typeof(setmetatable({} :: Fields, Team))

local function notPorted(what: string): never
	error(`Team: not yet ported ({what})`, 3)
end

-- Vars, on first use: Vars requires Rules, which requires this module.
local function state(): any
	return (require :: any)("../Vars").state
end

-- state.teams, which GameState doesn't have until Teams is ported.
local function teams(): any
	local found = state().teams
	if found == nil then
		return notPorted("Teams")
	end
	return found
end

-- All 256 registered teams, by id + 1.
Team.all = table.create(256) :: { Team }
-- The 6 base teams used in the editor, by id + 1.
Team.baseTeams = table.create(6) :: { Team }

function Team.get(id: number): Team
	return Team.all[bit32.band(id, 0xff) + 1]
end

function Team.new(
	id: number,
	name: string,
	color: Color.Color,
	pal1: Color.Color?,
	pal2: Color.Color?,
	pal3: Color.Color?
): Team
	local self = setmetatable(
		{
			id = id,
			color = Color.new(),
			palette = { Color.new(), Color.new(), Color.new() },
			palettei = { 0, 0, 0 },
			ignoreUnitCap = false,
			emoji = "",
			hasPalette = false,
			name = name,
		} :: Fields,
		Team
	)
	self.color:set(color)

	if id < 6 then
		Team.baseTeams[id + 1] = self
	end
	Team.all[id + 1] = self

	self:setPalette(color)

	-- Specifies a 3-color team palette.
	if pal1 ~= nil then
		self:setPalette(pal1, pal2, pal3)
		self.color:set(color)
	end
	return self
end

-- the core items for this team, or an empty item module. Never add to the resulting item module, as it is mutable.
function Team.items(_self: Team): any
	return notPorted("ItemModule")
end

-- the team-specific rules.
function Team.rules(_self: Team): any
	return notPorted("Rules.teams")
end

function Team.data(_self: Team): any
	return notPorted("Teams")
end

function Team.core(self: Team): any
	return self:data():core()
end

-- whether this team has any buildings on this map; in waves mode, this is always true for the enemy team.
function Team.active(self: Team): boolean
	return teams():isActive(self)
end

-- whether this team has any active cores. Not the same as active()!
function Team.isAlive(self: Team): boolean
	return self:data():isAlive()
end

-- whether this team is supposed to be AI-controlled.
function Team.isAI(self: Team): boolean
	local s = state()
	return (s.rules.waves or s.rules.attackMode or s:isCampaign()) and self ~= s.rules.defaultTeam and not s.rules.pvp
end

-- whether this team is solely comprised of AI (with no players possible).
function Team.isOnlyAI(self: Team): boolean
	return self:isAI() and self:data().players.size == 0
end

-- whether this team needs a flow field for "dumb" wave pathfinding.
function Team.needsFlowField(self: Team): boolean
	return self:isAI() and not self:rules().rtsAi
end

-- whether unit factories should be active, according to the game rule.
function Team.activateUnitFactories(_self: Team): boolean
	-- state.tick >= state.rules.unitActivationDelay(this), which reads Rules' TeamRules.
	return notPorted("Rules.unitActivationDelay")
end

function Team.cores(self: Team): any
	return teams():cores(self)
end

function Team.localized(_self: Team): string
	return notPorted("Core.bundle")
end

function Team.coloredName(self: Team): string
	return self.emoji .. "[#" .. self.color:toString() .. "]" .. self:localized() .. "[]"
end

-- setPalette(color): the color, then darker shades of it; hasPalette stays false. setPalette(pal1, pal2, pal3):
-- specifies a 3-color team palette.
function Team.setPalette(self: Team, pal1: Color.Color, pal2: Color.Color?, pal3: Color.Color?)
	if pal2 == nil then
		self:setPalette(pal1, pal1:cpy():mul(f32(0.75)), pal1:cpy():mul(f32(0.5)))
		self.hasPalette = false
		return
	end
	self.color:set(pal1)
	self.palette[1]:set(pal1)
	self.palette[2]:set(pal2)
	self.palette[3]:set(pal3)
	for i = 1, 3 do
		self.palettei[i] = self.palette[i]:rgba()
	end
	self.hasPalette = true
end

function Team.compareTo(self: Team, team: Team): number
	return if self.id < team.id then -1 elseif self.id > team.id then 1 else 0
end

function Team.toString(self: Team): string
	return self.name
end

Team.__tostring = Team.toString

function Team.sense(self: Team, sensor: LAccess.LAccess): number
	if sensor == LAccess.id then
		return self.id
	elseif sensor == LAccess.color then
		return self.color:toDoubleBits()
	end
	return 0 / 0
end

function Team.senseObject(self: Team, sensor: LAccess.LAccess): any
	if sensor == LAccess.name then
		return self.name
	end
	return Senseable.noSensed
end

Team.senseContent = Senseable.senseContent

Team.derelict = Team.new(0, "derelict", Color.valueOf("4d4e58"))
Team.sharded =
	Team.new(1, "sharded", Pal.accent:cpy(), Color.valueOf("ffd37f"), Color.valueOf("eab678"), Color.valueOf("d4816b"))
Team.crux = Team.new(
	2,
	"crux",
	Color.valueOf("f25555"),
	Color.valueOf("fc8e6c"),
	Color.valueOf("f25555"),
	Color.valueOf("a04553")
)
Team.malis = Team.new(
	3,
	"malis",
	Color.valueOf("a27ce5"),
	Color.valueOf("c7a4f5"),
	Color.valueOf("896fd6"),
	Color.valueOf("504cba")
)
-- TODO temporarily no palettes for these teams.
Team.green = Team.new(4, "green", Color.valueOf("54d67d"))
Team.blue = Team.new(5, "blue", Color.valueOf("6c87fd"))
-- yes, it looks very similar to crux, you're not supposed to use this team for block regions anyway
Team.neoplastic = Team.new(6, "neoplastic", Color.valueOf("e05438"))

do
	local s0hi, s0lo = Mathf.rand:getState(0)
	local s1hi, s1lo = Mathf.rand:getState(1)
	Mathf.rand:setSeed(8)
	-- fix random seed shift caused by new team
	for _ = 0, 2 do
		Mathf.random()
	end
	-- create the whole 256 placeholder teams
	for i = 7, 255 do
		local h = f32(360 * Mathf.random())
		local s = f32(100 * Mathf.random(f32(0.4), 1))
		local v = f32(100 * Mathf.random(f32(0.6), 1))
		Team.new(i, "team#" .. i, Color.HSVtoRGB(h, s, v, 1))
	end
	Mathf.rand:setState(s0hi, s0lo, s1hi, s1lo)

	Team.neoplastic.ignoreUnitCap = true
end

return Team
