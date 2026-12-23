--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/environment/ShallowLiquid.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-11. Changes: constructors are construct(self, name) and new.

-- A shallow liquid over a floor (sand water): set(liquid, floor) takes the liquid's properties and the floor's
-- variants.
local Floor = require("./Floor")
local MultiPacker = require("../../../graphics/MultiPacker")
local Num = require("../../../java/Num")
local Pixmap = require("../../../arc/graphics/Pixmap")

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

function ShallowLiquid.createIcons(self: ShallowLiquid, packer: any)
	-- TODO might not be necessary at all, but I am not sure yet
	-- super.createIcons(packer);

	if self.liquidBase ~= nil and self.floorBase ~= nil then
		local overlay = packer:get(self.liquidBase.region)
		local alpha = Num.toInt(Num.f32(self.liquidOpacity * 255))
		for index, region in self.floorBase:getVariantRegions() do
			local res = packer:get(region):crop()
			for x = 0, res.width - 1 do
				for y = 0, res.height - 1 do
					local color = bit32.bor(bit32.band(overlay:getRaw(x, y), 0xffffff00), alpha)
					res:setRaw(x, y, Pixmap.blend(color, res:getRaw(x, y)))
				end
			end

			packer:add(MultiPacker.PageType.environment, self.name .. index, res)

			res:dispose()
		end
	end
end

return ShallowLiquid
