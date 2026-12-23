--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/environment/ShallowLiquid.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-11. Changes: partial: no icons.

-- A shallow liquid over a floor (sand water): set(liquid, floor) takes the liquid's properties and the floor's
-- variants.
--
-- Partial (port/status.json): createIcons (rendering) errors "not yet ported".
local Floor = require("./Floor")
local Num = require("../../../java/Num")

local ShallowLiquid = setmetatable({}, Floor)
ShallowLiquid.__index = ShallowLiquid

export type ShallowLiquid = any

function ShallowLiquid.construct(self: ShallowLiquid, name: string)
	Floor.construct(self, name)
	self.liquidBase = nil
	self.floorBase = nil
	self.liquidOpacity = Num.f32(0.35)
end

function ShallowLiquid.new(name: string): ShallowLiquid
	local self = setmetatable({}, ShallowLiquid)
	ShallowLiquid.construct(self, name)
	return self
end

function ShallowLiquid.set(self: ShallowLiquid, liquid: any, floor: any)
	self.liquidBase = liquid:asFloor()
	self.floorBase = floor:asFloor()

	self.isLiquid = true
	self.variants = self.floorBase.variants
	self.status = self.liquidBase.status
	self.liquidDrop = self.liquidBase.liquidDrop
	self.cacheLayer = self.liquidBase.cacheLayer
	self.shallow = true
end

function ShallowLiquid.createIcons(_self: ShallowLiquid, _packer: any)
	error("ShallowLiquid: not yet ported (rendering)", 2)
end

return ShallowLiquid
