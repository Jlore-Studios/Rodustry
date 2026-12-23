--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/draw/DrawTurret.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: the two constructors are one, and setAmmoParts takes one array.

-- Extend to implement custom drawing behavior for a turret: a base, the turret sprite with its liquid, top and heat
-- regions, and DrawParts (its own, and one set per ammo type). setAmmoParts takes its pairs as one array of (content,
-- Seq) alternates, each Seq copied out to an array as Java's toArray copies it.
local Core = require("../../arc/Core")
local Draw = require("../../arc/graphics/g2d/Draw")
local DrawBlock = require("./DrawBlock")
local Drawf = require("../../graphics/Drawf")
local DrawPart = require("../../entities/part/DrawPart")
local Layer = require("../../graphics/Layer")
local Num = require("../../java/Num")
local ObjectMap = require("../../arc/struct/ObjectMap")
local Rand = require("../../arc/math/Rand")
local Seq = require("../../arc/struct/Seq")
local Tmp = require("../../arc/util/Tmp")

local f32 = Num.f32

local found = DrawBlock.found

local DrawTurret = setmetatable({}, DrawBlock)
DrawTurret.__index = DrawTurret

export type DrawTurret = any

DrawTurret.rand = Rand.new()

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
	for _, part in self.parts do
		part:getOutlines(out)
	end
	for _, ammo in self.ammoParts:values() do
		for _, part in ammo do
			part:getOutlines(out)
		end
	end
	if
		found(block.region)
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

function DrawTurret.drawPlanBlock(self: DrawTurret, block: any, plan: any, _list: any)
	Draw.rect(self.base, plan:drawx(), plan:drawy())
	Draw.rect(self.preview, plan:drawx(), plan:drawy(), if block.rotate then plan.rotation * 90 - 90 else 0)
	if found(self.top) then
		Draw.rect(self.top, plan:drawx(), plan:drawy(), if block.rotate then plan.rotation * 90 - 90 else 0)
	end
end

function DrawTurret.draw(self: DrawTurret, build: any)
	local turret = build.block
	local tb = build
	Draw.rect(self.base, build.x, build.y)
	Draw.color()
	Draw.z(self.shadowLayer)
	Drawf.shadow(
		self.preview,
		build.x + tb.recoilOffset.x - turret.elevation,
		build.y + tb.recoilOffset.y - turret.elevation,
		tb:drawrot()
	)
	Draw.z(self.turretLayer)
	self:drawTurret(turret, tb)
	self:drawHeat(turret, tb)
	if self.parts.size > 0 then
		if found(self.outline) then
			-- draw outline under everything when parts are involved
			Draw.z(self.turretLayer - 0.01)
			Draw.rect(self.outline, build.x + tb.recoilOffset.x, build.y + tb.recoilOffset.y, tb:drawrot())
			Draw.z(self.turretLayer)
		end
		local progress = tb:progress()
		-- TODO no smooth reload
		local params = DrawPart.params:set(
			build:warmup(),
			1 - progress,
			1 - progress,
			tb.heat,
			tb.curRecoil,
			tb.charge,
			tb.x + tb.recoilOffset.x,
			tb.y + tb.recoilOffset.y,
			tb.rotationField
		)
		for _, part in self.parts do
			params:setRecoil(
				if part.recoilIndex >= 0 and tb.curRecoils ~= nil
					then tb.curRecoils[part.recoilIndex + 1]
					else tb.curRecoil
			)
			part:draw(params)
		end
	end
	if self.ammoParts.size > 0 and tb:getAmmoContent() ~= nil then
		local progress = tb:progress()
		local params = DrawPart.params:set(
			build:warmup(),
			1 - progress,
			1 - progress,
			tb.heat,
			tb.curRecoil,
			tb.charge,
			tb.x + tb.recoilOffset.x,
			tb.y + tb.recoilOffset.y,
			tb.rotationField
		)
		local parts = self.ammoParts:get(tb:getAmmoContent())
		if parts ~= nil then
			for _, part in parts do
				params:setRecoil(
					if part.recoilIndex >= 0 and tb.curRecoils ~= nil
						then tb.curRecoils[part.recoilIndex + 1]
						else tb.curRecoil
				)
				part:draw(params)
			end
		end
	end
end

function DrawTurret.drawTurret(self: DrawTurret, block: any, build: any)
	if found(block.region) then
		Draw.rect(block.region, build.x + build.recoilOffset.x, build.y + build.recoilOffset.y, build:drawrot())
	end
	if found(self.liquid) then
		local toDraw = if self.liquidDraw == nil then build.liquids:current() else self.liquidDraw
		Drawf.liquid(
			self.liquid,
			build.x + build.recoilOffset.x,
			build.y + build.recoilOffset.y,
			build.liquids:get(toDraw) / block.liquidCapacity,
			toDraw.color:write(Tmp.c1):aFloat(1),
			build:drawrot()
		)
	end
	if found(self.top) then
		Draw.rect(self.top, build.x + build.recoilOffset.x, build.y + build.recoilOffset.y, build:drawrot())
	end
end

function DrawTurret.drawHeat(self: DrawTurret, block: any, build: any)
	if build.heat <= f32(0.00001) or not found(self.heat) then
		return
	end
	Drawf.additive(
		self.heat,
		block.heatColor:write(Tmp.c1):aFloat(build.heat),
		build.x + build.recoilOffset.x,
		build.y + build.recoilOffset.y,
		build:drawrot(),
		self.heatLayer
	)
end

-- Load any relevant texture regions.
function DrawTurret.load(self: DrawTurret, block: any)
	local Turret = (require :: any)("../blocks/defense/turrets/Turret")
	if not Turret.instanceOf(block) then
		error("ClassCastException: This drawer can only be used on turrets.", 2)
	end
	self.preview = Core.atlas:find(block.name .. "-preview", block.region)
	self.outline = Core.atlas:find(block.name .. "-outline")
	self.liquid = Core.atlas:find(block.name .. "-liquid")
	self.top = Core.atlas:find(block.name .. "-top")
	self.heat = Core.atlas:find(block.name .. "-heat")
	self.base = Core.atlas:find(block.name .. "-base")
	for _, part in self.parts do
		part.turretShading = true
		part:load(block.name)
	end
	for _, parts in self.ammoParts:values() do
		for _, part in parts do
			part.turretShading = true
			part:load(block.name)
		end
	end
	-- TODO test this for mods, e.g. exotic
	if not found(self.base) and block.minfo.mod ~= nil then
		self.base = Core.atlas:find(block.minfo.mod.name .. "-" .. self.basePrefix .. "block-" .. block.size)
	end
	if not found(self.base) then
		self.base = Core.atlas:find(self.basePrefix .. "block-" .. block.size)
	end
end

-- The generated icons to be used for this block.
function DrawTurret.icons(self: DrawTurret, _block: any): { any }
	return if found(self.top) then { self.base, self.preview, self.top } else { self.base, self.preview }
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
