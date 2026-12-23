--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/environment/RemoveOre.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-11. Changes: partial: all but the drawing.

-- The editor's tool that removes an overlay (an ore) from a tile.
--
-- Partial (port/status.json), each missing path erroring "not yet ported (<what>)": drawPlan
-- (rendering).
local Blocks = require("../../../content/Blocks")
local Draw = require("../../../arc/graphics/g2d/Draw")
local Fx = require("../../../content/Fx")
local Num = require("../../../java/Num")
local OverlayFloor = require("./OverlayFloor")

local RemoveOre = setmetatable({}, OverlayFloor)
RemoveOre.__index = RemoveOre

export type RemoveOre = any

function RemoveOre.construct(self: RemoveOre, name: string)
	OverlayFloor.construct(self, name)

	self.allowRectanglePlacement = true
	self.placeEffect = Fx.rotateBlock
	self.instantBuild = true
	self.ignoreBuildDarkness = true
	self.placeableLiquid = true
	self.inEditor = false
	self.variants = 0
end

function RemoveOre.new(name: string): RemoveOre
	local self = setmetatable({}, RemoveOre)
	RemoveOre.construct(self, name)
	return self
end

function RemoveOre.drawPlan(self: RemoveOre, plan: any, list: any, valid: boolean, alpha: number)
	Draw.reset()
	Draw.alpha(alpha * (if valid then 1 else Num.f32(0.2)))
	local prevScale = Draw.sclField
	Draw.sclField *= plan.animScale
	self:drawPlanRegion(plan, list)
	Draw.sclField = prevScale
	Draw.reset()
end

function RemoveOre.canPlaceOn(_self: RemoveOre, tile: any, _team: any, _rotation: number): boolean
	return tile:overlay() ~= Blocks.air
end

function RemoveOre.canReplace(_self: RemoveOre, _other: any): boolean
	return true
end

function RemoveOre.placeEnded(_self: RemoveOre, tile: any, _builder: any, _rotation: number, _config: any)
	tile:setOverlay(Blocks.air)
end

return RemoveOre
