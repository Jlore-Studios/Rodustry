--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/environment/StaticTree.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-11. Changes: none.

-- A tree drawn as a static wall, cropped where it meets other walls.
local Draw = require("../../../arc/graphics/g2d/Draw")
local Mathf = require("../../../arc/math/Mathf")
local Num = require("../../../java/Num")
local StaticWall = require("./StaticWall")
local Tmp = require("../../../arc/util/Tmp")
local Vars = require("../../../Vars")

local f32 = Num.f32

local StaticTree = setmetatable({}, StaticWall)
StaticTree.__index = StaticTree

export type StaticTree = any

function StaticTree.construct(self: StaticTree, name: string)
	StaticWall.construct(self, name)
	self.variants = 0
end

function StaticTree.new(name: string): StaticTree
	local self = setmetatable({}, StaticTree)
	StaticTree.construct(self, name)
	return self
end

function StaticTree.drawBase(self: StaticTree, tile: any)
	local reg = if self.variants > 0
		then self.variantRegions[Mathf.randomSeedInt(tile:pos(), 0, math.max(0, #self.variantRegions - 1)) + 1]
		else self.region
	local r = Tmp.tr1
	r:set(reg)
	local crop = Num.idiv((r.width - Vars.tilesize * 4), 2)
	local ox = 0
	local oy = 0
	for i = 0, 3 do
		if tile:nearby(i) ~= nil and StaticWall.instanceOf(tile:nearby(i):block()) then
			if i == 0 then
				r:setWidth(r.width - crop)
				ox = f32(ox - f32(crop / 2))
			elseif i == 1 then
				r:setY(r:getY() + crop)
				oy = f32(oy - f32(crop / 2))
			elseif i == 2 then
				r:setX(r:getX() + crop)
				ox = f32(ox + f32(crop / 2))
			else
				r:setHeight(r.height - crop)
				oy = f32(oy + f32(crop / 2))
			end
		end
	end
	Draw.rect(r, f32(tile:drawx() + f32(ox * Draw.sclField)), f32(tile:drawy() + f32(oy * Draw.sclField)))
end

return StaticTree
