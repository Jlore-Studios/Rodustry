--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/part/RegionPart.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: the three constructors are one.

-- A sprite region that moves, grows and heats with its progress functions, mirrored or not, with child parts drawn
-- from its own end position. The constructor takes a suffix, then optionally a blending and a color, which also turn
-- the outline off.
local Blending = require("../../arc/graphics/Blending")
local Core = require("../../arc/Core")
local Draw = require("../../arc/graphics/g2d/Draw")
local Drawf = require("../../graphics/Drawf")
local DrawPart = require("./DrawPart")
local Layer = require("../../graphics/Layer")
local Mathf = require("../../arc/math/Mathf")
local Num = require("../../java/Num")
local Pal = require("../../graphics/Pal")
local Seq = require("../../arc/struct/Seq")
local Tmp = require("../../arc/util/Tmp")

local f32 = Num.f32
local PartProgress = DrawPart.PartProgress

local found = DrawPart.found

local RegionPart = setmetatable({}, DrawPart)
RegionPart.__index = RegionPart

export type RegionPart = any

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

function RegionPart.draw(self: RegionPart, params: any)
	local z = Draw.z()
	if self.layer > 0 then
		Draw.z(self.layer)
	end
	-- TODO 'under' should not be special cased like this...
	if self.under and self.turretShading then
		Draw.z(z - 0.0001)
	end
	Draw.z(Draw.z() + self.layerOffset)
	local prevZ = Draw.z()
	local prog = PartProgress.getClamp(self.progress, params, self.clampProgress)
	local sclProg = PartProgress.getClamp(self.growProgress, params, self.clampProgress)
	local mx = self.moveX * prog
	local my = self.moveY * prog
	local mr = self.moveRot * prog + self.rotation
	local gx = self.growX * sclProg
	local gy = self.growY * sclProg
	if self.moves.size > 0 then
		for i = 0, self.moves.size - 1 do
			local move = self.moves:get(i)
			local p = PartProgress.getClamp(move.progress, params, self.clampProgress)
			mx += move.x * p
			my += move.y * p
			mr += move.rot * p
			gx += move.gx * p
			gy += move.gy * p
		end
	end
	local len = if self.mirror and params.sideOverride == -1 then 2 else 1
	local preXscl = Draw.xscl
	local preYscl = Draw.yscl
	Draw.xscl *= self.xScl + gx
	Draw.yscl *= self.yScl + gy
	local prevMixCol = Draw.getMixColorPacked()
	local prevCol = Draw.getColorPacked()
	-- The same for both sides, and for each of them where Java has it.
	local radians = (params.rotation - 90) * Mathf.degRad
	local cos, sin = f32(math.cos(radians)), f32(math.sin(radians))
	local dy = self.y + my
	local regions = self.regions
	local hasHeat = found(self.heat)
	for s = 0, len - 1 do
		-- use specific side if necessary
		local i = if params.sideOverride == -1 then s else params.sideOverride
		-- can be null
		local region = if self.drawRegion and #regions > 0 then regions[math.min(i, #regions - 1) + 1] else nil
		local sign = (if i == 0 then 1 else -1) * params.sideMultiplier
		-- Tmp.v1.set(...).rotateRadExact(radians)
		local dx = (self.x + mx) * sign
		local ox, oy = f32(f32(dx * cos) - f32(dy * sin)), f32(f32(dx * sin) + f32(dy * cos))
		Draw.xscl *= sign
		if self.originX ~= 0 or self.originY ~= 0 then
			-- correct for offset caused by origin shift
			local shift = Tmp.v2
				:set(-self.originX * Draw.xscl, -self.originY * Draw.yscl)
				:rotate(params.rotation - 90)
				:add(self.originX * Draw.xscl, self.originY * Draw.yscl)
			ox, oy = f32(ox - shift.x), f32(oy - shift.y)
		end
		local rx = params.x + ox
		local ry = params.y + oy
		local rot = mr * sign + params.rotation - 90
		if self.outline and self.drawRegion then
			Draw.z(prevZ + self.outlineLayerOffset)
			self:rect(self.outlines[math.min(i, #regions - 1) + 1], rx, ry, rot)
			Draw.z(prevZ)
		end
		if self.drawRegion and found(region) then
			if self.color ~= nil and self.colorTo ~= nil then
				Draw.color(self.color, self.colorTo, prog)
			elseif self.color ~= nil then
				Draw.color(self.color)
			end
			if self.mixColor ~= nil and self.mixColorTo ~= nil then
				Draw.mixcol(self.mixColor, self.mixColorTo, prog)
			elseif self.mixColor ~= nil then
				Draw.mixcol(self.mixColor, self.mixColor.a)
			end
			Draw.blend(self.blending)
			self:rect(region, rx, ry, rot)
			Draw.blend()
			if self.color ~= nil then
				Draw.color()
			end
		end
		if hasHeat then
			local hprog = PartProgress.getClamp(self.heatProgress, params, self.clampProgress)
			self.heatColor:write(Tmp.c1):aFloat(hprog * self.heatColor.a)
			Drawf.additive(
				self.heat,
				Tmp.c1,
				1,
				rx,
				ry,
				rot,
				if self.turretShading then self.turretHeatLayer else Draw.z() + self.heatLayerOffset,
				self.originX,
				self.originY
			)
			if self.heatLight then
				Drawf.light(
					rx,
					ry,
					if found(self.light) then self.light else self.heat,
					rot,
					Tmp.c1,
					self.heatLightOpacity * hprog
				)
			end
		end
		Draw.xscl *= sign
	end
	Draw.color(prevCol)
	Draw.mixcol(prevMixCol)
	Draw.z(z)
	-- draw child, if applicable - only at the end
	-- TODO lots of copy-paste here
	if self.children.size > 0 then
		for s = 0, len - 1 do
			local i = if params.sideOverride == -1 then s else params.sideOverride
			local sign = (if i == 1 then -1 else 1) * params.sideMultiplier
			Tmp.v1:set((self.x + mx) * sign, self.y + my):rotateRadExact((params.rotation - 90) * Mathf.degRad)
			self.childParam:set(
				params.warmup,
				params.reload,
				params.smoothReload,
				params.heat,
				params.recoil,
				params.charge,
				params.x + Tmp.v1.x,
				params.y + Tmp.v1.y,
				mr * sign + params.rotation
			)
			self.childParam.sideMultiplier = params.sideMultiplier
			self.childParam.life = params.life
			self.childParam.sideOverride = i
			for _, child in self.children do
				child:draw(self.childParam)
			end
		end
	end
	Draw.scl(preXscl, preYscl)
end

function RegionPart.rect(self: RegionPart, region: any, x: number, y: number, rotation: number)
	local scl = region:scl()
	local w = region.width * scl * Draw.xscl
	local h = region.height * scl * Draw.yscl
	Draw.rect(region, x, y, w, h, w / 2 + self.originX * Draw.xscl, h / 2 + self.originY * Draw.yscl, rotation)
end

function RegionPart.load(self: RegionPart, name: string)
	local realName = if self.name == nil then name .. self.suffix else self.name
	if self.drawRegion then
		if self.mirror and self.turretShading then
			self.regions = { Core.atlas:find(realName .. "-r"), Core.atlas:find(realName .. "-l") }
			self.outlines = { Core.atlas:find(realName .. "-r-outline"), Core.atlas:find(realName .. "-l-outline") }
		else
			self.regions = { Core.atlas:find(realName) }
			self.outlines = { Core.atlas:find(realName .. "-outline") }
		end
	end
	self.heat = Core.atlas:find(realName .. "-heat")
	self.light = Core.atlas:find(realName .. "-light")
	for _, child in self.children do
		child.turretShading = self.turretShading
		child:load(name)
	end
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
