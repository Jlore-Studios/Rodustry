--!strict
-- Rodustry: original file (GPL-3.0).
-- The body of a unit in a crowd as one sprite: its outline, its body, its cell and its weapons, which are six for a dagger and as many labels of a
-- SurfaceGui (Pictures). In a crowd a great part of the units shoot at any time, so that their weapons move, and are hurt, so that their cells pulse.
--
-- A body whose weapons don't turn looks the same but for how far each weapon is drawn back. So a type has a sheet for each team that it is
-- in, with a cell for some places of its weapons (LEVELS), painted from what upstream's own methods draw (Sheets). Two more cells for each have
-- the shape of its cells and that of all of it, in white, but for its cells, which are in the team's color in a flash too. That one goes over it in
-- the color of a hit's flash. Over both goes the other, in black, as far as its health has darkened the cells (UnitType.cellColor): black over a color
-- is what that color comes to on its way to black.
--
-- Where few of a type and team are in view, its units keep their pictures, which have every place of a weapon. So does one whose engines run, that
-- drowns, or whose weapons turn, glow or lie on a layer of their own.
local Color = require("../core/arc/graphics/Color") :: any
local Core = require("../core/arc/Core") :: any
local Draw = require("../core/arc/graphics/g2d/Draw") :: any
local Mathf = require("../core/arc/math/Mathf")
local Num = require("../core/java/Num")
local Sheets = require("./Sheets")
local Threads = require("../core/arc/util/Threads") :: any
local Time = require("../core/arc/util/Time") :: any
local UnitType = require("../core/type/UnitType") :: any

local floor, ceil, max, min = math.floor, math.ceil, math.max, math.min
local f32 = Num.f32

local Bodies = {}
Bodies.__index = Bodies

-- How far a cell goes to each side at most.
local FURTHEST = 20
-- How often a type is drawn in a crowd before it has a sheet.
local WORTH = 60
-- How many of a type and team a picture has for them to be cells, and how few for them to be pictures again.
local MANY, FEW = 4, 3
Bodies.MANY, Bodies.FEW = MANY, FEW
-- How far a weapon goes from one of its places to the next at most, in units, and how many places it has at most.
local APART, LEVELS = 1, 4
-- How many combinations of places a sheet has at most.
local MOST = 16
-- What each has: the body, its cells' shape and all of its shape.
local KINDS = 3
Bodies.KINDS = KINDS

local WHITE, CLEAR = Color.whiteFloatBits, Color.clearFloatBits
-- As a piece has it: white, mixed all over.
local ALL_WHITE, ALL_BLACK = 0xfeffffff, 0xfe000000

type Its = Sheets.Asked & {
	look: { any },
	-- How many places each weapon has, by its number, or nil if there is no sheet of this type.
	levels: { number }?,
	count: number,
	many: boolean,
}

export type Bodies = typeof(setmetatable(
	{} :: { sheets: Sheets.Sheets, kinds: { [any]: { [any]: Its } }, picture: number },
	Bodies
))

function Bodies.new(sheets: Sheets.Sheets): Bodies
	return setmetatable({ sheets = sheets, kinds = {} :: any, picture = 0 }, Bodies)
end

-- Before each picture.
function Bodies.begin(self: Bodies)
	self.picture += 1
	self.sheets.picture = self.picture
end

-- What a sheet goes by. It is made again when one of these is another.
local function looks(kind: any, team: any): { any }
	local all: { any } = {
		kind.region,
		kind.outlineRegion,
		kind.cellRegion,
		kind.drawBody,
		kind.drawCell,
		kind.outlineColor:rgba8888(),
		team.color:rgba8888(),
		Draw.sclField,
		kind.weapons.size,
	}
	for _, weapon in kind.weapons do
		for _, value in
			{
				weapon.region,
				weapon.outlineRegion,
				weapon.cellRegion or false,
				weapon.x,
				weapon.y,
				weapon.recoil,
				weapon.recoilPow,
				weapon.baseRotation,
				weapon.flipSprite,
				weapon.top,
				weapon.shadow,
			}
		do
			table.insert(all, value)
		end
	end
	return all
end

local function same(one: { any }, other: { any }): boolean
	for i, value in one do
		if value ~= other[i] then
			return false
		end
	end
	return #one == #other
end

-- How many places each weapon of a type has, or nil if a sheet can't have it.
local function levelsOf(kind: any): { number }?
	if kind.cellColor ~= UnitType.cellColor or not kind.drawBody or not kind.region:found() then
		return nil
	end
	local levels: { number }, all = {}, 1
	for _, weapon in kind.weapons do
		if
			weapon.rotate
			or weapon.layerOffset ~= 0
			or weapon.shadow > 0
			or (weapon.heatRegion ~= nil and weapon.heatRegion:found())
		then
			return nil
		end
		-- One without a sprite is nowhere.
		local seen = weapon.region:found() and weapon.recoil ~= 0
		local count = if seen then min(LEVELS, max(ceil(math.abs(weapon.recoil) / APART), 2) + 1) else 1
		table.insert(levels, count)
		all *= count
	end
	return if all <= MOST then levels else nil
end

-- How far a weapon is drawn back, from 0 to 1 (Weapon.draw).
local function back(weapon: any, recoil: number): number
	return if weapon.recoilPow == 1 then recoil else Mathf.pow(recoil, weapon.recoilPow)
end

-- A unit of a type and a team as a sheet has it: at the middle of the world, turned upward so that its sprites are upright, with its weapons at rest.
local function standIn(kind: any, team: any): any
	local mounts = {}
	for i = 0, kind.weapons.size - 1 do
		mounts[i + 1] = {
			weapon = kind.weapons:get(i),
			rotation = 0,
			recoil = 0,
			heat = 0,
			warmup = 0,
			reload = 0,
			smoothReload = 0,
			charge = 0,
		}
	end
	return {
		type = kind,
		team = team,
		mounts = mounts,
		components = {},
		x = 0,
		y = 0,
		rotation = 90,
		hitTime = 0,
		healTime = 0,
		drownTime = 0,
		healthf = function(): number
			return 1
		end,
	}
end

-- What it draws, or nil if no sheet can have it. flies: with its engines, and so much of its soft shadow.
local function drawn(sheets: Sheets.Sheets, unit: any, flies: number?): { Sheets.Piece }?
	local kind = unit.type
	return sheets:draw(function()
		-- As UnitType.draw has them.
		if flies ~= nil and kind.drawSoftShadow then
			kind:drawUnitSoftShadow(0, 0, 90, flies)
		end
		kind:drawOutline(unit)
		kind:drawWeaponOutlines(unit)
		if flies ~= nil and kind.engines.size > 0 then
			-- Halfway between their smallest and their largest.
			local now = Time.time
			Time.time = 0
			kind:drawEngines(unit)
			Time.time = now
		end
		kind:drawUnitBody(unit)
		if kind.drawCell then
			kind:drawUnitCell(unit)
		end
		kind:drawWeapons(unit)
	end)
end

-- What a body at rest is drawn from, for Wholes: of one that flies with all that goes along with it, but for the shadow that it casts, and so much of
-- its soft one.
function Bodies.rest(sheets: Sheets.Sheets, kind: any, team: any, flies: number?): { Sheets.Piece }?
	local unit = standIn(kind, team)
	unit.elevation = if flies ~= nil then 1 else 0
	return drawn(sheets, unit, flies)
end

-- Has a type's sheet made for a team. `cells` are the textures of its cells.
local function ask(self: Bodies, its: Its, kind: any, team: any, cells: { [any]: boolean })
	local levels = its.levels :: { number }
	local unit, all = standIn(kind, team), 1
	local mounts = unit.mounts
	for _, count in levels do
		all *= count
	end
	local painted: { { Sheets.Piece } }, masks: { [number]: boolean } = {}, {}
	for state = 0, all - 1 do
		local left = state
		for i, mount in mounts do
			local count = levels[i]
			if count > 1 then
				local far = left % count / (count - 1)
				mount.recoil = if far <= 0 then 0 else far ^ (1 / mount.weapon.recoilPow)
			end
			left //= count
		end
		local pieces = drawn(self.sheets, unit)
		if pieces == nil then
			return
		end
		local shape: { Sheets.Piece }, whole: { Sheets.Piece } = {}, {}
		for _, piece in pieces do
			local white, mask = table.clone(piece), table.clone(piece)
			white.mix = ALL_WHITE
			-- What is over a cell hides it from its shape too.
			mask.mix = if cells[piece.region.texture] then ALL_WHITE else ALL_BLACK
			mask.color = bit32.bor(mask.color, 0xffffff)
			table.insert(whole, white)
			table.insert(shape, mask)
		end
		table.insert(painted, pieces)
		table.insert(painted, shape)
		masks[#painted] = true
		table.insert(painted, whole)
		Threads.rest()
	end
	local ofTeams = self.kinds[kind]
	if ofTeams == nil or ofTeams[team] ~= its then
		return
	end
	self.sheets:bake(painted, FURTHEST, "\0body", its, masks)
end

-- Has the sheet made when it is its turn. It takes some hundredths of a second, so it runs beside the frames.
local function order(self: Bodies, its: Its, kind: any, team: any, cells: { [any]: boolean })
	its.asked = true
	Threads.beside(
		function()
			ask(self, its, kind, team, cells)
		end,
		Sheets.SHARE,
		function(): number
			return self.sheets:worth(its)
		end
	)
end

-- What is known of a type in a team, as it is in this picture.
local function itsOf(self: Bodies, kind: any, team: any): Its
	local ofTeams = self.kinds[kind] or {}
	self.kinds[kind] = ofTeams
	local known: Its? = ofTeams[team]
	local look = looks(kind, team)
	local its: Its
	if known ~= nil and same(known.look, look) then
		its = known
	else
		if known ~= nil then
			self.sheets:free(known)
		end
		its = {
			look = look,
			levels = levelsOf(kind),
			drawn = 0,
			asked = false,
			pixels = 0,
			sheet = nil,
			-- Its outline, its cell, and each weapon with its outline.
			saves = 2 + 2 * kind.weapons.size,
			last = 0,
			early = nil,
			wanted = 0,
			picture = self.picture,
			count = 0,
			many = false,
		} :: Its
		ofTeams[team] = its
	end
	its.many = its.count >= (if its.many then FEW else MANY) and self.picture - its.picture <= 1
	its.picture, its.last, its.count = self.picture, its.count, 0
	return its
end

-- Has the sheet of a type and team made that nobody has seen yet, as the nth of those, if it can have one. Whether it asked for one now.
function Bodies.prepare(self: Bodies, kind: any, team: any, cells: { [any]: boolean }, nth: number): boolean
	local ofTeams = self.kinds[kind]
	local known: Its? = if ofTeams ~= nil then ofTeams[team] else nil
	local its: Its = known or itsOf(self, kind, team)
	its.wanted = self.picture
	if its.asked or its.levels == nil then
		return false
	end
	its.early = nth
	order(self, its, kind, team, cells)
	return true
end

-- What a crowd's bodies are drawn from in this picture (Pictures.join): what is known of a type in a team, if its units are cells of its sheet.
function Bodies.crowd(self: Bodies, kind: any, team: any): Its?
	local ofTeams = self.kinds[kind]
	local its: Its? = if ofTeams ~= nil then ofTeams[team] else nil
	if its == nil or its.picture ~= self.picture then
		its = itsOf(self, kind, team)
	end
	return if (its :: Its).many and (its :: Its).sheet ~= nil then its else nil
end

-- What is known of a type in a team now, for Wholes: the same table until it looks otherwise.
function Bodies.known(self: Bodies, kind: any, team: any): Its
	local ofTeams = self.kinds[kind]
	local its: Its? = if ofTeams ~= nil then ofTeams[team] else nil
	if its == nil or its.picture ~= self.picture then
		its = itsOf(self, kind, team)
	end
	return its :: Its
end

-- Whether a type's bodies in a team are to have a sheet, going by what the last picture had of them: true if it is there, false if it is to
-- come, and nil if there will be none.
function Bodies.awaits(self: Bodies, kind: any, team: any): boolean?
	local ofTeams = self.kinds[kind]
	local its: Its? = if ofTeams ~= nil then ofTeams[team] else nil
	if its == nil or its.picture ~= self.picture then
		its = itsOf(self, kind, team)
	end
	local own = its :: Its
	if own.levels == nil or not (own.many or own.last == 0) then
		return nil
	end
	return own.many and own.sheet ~= nil
end

-- The sheet of a unit's body, if it is to be one of its cells in this picture. `cells` are the textures of its type's cells.
function Bodies.of(self: Bodies, unit: any, cells: { [any]: boolean }): Sheets.Sheet?
	local kind, team = unit.type, unit.team
	local ofTeams = self.kinds[kind]
	local known: Its? = if ofTeams ~= nil then ofTeams[team] else nil
	local its: Its = if known ~= nil and known.picture == self.picture then known else itsOf(self, kind, team)
	if its.levels == nil then
		return nil
	end
	its.count += 1
	if not its.many or unit.drownTime > 0 then
		return nil
	end
	if its.sheet == nil then
		its.drawn += 1
		if its.drawn >= WORTH then
			its.early = nil
			if not its.asked then
				order(self, its, kind, team, cells)
			end
		end
	end
	return its.sheet
end

-- Draws a unit's body as a cell of its sheet (of), at x, y on the list's layer.
function Bodies.draw(self: Bodies, list: any, unit: any, sheet: Sheets.Sheet, x: number, y: number)
	local kind = unit.type
	local levels = self.kinds[kind][unit.team].levels :: { number }
	local state, times = 0, 1
	for i, mount in unit.mounts do
		local count = levels[i]
		if count > 1 then
			local far = back(mount.weapon, mount.recoil)
			state += min(count - 1, max(0, floor(far * (count - 1) + 0.5))) * times
			times *= count
		end
	end
	local reach, first, turn = sheet.reach, state * KINDS + 1, unit.rotation - 90
	local size = reach * 2
	list:cell(sheet.regions[first], x - reach, y - reach, reach, reach, size, size, turn, WHITE)
	if unit.hitTime > 0 or unit.healTime > 0 then
		kind:applyColor(unit)
		local flash = Core.batch.mixColorPacked
		list:cell(sheet.regions[first + 2], x - reach, y - reach, reach, reach, size, size, turn, flash)
	end
	local health = Mathf.clamp(unit:healthf())
	if health < 1 then
		-- As UnitType.cellColor.
		local bright = f32(health + Mathf.absin(Time.time, Num.max(f32(health * 5), 1), f32(1 - health)))
		if bright < 1 then
			local dark = Color.toFloatBits(0, 0, 0, 1 - bright)
			list:cell(sheet.regions[first + 1], x - reach, y - reach, reach, reach, size, size, turn, dark)
		end
	end
	list.colorPacked, list.mixColorPacked = WHITE, CLEAR
end

return Bodies
