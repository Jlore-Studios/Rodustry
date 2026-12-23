--!strict
--!native
-- Rodustry: derived from Mindustry core/src/mindustry/logic/LVar.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: syncTime is a tick count, as the core has no clock.

-- A variable of a logic program: a number (numval) or, while isobj is set, an object (objval, null when it holds none).
-- objval keeps its Java object as the port holds it: a string, content, a building, a unit, a team, an enum constant.
--
-- The translation: set(LVar) keeps its name. A constructor's id and constant are optional arguments. `instanceof
-- Building` walks the class chain to entities/Building.
local Num = require("../java/Num")
local Obj = require("../java/Obj")
local Team = require("../game/Team")
local World = require("../core/World")

-- Num.f32, inlined here.
local function f32(x: number): number
	return vector.create(x, 0, 0).x
end

local LVar = {}
LVar.__index = LVar

type Fields = {
	name: string,
	id: number,
	isobj: boolean,
	constant: boolean,
	objval: any,
	numval: number,
	-- When this was last synced; used in the sync instruction. Upstream's is a ms timestamp, 0 for never.
	syncTime: number,
}

export type LVar = typeof(setmetatable({} :: Fields, LVar))

function LVar.new(name: string, id: number?, constant: boolean?): LVar
	return setmetatable(
		{
			name = name,
			id = id or -1,
			isobj = false,
			constant = constant or false,
			objval = nil,
			numval = 0,
			syncTime = -math.huge,
		} :: Fields,
		LVar
	)
end

local function invalid(d: number): boolean
	-- NaN for NaN and for both infinities, and 0 for the rest.
	return d - d ~= 0
end
LVar.invalid = invalid

-- Whether a class is Building or one below it, for each that was asked about.
local buildingClasses: { [any]: boolean } = {}

-- Java's `x instanceof Building`.
function LVar.isBuilding(x: any): boolean
	if type(x) ~= "table" then
		return false
	end
	local class: any = getmetatable(x)
	if class == nil then
		return false
	end
	local known = buildingClasses[class]
	if known == nil then
		known = Obj.instanceOf(x, (require :: any)("../entities/Building"))
		buildingClasses[class] = known
	end
	return known
end

function LVar.building(self: LVar): any
	return if self.isobj and LVar.isBuilding(self.objval) then self.objval else nil
end

function LVar.obj(self: LVar): any
	return if self.isobj then self.objval else nil
end

function LVar.team(self: LVar): any
	if self.isobj then
		return if Obj.instanceOf(self.objval, Team) then self.objval else nil
	else
		local t = Num.toInt(self.numval)
		if t < 0 or t >= #Team.all then
			return nil
		end
		return Team.all[t + 1]
	end
end

function LVar.bool(self: LVar): boolean
	if self.isobj then
		return self.objval ~= nil
	end
	return math.abs(self.numval) >= 0.00001
end

function LVar.num(self: LVar): number
	if self.isobj then
		return if self.objval ~= nil then 1 else 0
	end
	return if invalid(self.numval) then 0 else self.numval
end

-- Get num value from variable, convert null to NaN to handle it differently in some instructions
function LVar.numOrNan(self: LVar): number
	if self.isobj then
		return if self.objval ~= nil then 1 else 0 / 0
	end
	return if invalid(self.numval) then 0 else self.numval
end

function LVar.numf(self: LVar): number
	if self.isobj then
		return if self.objval ~= nil then 1 else 0
	end
	return if invalid(self.numval) then 0 else f32(self.numval)
end

-- Returns the float number converted from tile (logic) to world coordinates
function LVar.numfWorld(self: LVar): number
	return World.unconv(self:numf())
end

-- Get float value from variable, convert null to NaN to handle it differently in some instructions
function LVar.numfOrNan(self: LVar): number
	if self.isobj then
		return if self.objval ~= nil then 1 else 0 / 0
	end
	return if invalid(self.numval) then 0 else f32(self.numval)
end

function LVar.numi(self: LVar): number
	return Num.toInt(self:num())
end

function LVar.setbool(self: LVar, value: boolean)
	self:setnum(if value then 1 else 0)
end

function LVar.setnum(self: LVar, value: number)
	if self.constant then
		return
	end
	if invalid(value) then
		self.objval = nil
		self.isobj = true
	else
		self.numval = value
		self.objval = nil
		self.isobj = false
	end
end

function LVar.setobj(self: LVar, value: any)
	if self.constant then
		return
	end
	self.objval = value
	self.isobj = true
end

function LVar.setconst(self: LVar, value: any)
	self.objval = value
	self.isobj = true
end

function LVar.setlink(self: LVar, value: any)
	self.isobj = true
	if value == nil then
		self.objval = nil
		self.constant = false --convert a former linked block into a regular variable
	else
		self.objval = value
		self.constant = true --make this variable a linked block
	end
end

function LVar.set(self: LVar, other: LVar)
	self.isobj = other.isobj
	-- Setting a non-numeric value to @counter must preserve its numeric field
	if self.isobj then
		self.objval = other.objval
	else
		self.numval = if invalid(other.numval) then 0 else other.numval
	end
end

function LVar.toString(self: LVar): string
	return self.name
		.. ": "
		.. (if self.isobj then Obj.toString(self.objval) else Num.doubleToString(self.numval))
		.. (if self.constant then " [const]" else "")
end
LVar.__tostring = LVar.toString

return LVar
