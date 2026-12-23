--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/draw/DrawLiquidOutputs.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: none past the language's.

-- This must be used in conjunction with another DrawBlock; it only draws outputs: one region per liquid output side.
local Core = require("../../arc/Core")
local Draw = require("../../arc/graphics/g2d/Draw")
local DrawBlock = require("./DrawBlock")
local Num = require("../../java/Num")

local DrawLiquidOutputs = setmetatable({}, DrawBlock)
DrawLiquidOutputs.__index = DrawLiquidOutputs

export type DrawLiquidOutputs = any

function DrawLiquidOutputs.construct(self: DrawLiquidOutputs)
	DrawBlock.construct(self)
	self.liquidOutputRegions = nil
end

function DrawLiquidOutputs.new(): DrawLiquidOutputs
	local self = setmetatable({}, DrawLiquidOutputs)
	DrawLiquidOutputs.construct(self)
	return self
end

function DrawLiquidOutputs.draw(self: DrawLiquidOutputs, build: any)
	local crafter = build.block
	if crafter.outputLiquids == nil then
		return
	end
	for i = 0, #crafter.outputLiquids - 1 do
		local side = if i < #crafter.liquidOutputDirections then crafter.liquidOutputDirections[i + 1] else -1
		if side ~= -1 then
			local realRot = Num.imod(side + build.rotation, 4)
			Draw.rect(self.liquidOutputRegions[if realRot > 1 then 2 else 1][i + 1], build.x, build.y, realRot * 90)
		end
	end
end

function DrawLiquidOutputs.drawPlanBlock(self: DrawLiquidOutputs, block: any, plan: any, _list: any)
	local crafter = block
	if crafter.outputLiquids == nil then
		return
	end
	for i = 0, #crafter.outputLiquids - 1 do
		local side = if i < #crafter.liquidOutputDirections then crafter.liquidOutputDirections[i + 1] else -1
		if side ~= -1 then
			local realRot = Num.imod((side + plan.rotation), 4)
			Draw.rect(
				self.liquidOutputRegions[if realRot > 1 then 2 else 1][i + 1],
				plan:drawx(),
				plan:drawy(),
				realRot * 90
			)
		end
	end
end

function DrawLiquidOutputs.load(self: DrawLiquidOutputs, block: any)
	local crafter = self:expectCrafter(block)
	if crafter.outputLiquids == nil then
		return
	end
	self.liquidOutputRegions = { {}, {} }
	for i = 0, #crafter.outputLiquids - 1 do
		for j = 1, 2 do
			self.liquidOutputRegions[j][i + 1] =
				Core.atlas:find(block.name .. "-" .. crafter.outputLiquids[i + 1].liquid.name .. "-output" .. j)
		end
	end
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
