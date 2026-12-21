--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/sandbox/LiquidVoid.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: partial: the data and the bar removal; no building.

-- The sandbox liquid sink: it accepts whatever liquid its neighbours hand
-- it and destroys it, counting it only as flow, so it carries no liquid
-- bar. It extends Block, not LiquidBlock, as upstream's does.
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - The building: LiquidVoidBuild, upstream's inner class, comes with
--     the buildings, and with it the accepting and the flow counts.
local Block = require("../../Block")
local BlockGroup = require("../../meta/BlockGroup")
local Env = require("../../meta/Env")

local LiquidVoid = setmetatable({}, Block)
LiquidVoid.__index = LiquidVoid

export type LiquidVoid = any

function LiquidVoid.construct(self: LiquidVoid, name: string)
	Block.construct(self, name)
	self.hasLiquids = true
	self.solid = true
	self.update = true
	self.group = BlockGroup.liquids
	self.envEnabled = Env.any
	self.liquidCapacity = 10000
end

function LiquidVoid.new(name: string): LiquidVoid
	local self = setmetatable({}, LiquidVoid)
	LiquidVoid.construct(self, name)
	return self
end

function LiquidVoid.setBars(self: LiquidVoid)
	Block.setBars(self)
	self:removeBar("liquid")
end

-- Whether x is a LiquidVoid: its class, or a superclass of its class, is LiquidVoid.
function LiquidVoid.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == LiquidVoid then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return LiquidVoid
