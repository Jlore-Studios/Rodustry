--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/environment/SteamVent.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-11. Changes: partial: all but the drawing.

-- A vent: a 3x3 patch of floor that steams from its centre, which units and vent condensers use.
--
-- Partial (port/status.json), each missing path erroring "not yet ported (<what>)": drawMain and
-- renderUpdate (rendering). isCenterVent and shouldIndex read Tile.nearby, which is the world lane's and errors until
-- it lands.
local BlockFlag = require("../../meta/BlockFlag")
local Blocks = require("../../../content/Blocks")
local EnumSet = require("../../../arc/struct/EnumSet")
local Floor = require("./Floor")
local Fx = require("../../../content/Fx")
local Pal = require("../../../graphics/Pal")
local Point2 = require("../../../arc/math/geom/Point2")
local Vars: any = require("../../../Vars")

local SteamVent = setmetatable({}, Floor)
SteamVent.__index = SteamVent

export type SteamVent = any

local function notPorted(what: string): never
	error(`SteamVent: not yet ported ({what})`, 3)
end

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

function SteamVent.drawMain(_self: SteamVent, _tile: any)
	notPorted("rendering")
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

function SteamVent.renderUpdate(_self: SteamVent, _state: any)
	notPorted("rendering")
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
