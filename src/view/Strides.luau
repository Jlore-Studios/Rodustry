--!strict
-- Rodustry: original file (GPL-3.0).
-- What is under the body of a mech or of an insect, as one sprite. A mech has two legs, a base over them and a soft shadow over that. An insect has
-- a foot, two segments, a joint and shadows for each of its legs, some 22 sprites for an atrax. All are parts for Roblox to move and to draw, and in a
-- crowd they are most of what there is.
--
-- But what a mech's look like goes by one number, how far it is in its step (MechComp.walkExtend), and turns with baseRotation. So a type has
-- a sheet: upstream's own drawMech and drawUnitSoftShadow draw it at STEPS places of its step, once, and that is painted into an image (Sheets).
-- The draw list then gets the cell of that image for where the mech is in its step (Pictures).
--
-- An insect's feet stay where they stand, so there is no one number for them. But one that walks straight on does the same again after each round of
-- its groups of legs (LegsComp.update): the sheet has that round, by how far it has walked. So where many are in view (MANY), their feet turn
-- with them, and glide a little where they turn or are pushed. Few of them keep their own legs.
--
-- One that has something else to show draws its legs itself: one that drowns, and a mech that hovers or stands in what is liquid. Only its hit isn't
-- shown by the legs, which flash white upstream: its body does.
--
-- A type gets its sheet once it was drawn some times, a little of it in each frame (Threads.beside). Until then, and where the pixels of its
-- sprites can't be had, it draws itself.
local Color = require("../core/arc/graphics/Color") :: any
local Draw = require("../core/arc/graphics/g2d/Draw") :: any
local Leg = require("../core/entities/Leg") :: any
local LegsComp = require("../core/entities/comp/LegsComp") :: any
local MechComp = require("../core/entities/comp/MechComp") :: any
local Num = require("../core/java/Num")
local Sheets = require("./Sheets")
local Threads = require("../core/arc/util/Threads") :: any
local Time = require("../core/arc/util/Time") :: any
local Treads = require("./Treads")
local UnitType = require("../core/type/UnitType") :: any
local Vec2 = require("../core/arc/math/geom/Vec2") :: any

local floor, ceil, min = math.floor, math.ceil, math.min

local Strides = {}
Strides.__index = Strides

-- How many places of a step have a picture. A dagger's takes some 32 ticks, and an atrax' round 26.
local STEPS = 32
Strides.STEPS = STEPS
-- How far a cell goes to each side at most: what is larger draws itself. A scepter's or a reign's sheet would be 5 MB or more, and they never
-- come in crowds. An arkyid's legs would be a blur.
local MECH, INSECT = 21, 42
-- How often a type is drawn before it has a sheet.
local WORTH = 60
-- How many insects of a type a picture has for them to have the sheet's legs, and how few for them to have their own again.
local MANY, FEW = 4, 3
Strides.MANY, Strides.FEW = MANY, FEW
-- How many rounds one walks before its legs do the same in each.
local ROUNDS = 4

local WHITE, CLEAR = Color.whiteFloatBits, Color.clearFloatBits

type Kind = Sheets.Asked & {
	-- What it goes by (looks).
	look: { any },
	insect: boolean,
	-- Whether its type can have a sheet at all.
	able: boolean,
	-- How far one walks in a round (walkTime or totalLength).
	period: number,
	-- How many there were until now in the picture that this was last looked at in, and whether there were many in the last one.
	count: number,
	many: boolean,
}

export type Strides = typeof(setmetatable(
	{} :: { sheets: Sheets.Sheets, kinds: { [any]: Kind }, picture: number },
	Strides
))

function Strides.new(sheets: Sheets.Sheets): Strides
	return setmetatable({ sheets = sheets, kinds = {} :: { [any]: Kind }, picture = 0 }, Strides)
end

-- Before each picture.
function Strides.begin(self: Strides)
	self.picture += 1
	self.sheets.picture = self.picture
end

-- What a type's sheet goes by. It is made again when one of these is another.
local function looks(kind: any, insect: boolean): { any }
	local all: { any } = {
		kind.legRegion,
		kind.baseRegion,
		kind.softShadowRegion,
		kind.region,
		kind.softShadowScl,
		Draw.sclField,
	}
	local more: { any } = if insect
		then {
			kind.footRegion,
			kind.legBaseRegion,
			kind.jointRegion,
			kind.baseJointRegion,
			kind.legCount,
			kind.legLength,
			kind.legGroupSize,
			kind.legMoveSpace,
			kind.legPairOffset,
			kind.legLengthScl,
			kind.legBaseOffset,
			kind.legExtension,
			kind.legForwardScl,
			kind.legMinLength,
			kind.legMaxLength,
			kind.legSpeed,
			kind.legStraightness,
			kind.legStraightLength,
			kind.baseLegStraightness,
			kind.legBaseUnder,
			kind.flipBackLegs,
			kind.flipLegSide,
			kind.speed,
		}
		else { kind.mechStride, kind.mechSideSway, kind.mechFrontSway, kind.mechLegColor:rgba8888() }
	table.move(more, 1, #more, #all + 1, all)
	return all
end

local function same(one: { any }, other: { any }): boolean
	for i, value in one do
		if value ~= other[i] then
			return false
		end
	end
	return true
end

-- A unit that stands where a sheet has it: at the middle of the world, turned upward so that a mech's sprites are upright.
local function standIn(kind: any): any
	local unit = {
		type = kind,
		x = 0,
		y = 0,
		elevation = 0,
		hitTime = 0,
		healTime = 0,
		drownTime = 0,
		baseRotation = 90,
		rotation = 90,
	}
	function unit.isFlying(): boolean
		return false
	end
	function unit.getX(): number
		return 0
	end
	unit.getY = unit.getX
	function unit.floorOn(): any
		return {
			isLiquid = false,
			isDeep = function(): boolean
				return false
			end,
		}
	end
	return unit
end

local sway = Vec2.new()

type Cells = { { Sheets.Piece } }

-- What a type of mech draws at each of so many places of its step, or nil if a sheet can't have it, and how long its step is. shade: how much of its
-- shadow it has, 1 for all, nil for none. swayed hears where its body is at each of them, turned upward.
local function mechs(
	sheets: Sheets.Sheets,
	kind: any,
	steps: number,
	shade: number?,
	swayed: ((step: number, x: number, y: number) -> ())?
): (Cells?, number)
	local cells: Cells = {}
	local mech, period = standIn(kind), kind.mechStride * 4
	mech.walkExtend = MechComp.walkExtend
	for step = 0, steps - 1 do
		mech.walkTime = Num.f32((step + 0.5) / steps * period)
		local pieces = sheets:draw(function()
			kind:drawMech(mech)
			kind:sway(mech, sway)
			if shade ~= nil then
				kind:drawUnitSoftShadow(sway.x, sway.y, 90, shade)
			end
		end)
		if pieces == nil then
			return nil, 0
		end
		if swayed ~= nil then
			swayed(step, sway.x, sway.y)
		end
		cells[step + 1] = pieces
		Threads.rest()
	end
	return cells, period
end

-- The same of a type of insect: what it draws at each place of a round, once it has walked straight on for some, and how long that is.
local function insects(sheets: Sheets.Sheets, kind: any, steps: number, shade: number?): (Cells?, number)
	local unit = standIn(kind)
	unit.legs, unit.curMoveOffset = {}, Vec2.new()
	unit.totalLength, unit.moveSpace, unit.speedMultiplier = 0, 0, 1
	unit.deltaX, unit.deltaY = 0, 0
	unit.legOffset, unit.legAngle, unit.defaultLegAngle =
		LegsComp.legOffset, LegsComp.legAngle, LegsComp.defaultLegAngle
	-- Its steps make no dust, no sound and no damage.
	unit.disarmed = true
	function unit.inFogTo(): boolean
		return true
	end
	function unit.moving(): boolean
		return true
	end
	-- As resetLegs puts them, which asks for a random number too.
	for i = 1, kind.legCount do
		unit.legs[i] = Leg.new()
	end
	for i, leg in unit.legs do
		local angle, offset = unit:legAngle(i - 1), unit:legOffset(Vec2.new(), i - 1)
		leg.joint:trns(angle, Num.f32(kind.legLength / 2)):add(offset)
		leg.base:trns(angle, kind.legLength):add(offset)
	end

	-- It stays at the middle, and what it stands on goes by.
	local function walk(far: number, ticks: number)
		unit.deltaY = Num.f32(far)
		for _, leg in unit.legs do
			leg.base.y -= far
			leg.joint.y -= far
		end
		local delta = Time.delta
		Time.delta = ticks
		local ok, fault = pcall(LegsComp.update, unit)
		Time.delta = delta
		if not ok then
			error(fault, 0)
		end
	end
	-- moveSpace is worked out there.
	walk(0, 0)
	local div = math.max(Num.idiv(kind.legCount, kind.legGroupSize), 2)
	local period = unit.moveSpace * div
	if not (period > 0 and period < math.huge and kind.speed > 0) then
		return nil, 0
	end
	unit.totalLength = 0
	-- A tick at a time, or shorter where that is more than half a cell.
	local ticks = period / kind.speed
	local parts = 2 * ceil(ticks / steps / 2)
	local cells: Cells = {}
	for n = 1, ROUNDS * steps * parts do
		walk(period / steps / parts, ticks / steps / parts)
		-- In the middle of a cell.
		if n > (ROUNDS - 1) * steps * parts and n % parts == parts // 2 then
			for _, leg in unit.legs do
				-- A lifted foot's shadow doesn't turn with the insect.
				leg.moving = false
			end
			local pieces = sheets:draw(function()
				kind:drawLegs(unit)
				if shade ~= nil then
					kind:drawUnitSoftShadow(0, 0, 90, shade)
				end
			end)
			if pieces == nil then
				return nil, 0
			end
			table.insert(cells, pieces)
		end
		Threads.rest()
	end
	return cells, period
end

Strides.mechs, Strides.insects = mechs, insects

-- Has a type's sheet made, if it can have one. It takes some hundredths of a second, so it runs beside the frames.
local function ask(self: Strides, its: Kind, kind: any)
	local cells: Cells?, period
	if its.insect then
		cells, period = insects(self.sheets, kind, STEPS, 1)
	else
		cells, period = mechs(self.sheets, kind, STEPS, 1)
	end
	if cells == nil or self.kinds[kind] ~= its then
		return
	end
	its.period = period
	self.sheets:bake(cells, if its.insect then INSECT else MECH, "\0stride", its)
end

-- Has it made when it is its turn.
local function order(self: Strides, its: Kind, kind: any)
	its.asked = true
	Threads.beside(
		function()
			ask(self, its, kind)
		end,
		Sheets.SHARE,
		function(): number
			return self.sheets:worth(its)
		end
	)
end

-- Whether units of a type can have a sheet at all.
local function able(kind: any, insect: boolean): boolean
	return kind.drawUnitSoftShadow == UnitType.drawUnitSoftShadow
		and kind.drawSoftShadow
		and not kind.squareShape
		and kind.legRegion:found()
		and (
			if insect
				then kind.drawLegs == UnitType.drawLegs and kind.legCount > 0 and kind.legGroupSize > 0
				else kind.drawMech == UnitType.drawMech
					and kind.sway == UnitType.sway
					and kind.mechStride > 0
					and kind.baseRegion:found()
		)
end

-- What is known of a type, as it is in this picture.
local function kindOf(self: Strides, kind: any, insect: boolean): Kind
	local its = self.kinds[kind]
	if its == nil or its.insect ~= insect or not same(its.look, looks(kind, insect)) then
		if its ~= nil then
			self.sheets:free(its)
		end
		its = {
			look = looks(kind, insect),
			insect = insect,
			able = able(kind, insect),
			drawn = 0,
			asked = false,
			pixels = 0,
			sheet = nil,
			-- A mech has two legs, a base and a shadow. A leg of an insect has a joint, a foot, a shadow and two parts.
			saves = if insect then 5 * kind.legCount + 1 else 3,
			last = 0,
			early = nil,
			wanted = 0,
			period = 0,
			picture = self.picture,
			count = 0,
			many = not insect,
		} :: Kind
		self.kinds[kind] = its
	end
	if insect then
		its.many = its.count >= if its.many then FEW else MANY
		-- Nobody was drawn in the last picture.
		if self.picture - its.picture > 1 then
			its.many = false
		end
	end
	its.picture, its.last, its.count = self.picture, its.count, 0
	return its
end

-- Has a type's sheet made that nobody has seen yet, as the nth of those, if it can have one. Whether it asked for one now.
function Strides.prepare(self: Strides, kind: any, insect: boolean, nth: number): boolean
	local its = self.kinds[kind] or kindOf(self, kind, insect)
	its.wanted = self.picture
	if its.asked or not its.able or its.insect ~= insect then
		return false
	end
	its.early = nth
	order(self, its, kind)
	return true
end

-- What a crowd's legs are drawn from in this picture (Pictures.join): what is known of a type, if all of its units on dry ground have their
-- legs from its sheet.
function Strides.crowd(self: Strides, kind: any, insect: boolean): Kind?
	local its = self.kinds[kind]
	if its == nil or its.picture ~= self.picture then
		its = kindOf(self, kind, insect)
	end
	return if its.insect == insect and its.able and its.many and its.sheet ~= nil then its else nil
end

-- Whether the legs of a type are to have a sheet, as Bodies.awaits.
function Strides.awaits(self: Strides, kind: any, insect: boolean): boolean?
	local its = self.kinds[kind]
	if its == nil or its.picture ~= self.picture then
		its = kindOf(self, kind, insect)
	end
	if not its.able or not (its.many or its.last == 0) then
		return nil
	end
	return its.many and its.sheet ~= nil
end

-- The sheet of what is under a unit's body, if it is to be one of its cells in this picture, and what is known of its type. It counts the unit, and has the
-- sheet made if there are enough of them.
function Strides.of(self: Strides, unit: any): (Sheets.Sheet?, Kind?)
	local kind = unit.type
	local insect = unit.legs ~= nil
	local its = self.kinds[kind]
	if its == nil or its.picture ~= self.picture then
		its = kindOf(self, kind, insect)
	end
	if not its.able then
		return nil
	end
	its.count += 1
	if not its.many or unit.drownTime > 0 or not insect and (unit.elevation ~= 0 or unit:floorOn().isLiquid) then
		return nil
	end
	local sheet = its.sheet
	if sheet == nil then
		its.drawn += 1
		if its.drawn >= WORTH then
			its.early = nil
			if not its.asked then
				order(self, its, kind)
			end
		end
	end
	return sheet, its
end

-- Draws what is under a unit's body, its soft shadow too, as one sprite on the list's layer. False if it has to draw that itself.
function Strides.again(self: Strides, list: any, unit: any): boolean
	local sheet, its = self:of(unit)
	if sheet == nil or its == nil then
		return false
	end
	local insect = its.insect
	if insect then
		Treads.sheeted(unit)
	end
	local period = its.period
	local step = floor((if insect then unit.totalLength else unit.walkTime) % period / period * STEPS)
	local reach = sheet.reach
	list.colorPacked, list.mixColorPacked = WHITE, CLEAR
	list:cell(
		sheet.regions[min(step, STEPS - 1) + 1],
		unit.x - reach,
		unit.y - reach,
		reach,
		reach,
		reach * 2,
		reach * 2,
		unit.baseRotation - 90,
		WHITE
	)
	return true
end

return Strides
