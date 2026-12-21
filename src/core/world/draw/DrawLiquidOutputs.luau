--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/draw/DrawLiquidOutputs.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: partial: the no-output paths are live; the regions need the atlas.

-- This must be used in conjunction with another DrawBlock; it only draws outputs: one region per liquid
-- output side. DrawBlock's header covers what is partial: with no output liquids every hook returns as
-- Java's does, load checks the block is a crafter first, and past there the atlas find errors.
local DrawBlock = require("./DrawBlock")

local DrawLiquidOutputs = setmetatable({}, DrawBlock)
DrawLiquidOutputs.__index = DrawLiquidOutputs

export type DrawLiquidOutputs = any

local function notPorted(what: string): never
	error(`DrawLiquidOutputs: not yet ported ({what})`, 3)
end

function DrawLiquidOutputs.construct(self: DrawLiquidOutputs)
	DrawBlock.construct(self)
	self.liquidOutputRegions = nil
end

function DrawLiquidOutputs.new(): DrawLiquidOutputs
	local self = setmetatable({}, DrawLiquidOutputs)
	DrawLiquidOutputs.construct(self)
	return self
end

function DrawLiquidOutputs.draw(_self: DrawLiquidOutputs, build: any)
	local crafter = build.block
	if crafter.outputLiquids == nil then
		return
	end
	return notPorted("rendering")
end

function DrawLiquidOutputs.drawPlanBlock(_self: DrawLiquidOutputs, block: any, _plan: any, _list: any)
	if block.outputLiquids == nil then
		return
	end
	return notPorted("rendering")
end

function DrawLiquidOutputs.load(self: DrawLiquidOutputs, block: any)
	local crafter = self:expectCrafter(block)

	if crafter.outputLiquids == nil then
		return
	end
	return notPorted("Core.atlas")
end

-- Whether x is a DrawLiquidOutputs: its class, or a superclass of its class, is DrawLiquidOutputs.
function DrawLiquidOutputs.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == DrawLiquidOutputs then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return DrawLiquidOutputs
