--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/draw/DrawTurret.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: partial: the data, ammo parts, outlines and icons; the drawing needs rendering and load the atlas.

-- Extend to implement custom drawing behavior for a turret: a base, the turret sprite with its
-- liquid, top and heat regions, and DrawParts (its own, and one set per ammo type). Partial, each
-- missing path erroring "not yet ported": draw and the plan (rendering from their first region), and
-- load past its turret check (Core.atlas, before its parts load). A nil region is none found, as
-- everywhere here, so drawTurret skips each absent region and drawHeat returns cold or regionless,
-- as Java's do; getRegionsToOutline gathers its parts' outlines, then reads the block's generated
-- icons the way Java's does when a region is present. setAmmoParts takes its pairs as one array of
-- (content, Seq) alternates, each Seq copied out to an array as Java's toArray copies it.
local DrawBlock = require("./DrawBlock")
local Layer = require("../../graphics/Layer")
local Num = require("../../java/Num")
local ObjectMap = require("../../arc/struct/ObjectMap")
local Rand = require("../../arc/math/Rand")
local Seq = require("../../arc/struct/Seq")

local f32 = Num.f32

local DrawTurret = setmetatable({}, DrawBlock)
DrawTurret.__index = DrawTurret

export type DrawTurret = any

DrawTurret.rand = Rand.new()

local function notPorted(what: string): never
	error(`DrawTurret: not yet ported ({what})`, 3)
end

-- A part list as a plain array: a hand-made drawer's Seq, or the array a content build decoded.
local function partList(parts: any): { any }
	return if Seq.instanceOf(parts) then parts:toArray() else parts
end

function DrawTurret.construct(self: DrawTurret, basePrefix: string?)
	DrawBlock.construct(self)
	self.parts = Seq.new()
	self.ammoParts = ObjectMap.new()
	-- Prefix to use when loading base region.
	self.basePrefix = ""
	-- Overrides the liquid to draw in the liquid region.
	self.liquidDraw = nil
	self.turretLayer = Layer.turret
	self.shadowLayer = f32(Layer.turret - f32(0.5))
	self.heatLayer = Layer.turretHeat
	self.base = nil
	self.liquid = nil
	self.top = nil
	self.heat = nil
	self.preview = nil
	self.outline = nil

	if basePrefix ~= nil then
		self.basePrefix = basePrefix
	end
end

function DrawTurret.new(basePrefix: string?): DrawTurret
	local self = setmetatable({}, DrawTurret)
	DrawTurret.construct(self, basePrefix)
	return self
end

-- Format: { unlockableContent1, seq1, unlockableContent2, seq2... }
function DrawTurret.setAmmoParts(self: DrawTurret, objects: { any })
	for i = 1, #objects, 2 do
		self.ammoParts:put(objects[i], (objects[i + 1] :: any):toArray())
	end
end

function DrawTurret.getRegionsToOutline(self: DrawTurret, block: any, out: any)
	for _, part in partList(self.parts) do
		part:getOutlines(out)
	end
	for _, ammo in self.ammoParts:values() do
		for _, part in ammo do
			part:getOutlines(out)
		end
	end
	if
		block.region ~= nil
		and not (
			block.outlinedIcon > 0
			and block.outlinedIcon < #block:getGeneratedIcons()
			and block:getGeneratedIcons()[block.outlinedIcon + 1] == block.region
		)
	then
		out:add(block.region)
	end
	block:resetGeneratedIcons()
end

function DrawTurret.drawPlanBlock(_self: DrawTurret, _block: any, _plan: any, _list: any)
	return notPorted("rendering")
end

function DrawTurret.draw(_self: DrawTurret, _build: any)
	return notPorted("rendering")
end

function DrawTurret.drawTurret(self: DrawTurret, block: any, _build: any)
	if block.region ~= nil then
		return notPorted("rendering")
	end
	if self.liquid ~= nil then
		return notPorted("rendering")
	end
	if self.top ~= nil then
		return notPorted("rendering")
	end
end

function DrawTurret.drawHeat(self: DrawTurret, _block: any, build: any)
	if build.heat <= f32(0.00001) or self.heat == nil then
		return
	end
	return notPorted("rendering")
end

-- Load any relevant texture regions.
function DrawTurret.load(_self: DrawTurret, block: any)
	local Turret = (require :: any)("../blocks/defense/turrets/Turret")
	if not Turret.instanceOf(block) then
		error("ClassCastException: This drawer can only be used on turrets.", 2)
	end
	return notPorted("Core.atlas")
end

-- The generated icons to be used for this block.
function DrawTurret.icons(self: DrawTurret, _block: any): { any }
	return if self.top ~= nil then { self.base, self.preview, self.top } else { self.base, self.preview }
end

-- Whether x is a DrawTurret: its class, or a superclass of its class, is DrawTurret.
function DrawTurret.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == DrawTurret then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return DrawTurret
