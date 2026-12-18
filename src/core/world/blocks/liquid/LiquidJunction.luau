--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/liquid/LiquidJunction.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: partial: the data, the liquid bar's removal and icons; no building or stats.

-- The conduits' crossing: liquid passes straight through to the conduit on the
-- other side without the junction holding any, so it carries no liquid bar.
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - The building: LiquidJunctionBuild, upstream's inner class, comes with the
--     buildings, and with it the pass-through.
--   - Stats: setStats (upstream's drops the liquid capacity stat past Block's,
--     which errors first). UI: setBars stores Block's bars without the liquid
--     one; each bar's contents error, as every bar's do.
local Block = require("../../Block")
local LiquidBlock = require("./LiquidBlock")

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

function LiquidJunction.setStats(_self: LiquidJunction)
	notPorted("Stats")
end

function LiquidJunction.setBars(self: LiquidJunction)
	Block.setBars(self)
	self:removeBar("liquid")
end

function LiquidJunction.icons(self: LiquidJunction): { any }
	return { self.region }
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
