--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/distribution/StackRouter.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: partial: the data; no building or glow drawing.

-- A duct router that waits for a full stack: it holds up to ten of one item, then
-- unloads them after its offload time, glowing while powered.
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - The building: StackRouterBuild, upstream's inner class, comes with the
--     buildings, and with it the stacking, the offload and the glow. The glow
--     region stays nil, as every block's regions do.
local DuctRouter = require("./DuctRouter")
local Num = require("../../../java/Num")
local Pal = require("../../../graphics/Pal")

local f32 = Num.f32

local StackRouter = setmetatable({}, DuctRouter)
StackRouter.__index = StackRouter

export type StackRouter = any

function StackRouter.construct(self: StackRouter, name: string)
	DuctRouter.construct(self, name)
	self.baseEfficiency = 0

	self.glowRegion = nil
	self.glowAlpha = f32(1)
	self.glowColor = Pal.redLight

	self.itemCapacity = 10
	self.drawDynamic = true
end

function StackRouter.new(name: string): StackRouter
	local self = setmetatable({}, StackRouter)
	StackRouter.construct(self, name)
	return self
end

-- Whether x is a StackRouter: its class, or a superclass of its class, is StackRouter.
function StackRouter.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == StackRouter then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return StackRouter
