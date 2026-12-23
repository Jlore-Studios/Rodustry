--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/distribution/StackRouter.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: none.

-- A duct router that waits for a full stack: it holds up to ten of one item, then
-- unloads them after its offload time, glowing while powered.
local Blending = require("../../../arc/graphics/Blending")
local Draw = require("../../../arc/graphics/g2d/Draw")
local DuctRouter = require("./DuctRouter")
local Edges = require("../../Edges")
local Layer = require("../../../graphics/Layer")
local Num = require("../../../java/Num")
local Pal = require("../../../graphics/Pal")

local f32 = Num.f32

local StackRouter = setmetatable({}, DuctRouter)
StackRouter.__index = StackRouter

export type StackRouter = any

function StackRouter.construct(self: StackRouter, name: string)
	DuctRouter.construct(self, name)
	self.baseEfficiency = 0

	self.glowRegion = nil
	self.glowAlpha = f32(1)
	self.glowColor = Pal.redLight

	self.itemCapacity = 10
	self.drawDynamic = true
end

function StackRouter.new(name: string): StackRouter
	local self = setmetatable({}, StackRouter)
	StackRouter.construct(self, name)
	return self
end

-- Java's StackRouter.StackRouterBuild.
local StackRouterBuild = setmetatable({}, DuctRouter.DuctRouterBuild)
StackRouterBuild.__index = StackRouterBuild
StackRouter.StackRouterBuild = StackRouterBuild
StackRouter.buildClass = StackRouterBuild

function StackRouterBuild.construct(self: any, block: any)
	DuctRouter.DuctRouterBuild.construct(self, block)
	self.unloading = false
end

function StackRouterBuild.updateTile(self: any)
	local items = self.items
	local eff = if self.enabled then f32(self.efficiency + self.block.baseEfficiency) else 0
	local cap = self.block.speed

	if not self.unloading and self.current ~= nil and items:total() >= self.block.itemCapacity then
		if self.progressField < cap then
			--when items are full, begin offload timer
			self.progressField = f32(self.progressField + eff)
		end

		if self.progressField >= cap then
			self.unloading = true
			self.progressField = math.fmod(self.progressField, cap)
		end
	end

	--unload as many as possible when in unloading state
	if self.unloading and self.current ~= nil then
		--unload when possible
		local target = self:target()
		while target ~= nil and items:get(self.current) > 0 do
			target:handleItem(self, self.current)
			items:remove(self.current, 1)

			target = self:target()
		end

		--if out of items, unloading is over
		if items:get(self.current) == 0 then
			self.current = nil
			self.unloading = false
		end
	end

	if (self.current == nil or items:get(self.current) == 0) and items:total() > 0 then
		self.current = items:first()
	end

	if items:isEmpty() then
		self.unloading = false
		self.current = nil
	end
end

function StackRouterBuild.drawCached(self: any)
	DuctRouter.DuctRouterBuild.draw(self)
end

function StackRouterBuild.draw(self: any)
	local block = self.block
	if block.glowRegion:found() and self.power ~= nil and self.power.status > 0 then
		Draw.z(Layer.blockAdditive)
		Draw.color(block.glowColor, block.glowAlpha * self.power.status)
		Draw.blend(Blending.additive)
		Draw.rect(block.glowRegion, self.x, self.y, self.rotation * 90)
		Draw.blend()
		Draw.color()
	end
end

function StackRouterBuild.acceptItem(self: any, source: any, item: any): boolean
	return not self.unloading
		and (self.current == nil or item == self.current)
		and self.items:total() < self.block.itemCapacity
		and Edges.getFacingEdge(source.tile, self.tile):relativeTo(self.tile) == self.rotation
end

-- Whether x is a StackRouter: its class, or a superclass of its class, is StackRouter.
function StackRouter.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == StackRouter then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return StackRouter
