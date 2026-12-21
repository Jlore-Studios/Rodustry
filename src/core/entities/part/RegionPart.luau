--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/part/RegionPart.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: partial: the data and getOutlines; draw and load need rendering and the atlas.

-- A sprite region that moves, grows and heats with its progress functions, mirrored or not, with child
-- parts drawn from its own end position. Partial, each missing path erroring "not yet ported": draw and
-- its rect helper (rendering) and load (Core.atlas, before its children load, as Java's order leaves
-- them). The three constructors are one: a suffix, then optionally a blending and a color, which also
-- turn the outline off.
local Blending = require("../../arc/graphics/Blending")
local DrawPart = require("./DrawPart")
local Layer = require("../../graphics/Layer")
local Num = require("../../java/Num")
local Pal = require("../../graphics/Pal")
local Seq = require("../../arc/struct/Seq")

local f32 = Num.f32
local PartProgress = DrawPart.PartProgress

local RegionPart = setmetatable({}, DrawPart)
RegionPart.__index = RegionPart

export type RegionPart = any

local function notPorted(what: string): never
	error(`RegionPart: not yet ported ({what})`, 3)
end

function RegionPart.construct(self: RegionPart, region: string?, blending: any?, color: any?)
	DrawPart.construct(self)
	self.childParam = DrawPart.PartParams.new()
	-- Appended to unit/weapon/block name and drawn.
	self.suffix = ""
	-- Overrides suffix if set.
	self.name = nil
	self.heat = nil
	self.light = nil
	self.regions = {}
	self.outlines = {}
	-- If true, parts are mirrored across the turret. Requires -r and -l regions.
	self.mirror = false
	-- If true, an outline is drawn under the part.
	self.outline = true
	-- If true, this part has an outline created in place.
	self.replaceOutline = false
	-- If true, the base and outline regions are drawn; false for heat-only regions.
	self.drawRegion = true
	-- If true, the heat region produces light.
	self.heatLight = false
	-- Whether to clamp progress to (0-1).
	self.clampProgress = true
	-- Progress function for determining position/rotation.
	self.progress = PartProgress.warmup
	-- Progress function for scaling.
	self.growProgress = PartProgress.warmup
	-- Progress function for heat alpha.
	self.heatProgress = PartProgress.heat
	self.blending = Blending.normal
	self.layer = -1
	self.layerOffset = 0
	self.heatLayerOffset = 1
	self.turretHeatLayer = Layer.turretHeat
	self.outlineLayerOffset = f32(-0.001)
	-- The origin does not affect child parts.
	self.x = 0
	self.y = 0
	self.xScl = 1
	self.yScl = 1
	self.rotation = 0
	self.originX = 0
	self.originY = 0
	self.moveX = 0
	self.moveY = 0
	self.growX = 0
	self.growY = 0
	self.moveRot = 0
	self.heatLightOpacity = f32(0.3)
	self.color = nil
	self.colorTo = nil
	self.mixColor = nil
	self.mixColorTo = nil
	self.heatColor = Pal.turretHeat:cpy()
	self.children = Seq.new()
	self.moves = Seq.new()

	if region ~= nil then
		self.suffix = region
	end
	if blending ~= nil then
		self.blending = blending
		self.color = color
		self.outline = false
	end
end

function RegionPart.new(region: string?, blending: any?, color: any?): RegionPart
	local self = setmetatable({}, RegionPart)
	RegionPart.construct(self, region, blending, color)
	return self
end

function RegionPart.draw(_self: RegionPart, _params: any)
	return notPorted("rendering")
end

function RegionPart.rect(_self: RegionPart, _region: any, _x: number, _y: number, _rotation: number)
	return notPorted("rendering")
end

function RegionPart.load(_self: RegionPart, _name: string)
	return notPorted("Core.atlas")
end

function RegionPart.getOutlines(self: RegionPart, out: any)
	if self.outline and self.drawRegion then
		out:addAll(self.regions)
	end
	for _, child in self.children do
		child:getOutlines(out)
	end
end

-- Whether x is a RegionPart: its class, or a superclass of its class, is RegionPart.
function RegionPart.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == RegionPart then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return RegionPart
