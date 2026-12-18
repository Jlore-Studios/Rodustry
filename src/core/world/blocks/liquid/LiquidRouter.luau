--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/liquid/LiquidRouter.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: partial: the data and icons; no building or drawing.

-- A solid tank that spills what it holds to every neighbour: upstream's router,
-- container and tank are all this class at different capacities.
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - The building: LiquidRouterBuild, upstream's inner class, comes with the
--     buildings, and with it the dumping. Its drawing reads LiquidBlock's
--     drawTiledFrames (LiquidBlock's header).
local LiquidBlock = require("./LiquidBlock")
local Num = require("../../../java/Num")

local f32 = Num.f32

local LiquidRouter = setmetatable({}, LiquidBlock)
LiquidRouter.__index = LiquidRouter

export type LiquidRouter = any

function LiquidRouter.construct(self: LiquidRouter, name: string)
	LiquidBlock.construct(self, name)
	self.liquidPadding = f32(0)

	self.solid = true
	self.noUpdateDisabled = true
	self.canOverdrive = false
	self.floating = true
end

function LiquidRouter.new(name: string): LiquidRouter
	local self = setmetatable({}, LiquidRouter)
	LiquidRouter.construct(self, name)
	return self
end

function LiquidRouter.icons(self: LiquidRouter): { any }
	return { self.bottomRegion, self.region }
end

-- Whether x is a LiquidRouter: its class, or a superclass of its class, is LiquidRouter.
function LiquidRouter.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == LiquidRouter then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return LiquidRouter
