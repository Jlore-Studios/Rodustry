--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/liquid/LiquidJunction.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: partial: the data, setStats, the liquid bar's removal, icons and building; no drawing.

-- The conduits' crossing: liquid passes straight through to the conduit on the
-- other side without the junction holding any, so it carries no liquid bar.
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - Rendering: the building's draw.
--   - UI: setBars stores Block's bars without the liquid
--     one; each bar's contents error, as every bar's do.
local Block = require("../../Block")
local Building: any = require("../../../entities/Building")
local LiquidBlock = require("./LiquidBlock")
local Stat = require("../../meta/Stat")

local LiquidJunction = setmetatable({}, LiquidBlock)
LiquidJunction.__index = LiquidJunction

export type LiquidJunction = any

local function notPorted(what: string): never
	error(`LiquidJunction: not yet ported ({what})`, 3)
end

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

function LiquidJunctionBuild.draw(_self: any)
	notPorted("rendering")
end

function LiquidJunctionBuild.getLiquidDestination(self: any, source: any, liquid: any): any
	if not self.enabled then
		return self
	end

	local dir = (source:relativeTo(self.tile.x, self.tile.y) + 4) % 4
	local next = self:nearby(dir)
	if next == nil or (not next:acceptLiquid(self, liquid) and not LiquidJunction.instanceOf(next.block)) then
		return self
	end
	return next:getLiquidDestination(self, liquid)
end

-- Whether x is a LiquidJunction: its class, or a superclass of its class, is LiquidJunction.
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
