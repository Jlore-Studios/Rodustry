--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/environment/SteamVent.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-11. Changes: drawOut, for what it draws beyond its tile (FloorRenderer).

-- A vent: a 3x3 patch of floor that steams from its centre, which units and vent condensers use.
local BlockFlag = require("../../meta/BlockFlag")
local Blocks = require("../../../content/Blocks")
local Draw = require("../../../arc/graphics/g2d/Draw")
local EnumSet = require("../../../arc/struct/EnumSet")
local Floor = require("./Floor")
local Fx = require("../../../content/Fx")
local Mathf = require("../../../arc/math/Mathf")
local Num = require("../../../java/Num")
local Pal = require("../../../graphics/Pal")
local Point2 = require("../../../arc/math/geom/Point2")
local Time = require("../../../arc/util/Time")
local Vars: any = require("../../../Vars")

local SteamVent = setmetatable({}, Floor)
SteamVent.__index = SteamVent

export type SteamVent = any

SteamVent.offsets = {
	Point2.new(0, 0),
	Point2.new(1, 0),
	Point2.new(1, 1),
	Point2.new(0, 1),
	Point2.new(-1, 1),
	Point2.new(-1, 0),
	Point2.new(-1, -1),
	Point2.new(0, -1),
	Point2.new(1, -1),
}

for _, p in SteamVent.offsets do
	p:sub(1, 1)
end

function SteamVent.construct(self: SteamVent, name: string)
	Floor.construct(self, name)
	self.parent = Blocks.air
	self.effect = Fx.ventSteam
	self.effectColor = Pal.vent
	self.effectSpacing = 15

	self.variants = 2
	self.flags = EnumSet.of(BlockFlag.steamVent)
end

function SteamVent.new(name: string): SteamVent
	local self = setmetatable({}, SteamVent)
	SteamVent.construct(self, name)
	return self
end

function SteamVent.drawMain(self: SteamVent, tile: any)
	if Floor.instanceOf(self.parent) then
		self.parent:drawMain(tile)
	end
	self:drawOut(tile)
end

-- Not upstream's: what it draws beyond its tile (FloorRenderer).
function SteamVent.drawOut(self: SteamVent, tile: any)
	if self:checkAdjacent(tile) then
		Draw.rect(
			self.variantRegions[Mathf.randomSeedInt(tile:pos(), 0, math.max(0, #self.variantRegions - 1)) + 1],
			tile:worldx() - Vars.tilesize,
			tile:worldy() - Vars.tilesize
		)
	end
end

function SteamVent.updateRender(self: SteamVent, tile: any): boolean
	return self:checkAdjacent(tile)
end

function SteamVent.shouldIndex(self: SteamVent, tile: any): boolean
	return self:isCenterVent(tile)
end

function SteamVent.isCenterVent(self: SteamVent, tile: any): boolean
	local topRight = tile:nearby(1, 1)
	return topRight ~= nil and topRight:floor() == tile:floor() and self:checkAdjacent(topRight)
end

function SteamVent.renderUpdate(self: SteamVent, state: any)
	local below = state.tile:nearby(-1, -1)
	if below ~= nil and below:block() == Blocks.air then
		state.data = Num.f32(state.data + Time.delta)
		if state.data >= self.effectSpacing then
			local tilesize = Vars.tilesize
			self.effect:at(state.tile.x * tilesize - tilesize, state.tile.y * tilesize - tilesize, self.effectColor)
			state.data = 0
		end
	end
end

-- note that only the top right tile works for this; render order reasons.
function SteamVent.checkAdjacent(self: SteamVent, tile: any): boolean
	for _, point in SteamVent.offsets do
		local other = Vars.world:tile(tile.x + point.x, tile.y + point.y)
		if other == nil or other:floor() ~= self then
			return false
		end
	end
	return true
end

return SteamVent
