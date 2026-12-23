--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/environment/RemoveWall.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-11. Changes: partial: all but the drawing.

-- The editor's tool that removes a wall (a static block) from a tile.
--
-- Partial (port/status.json), each missing path erroring "not yet ported (<what>)": drawPlan
-- (rendering).
local Block = require("../../Block")
local Blocks = require("../../../content/Blocks")
local Draw = require("../../../arc/graphics/g2d/Draw")
local Fx = require("../../../content/Fx")
local Num = require("../../../java/Num")

local RemoveWall = setmetatable({}, Block)
RemoveWall.__index = RemoveWall

export type RemoveWall = any

function RemoveWall.construct(self: RemoveWall, name: string)
	Block.construct(self, name)

	self.allowRectanglePlacement = true
	self.placeEffect = Fx.rotateBlock
	self.instantBuild = true
	self.ignoreBuildDarkness = true
	self.placeableLiquid = true
	self.inEditor = false
end

function RemoveWall.new(name: string): RemoveWall
	local self = setmetatable({}, RemoveWall)
	RemoveWall.construct(self, name)
	return self
end

function RemoveWall.drawPlan(self: RemoveWall, plan: any, list: any, valid: boolean, alpha: number)
	Draw.reset()
	Draw.alpha(alpha * (if valid then 1 else Num.f32(0.2)))
	local prevScale = Draw.sclField
	Draw.sclField *= plan.animScale
	self:drawPlanRegion(plan, list)
	Draw.sclField = prevScale
	Draw.reset()
end

function RemoveWall.canPlaceOn(_self: RemoveWall, tile: any, _team: any, _rotation: number): boolean
	return tile:block() ~= Blocks.air
end

function RemoveWall.canReplace(_self: RemoveWall, other: any): boolean
	return other ~= Blocks.air and not other:synthetic()
end

function RemoveWall.placeEnded(_self: RemoveWall, tile: any, _builder: any, _rotation: number, _config: any)
	tile:setBlock(Blocks.air)
	if tile:overlay().wallOre then
		tile:setOverlay(Blocks.air)
	end
end

return RemoveWall
