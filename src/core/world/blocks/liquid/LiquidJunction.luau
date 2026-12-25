--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/liquid/LiquidJunction.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: none but the language's.

-- The conduits' crossing: liquid passes straight through to the conduit on the
-- other side without the junction holding any, so it carries no liquid bar.
local Block = require("../../Block")
local Building: any = require("../../../entities/Building")
local BuildingComp: any = require("../../../entities/comp/BuildingComp")
local Draw = require("../../../arc/graphics/g2d/Draw")
local LiquidBlock = require("./LiquidBlock")
local Stat = require("../../meta/Stat")

local LiquidJunction = setmetatable({}, LiquidBlock)
LiquidJunction.__index = LiquidJunction

export type LiquidJunction = any

function LiquidJunction.construct(self: LiquidJunction, name: string)
	LiquidBlock.construct(self, name)
	self.floating = true
	self.destructible = true
	self.update = false
	self.drawCached = true
	self.drawDynamic = false
end

function LiquidJunction.new(name: string): LiquidJunction
	local self = setmetatable({}, LiquidJunction)
	LiquidJunction.construct(self, name)
	return self
end

function LiquidJunction.setStats(self: LiquidJunction)
	Block.setStats(self)
	self.stats:remove(Stat.liquidCapacity)
end

function LiquidJunction.setBars(self: LiquidJunction)
	Block.setBars(self)
	self:removeBar("liquid")
end

function LiquidJunction.icons(self: LiquidJunction): { any }
	return { self.region }
end

-- Java's LiquidJunction.LiquidJunctionBuild, a Building rather than a LiquidBuild.
local LiquidJunctionBuild: any = setmetatable({}, Building)
LiquidJunctionBuild.__index = LiquidJunctionBuild
LiquidJunction.LiquidJunctionBuild = LiquidJunctionBuild
LiquidJunction.buildClass = LiquidJunctionBuild

function LiquidJunctionBuild.draw(self: any)
	Draw.rect(self.block.region, self.x, self.y)
end

-- Who stands behind it, seen from a source. Kept with what BuildingComp keeps of the neighbors: for each source the building, where it
-- stood and who that is. Only one of its own team is kept: when another team builds there, or nobody does, this isn't told.
@native
local function behind(self: any, source: any): any
	local near = self.near
	local known: { any } = near and near.behind
	local tile = source.tile
	if known then
		for at = 1, #known, 3 do
			if known[at] == source and known[at + 1] == tile then
				return known[at + 2]
			end
		end
	end
	local dir = (source:relativeTo(self.tile.x, self.tile.y) + 4) % 4
	local next = self:nearby(dir)
	if next ~= nil and tile ~= nil and self.proximity:contains(next) then
		known = known or BuildingComp.keepNear(self, "behind", {})
		table.insert(known, source)
		table.insert(known, tile)
		table.insert(known, next)
	end
	return next
end

-- Who gets what `source` gives it, if whoever follows it and that one is told of any change, or nil.
function LiquidJunctionBuild.leadsTo(self: any, source: any): any
	local next = if self.enabled then behind(self, source) else nil
	return if next ~= nil and self.proximity:contains(next) then next else nil
end

function LiquidJunctionBuild.getLiquidDestination(self: any, source: any, liquid: any): any
	if not self.enabled then
		return self
	end

	local next = behind(self, source)
	if next == nil or (not next:acceptLiquid(self, liquid) and not LiquidJunction.instanceOf(next.block)) then
		return self
	end
	return next:getLiquidDestination(self, liquid)
end

-- Whether x is a LiquidJunction: its class, or a superclass of its class, is LiquidJunction.
@native
function LiquidJunction.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == LiquidJunction then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return LiquidJunction
