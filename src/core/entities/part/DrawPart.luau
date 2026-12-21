--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/part/DrawPart.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: PartProgress and PartFunc are Luau functions; the nested classes are fields.

-- One animated piece of a weapon, turret or block sprite. Java's class is abstract: its draw has no body
-- there, and the subclasses' draws need the renderer, so each of theirs errors "not yet ported". What Java
-- defines here is whole: the fields, the empty load and getOutlines, and the nested PartParams (the values
-- a draw reads), PartMove (one extra motion) and PartProgress (a function from PartParams to a 0-to-1-ish
-- progress, with its combinators). The constructors' data and the progress functions are held to Java's by
-- drawers.json (tools/extract/Vectors.java), sampled bit for bit.
--
-- Where the port differs from Java:
--   - A PartProgress is a Luau function (CLAUDE.md, rule 3): progress.get(p) is progress(p), and the
--     interface's default methods are PartProgress functions that take the progress first
--     (PartProgress.inv(progress)), as Scaled's take self. getClamp's two forms are one, with the clamp
--     flag optional. The overloads split by their other argument's type: add and addPartProgress, mul and
--     mulPartProgress, curve (an offset and a duration) and curveInterp. sin's two forms differ only in
--     arity, so they are one function with an optional offset. PartFunc is a (number, number) -> number.
--   - PartMove's three constructors are one, told apart by how many numbers follow the progress.
--   - adopt is port-only, as DrawBlock.adopt is: it gives a content dump's plain part table its ported
--     class in a new table, its children, moves and childParam with it; a class not ported stays the table.
--     A dumped progress (a $lambda marker) stays that table, so the content check still compares it; a
--     hand-made part holds the function.
local Mathf = require("../../arc/math/Mathf")
local Num = require("../../java/Num")
local Seq = require("../../arc/struct/Seq")
local Time = require("../../arc/util/Time")

local f32 = Num.f32

local DrawPart = {}
DrawPart.__index = DrawPart

export type DrawPart = any
export type PartProgress = (any) -> number

-- Parameters for drawing a part in draw().
local PartParams = {}
PartParams.__index = PartParams

export type PartParams = any

function PartParams.construct(self: PartParams)
	self.warmup = 0
	self.reload = 0
	self.smoothReload = 0
	self.heat = 0
	self.recoil = 0
	self.life = 0
	self.charge = 0
	self.x = 0
	self.y = 0
	self.rotation = 0
	self.sideOverride = -1
	self.sideMultiplier = 1
end

function PartParams.new(): PartParams
	local self = setmetatable({}, PartParams)
	PartParams.construct(self)
	return self
end

function PartParams.set(
	self: PartParams,
	warmup: number,
	reload: number,
	smoothReload: number,
	heat: number,
	recoil: number,
	charge: number,
	x: number,
	y: number,
	rotation: number
): PartParams
	self.warmup = f32(warmup)
	self.reload = f32(reload)
	self.heat = f32(heat)
	self.recoil = f32(recoil)
	self.smoothReload = f32(smoothReload)
	self.charge = f32(charge)
	self.x = f32(x)
	self.y = f32(y)
	self.rotation = f32(rotation)
	self.sideOverride = -1
	self.life = 0
	self.sideMultiplier = 1
	return self
end

function PartParams.setRecoil(self: PartParams, recoils: number): PartParams
	self.recoil = f32(recoils)
	return self
end

function PartParams.instanceOf(x: any): boolean
	return getmetatable(x) == PartParams
end

DrawPart.PartParams = PartParams
DrawPart.params = PartParams.new()

-- The progress functions and their combinators, CompatFix's bodies included.
local PartProgress: { [string]: any } = {}

-- Reload of the weapon - 1 right after shooting, 0 when ready to fire.
PartProgress.reload = function(p: PartParams): number
	return p.reload
end
-- Reload, but smoothed out, so there is no sudden jump between 0-1.
PartProgress.smoothReload = function(p: PartParams): number
	return p.smoothReload
end
-- Weapon warmup, 0 when not firing, 1 when actively shooting. Not equivalent to heat.
PartProgress.warmup = function(p: PartParams): number
	return p.warmup
end
-- Weapon charge, 0 when beginning to charge, 1 when finished.
PartProgress.charge = function(p: PartParams): number
	return p.charge
end
-- Weapon recoil with no curve applied.
PartProgress.recoil = function(p: PartParams): number
	return p.recoil
end
-- Weapon heat, 1 when just fired, 0 when it has cooled down (duration depends on weapon).
PartProgress.heat = function(p: PartParams): number
	return p.heat
end
-- Lifetime fraction, 0 to 1. Only for missiles.
PartProgress.life = function(p: PartParams): number
	return p.life
end
-- Current unscaled value of Time.time.
PartProgress.time = function(_p: PartParams): number
	return Time.time
end

function PartProgress.constant(value: number): PartProgress
	local held = f32(value)
	return function(_p: PartParams): number
		return held
	end
end

function PartProgress.getClamp(progress: PartProgress, p: PartParams, clamp: boolean?): number
	return if clamp == nil or clamp then Mathf.clamp(progress(p)) else progress(p)
end

function PartProgress.inv(progress: PartProgress): PartProgress
	return function(p: PartParams): number
		return f32(1 - progress(p))
	end
end

function PartProgress.slope(progress: PartProgress): PartProgress
	return function(p: PartParams): number
		return Mathf.slope(progress(p))
	end
end

function PartProgress.clamp(progress: PartProgress): PartProgress
	return function(p: PartParams): number
		return Mathf.clamp(progress(p))
	end
end

function PartProgress.add(progress: PartProgress, amount: number): PartProgress
	local by = f32(amount)
	return function(p: PartParams): number
		return f32(progress(p) + by)
	end
end

function PartProgress.addPartProgress(progress: PartProgress, other: PartProgress): PartProgress
	return function(p: PartParams): number
		return f32(progress(p) + other(p))
	end
end

function PartProgress.delay(progress: PartProgress, amount: number): PartProgress
	local by = f32(amount)
	return function(p: PartParams): number
		return f32(f32(progress(p) - by) / f32(1 - by))
	end
end

function PartProgress.curve(progress: PartProgress, offset: number, duration: number): PartProgress
	local from, span = f32(offset), f32(duration)
	return function(p: PartParams): number
		return f32(f32(progress(p) - from) / span)
	end
end

function PartProgress.sustain(progress: PartProgress, offset: number, grow: number, sustain: number): PartProgress
	local from, up, hold = f32(offset), f32(grow), f32(sustain)
	return function(p: PartParams): number
		local val = f32(progress(p) - from)
		return Num.min(f32(Num.max(val, 0) / up), f32(f32(f32(f32(up + hold) + up) - val) / up))
	end
end

function PartProgress.shorten(progress: PartProgress, amount: number): PartProgress
	local by = f32(amount)
	return function(p: PartParams): number
		return f32(progress(p) / f32(1 - by))
	end
end

function PartProgress.compress(progress: PartProgress, start: number, endAt: number): PartProgress
	local from, to = f32(start), f32(endAt)
	return function(p: PartParams): number
		return Mathf.curve(progress(p), from, to)
	end
end

function PartProgress.blend(progress: PartProgress, other: PartProgress, amount: number): PartProgress
	local by = f32(amount)
	return function(p: PartParams): number
		return Mathf.lerp(progress(p), other(p), by)
	end
end

function PartProgress.mulPartProgress(progress: PartProgress, other: PartProgress): PartProgress
	return function(p: PartParams): number
		return f32(progress(p) * other(p))
	end
end

function PartProgress.mul(progress: PartProgress, amount: number): PartProgress
	local by = f32(amount)
	return function(p: PartParams): number
		return f32(progress(p) * by)
	end
end

function PartProgress.min(progress: PartProgress, other: PartProgress): PartProgress
	return function(p: PartParams): number
		return Num.min(progress(p), other(p))
	end
end

-- sin(offset, scl, mag), or sin(scl, mag) with no offset.
function PartProgress.sin(progress: PartProgress, a: number, b: number, c: number?): PartProgress
	if c ~= nil then
		local offset, scl, mag = f32(a), f32(b), f32(c)
		return function(p: PartParams): number
			return f32(progress(p) + Mathf.sin(f32(Time.time + offset), scl, mag))
		end
	end
	local scl, mag = f32(a), f32(b)
	return function(p: PartParams): number
		return f32(progress(p) + Mathf.sin(scl, mag))
	end
end

function PartProgress.absin(progress: PartProgress, scl: number, mag: number): PartProgress
	local s, m = f32(scl), f32(mag)
	return function(p: PartParams): number
		return f32(progress(p) + Mathf.absin(s, m))
	end
end

function PartProgress.mod(progress: PartProgress, amount: number): PartProgress
	local by = f32(amount)
	return function(p: PartParams): number
		return Mathf.mod(progress(p), by)
	end
end

function PartProgress.loop(progress: PartProgress, span: number): PartProgress
	local by = f32(span)
	return function(p: PartParams): number
		return Mathf.mod(f32(progress(p) / by), 1)
	end
end

function PartProgress.apply(progress: PartProgress, other: PartProgress, func: (number, number) -> number): PartProgress
	return function(p: PartParams): number
		return func(progress(p), other(p))
	end
end

function PartProgress.curveInterp(progress: PartProgress, interp: (number) -> number): PartProgress
	return function(p: PartParams): number
		return interp(progress(p))
	end
end

DrawPart.PartProgress = PartProgress

-- One extra motion a RegionPart adds on top of its own.
local PartMove = {}
PartMove.__index = PartMove

export type PartMove = any

function PartMove.construct(
	self: PartMove,
	progress: PartProgress?,
	x: number?,
	y: number?,
	a: number?,
	b: number?,
	c: number?
)
	self.progress = PartProgress.warmup
	self.x = 0
	self.y = 0
	self.gx = 0
	self.gy = 0
	self.rot = 0

	if progress ~= nil then
		self.progress = progress
		self.x = f32(x :: number)
		self.y = f32(y :: number)
		if b == nil then
			self.rot = f32(a :: number)
		else
			self.gx = f32(a :: number)
			self.gy = f32(b)
			self.rot = f32(c :: number)
		end
	end
end

function PartMove.new(progress: PartProgress?, x: number?, y: number?, a: number?, b: number?, c: number?): PartMove
	local self = setmetatable({}, PartMove)
	PartMove.construct(self, progress, x, y, a, b, c)
	return self
end

function PartMove.instanceOf(x: any): boolean
	return getmetatable(x) == PartMove
end

DrawPart.PartMove = PartMove

function DrawPart.construct(self: DrawPart)
	-- If true, turret shading is used. Set up in unit/block init.
	self.turretShading = false
	-- If true, the layer is overridden to be under the weapon/turret itself.
	self.under = false
	-- For units, the index of the weapon this part gets its progress for.
	self.weaponIndex = 0
	-- Which recoil counter to use. < 0 to use base recoil.
	self.recoilIndex = -1
end

function DrawPart.new(): DrawPart
	local self = setmetatable({}, DrawPart)
	DrawPart.construct(self)
	return self
end

-- Java's is abstract: a part with no subclass draws nothing it can name. Each subclass's draw errors on
-- the renderer it needs, in its own module.
function DrawPart.draw(_self: DrawPart, _params: PartParams)
	error("DrawPart: not yet ported (abstract draw)", 2)
end

function DrawPart.load(_self: DrawPart, _name: string) end

function DrawPart.getOutlines(_self: DrawPart, _out: any) end

-- Whether a class table is DrawPart or extends it.
local function isPartClass(class: any): boolean
	local mt = class
	while mt ~= nil do
		if mt == DrawPart then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

local function adoptInto(value: any, class: any): any
	local out = setmetatable({}, class)
	for key, held in value do
		if type(key) ~= "string" or string.sub(key, 1, 1) ~= "$" then
			out[key] = held
		end
	end
	return out
end

function DrawPart.adopt(part: any): any
	if type(part) ~= "table" then
		return part
	end
	local out = part
	if type(part["$class"]) == "string" and getmetatable(part) == nil then
		local ContentData = (require :: any)("../../content/ContentData")
		local class = ContentData.module(part["$class"])
		if class == nil and part["$anon"] and part["$overrides"] ~= nil and #part["$overrides"] == 0 then
			class = ContentData.module(part["$extends"])
		end
		if class == nil or type(class.new) ~= "function" or not isPartClass(class) then
			return part
		end
		-- No construct: the dump holds every field the constructors set.
		out = adoptInto(part, class)
	elseif getmetatable(part) == nil then
		return part
	end
	if type(out.childParam) == "table" and getmetatable(out.childParam) == nil and out.childParam["$class"] ~= nil then
		out.childParam = adoptInto(out.childParam, PartParams)
	end
	if type(out.moves) == "table" then
		if Seq.instanceOf(out.moves) then
			for i = 0, out.moves.size - 1 do
				local move = out.moves:get(i)
				if type(move) == "table" and getmetatable(move) == nil and move["$class"] ~= nil then
					out.moves:set(i, adoptInto(move, PartMove))
				end
			end
		else
			for i, move in out.moves do
				if type(move) == "table" and getmetatable(move) == nil and move["$class"] ~= nil then
					out.moves[i] = adoptInto(move, PartMove)
				end
			end
		end
	end
	if type(out.children) == "table" then
		if Seq.instanceOf(out.children) then
			for i = 0, out.children.size - 1 do
				out.children:set(i, DrawPart.adopt(out.children:get(i)))
			end
		else
			for i, child in out.children do
				out.children[i] = DrawPart.adopt(child)
			end
		end
	end
	return out
end

-- Whether x is a DrawPart: its class, or a superclass of its class, is DrawPart.
function DrawPart.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == DrawPart then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return DrawPart
