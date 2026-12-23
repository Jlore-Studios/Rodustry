--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/distribution/DuctBridge.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: none.

-- The ducts' bridge: one item every speed ticks to the duct bridge ahead, up to
-- four items held.
local Block = require("../../Block")
local DirectionBridge = require("./DirectionBridge")
local Num = require("../../../java/Num")
local Stat = require("../../meta/Stat")
local StatUnit = require("../../meta/StatUnit")

local f32 = Num.f32

local DuctBridge = setmetatable({}, DirectionBridge)
DuctBridge.__index = DuctBridge

export type DuctBridge = any

function DuctBridge.construct(self: DuctBridge, name: string)
	DirectionBridge.construct(self, name)
	self.speed = f32(5)

	self.itemCapacity = 4
	self.hasItems = true
	self.underBullets = true
	self.isDuct = true
end

function DuctBridge.new(name: string): DuctBridge
	local self = setmetatable({}, DuctBridge)
	DuctBridge.construct(self, name)
	return self
end

function DuctBridge.setStats(self: DuctBridge)
	Block.setStats(self)
	self.stats:add(Stat.itemsMoved, f32(60 / self.speed), StatUnit.itemsSecond)
end

-- Java's DuctBridge.DuctBridgeBuild.
local DuctBridgeBuild = setmetatable({}, DirectionBridge.DirectionBridgeBuild)
DuctBridgeBuild.__index = DuctBridgeBuild
DuctBridge.DuctBridgeBuild = DuctBridgeBuild
DuctBridge.buildClass = DuctBridgeBuild

function DuctBridgeBuild.construct(self: any, block: any)
	DirectionBridge.DirectionBridgeBuild.construct(self, block)
	self.progressField = 0
end

function DuctBridgeBuild.updateTile(self: any)
	local items, occupied = self.items, self.occupied
	local speed = self.block.speed
	local link = self:findLink()
	self.lastLink = link
	if link ~= nil then
		link.occupied[self.rotation % 4 + 1] = self
		if items:any() and link.items:total() < link.block.itemCapacity then
			self.progressField = f32(self.progressField + self:edelta())
			while self.progressField > speed do
				local taken = items:take()
				if taken ~= nil and link.items:total() < link.block.itemCapacity then
					link:handleItem(self, taken)
				end
				self.progressField = f32(self.progressField - speed)
			end
		end
	end

	if link == nil and items:any() then
		local first = items:first()
		if self:moveForward(first) then
			items:remove(first, 1)
		end
	end

	for i = 0, 3 do
		local from = occupied[i + 1]
		if from == nil or from.rotation ~= i or not from:isValid() or from.lastLink ~= self then
			occupied[i + 1] = nil
		end
	end
end

function DuctBridgeBuild.acceptItem(self: any, source: any, _item: any): boolean
	--only accept if there's an output point.
	if self:findLink() == nil then
		return false
	end

	local rel = self:relativeToEdge(source.tile)
	return self.items:total() < self.block.itemCapacity
		and rel ~= self.rotation
		and self.occupied[(rel + 2) % 4 + 1] == nil
end

-- Whether x is a DuctBridge: its class, or a superclass of its class, is DuctBridge.
function DuctBridge.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == DuctBridge then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return DuctBridge
