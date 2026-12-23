--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/environment/RemoveOre.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-11. Changes: partial: all but the drawing.

-- The editor's tool that removes an overlay (an ore) from a tile.
--
-- Partial (port/status.json), each missing path erroring "not yet ported (<what>)": drawPlan
-- (rendering). placeEnded's tile write is the world lane's, and errors until it lands.
local Blocks = require("../../../content/Blocks")
local Fx = require("../../../content/Fx")
local OverlayFloor = require("./OverlayFloor")

local RemoveOre = setmetatable({}, OverlayFloor)
RemoveOre.__index = RemoveOre

export type RemoveOre = any

local function notPorted(what: string): never
	error(`RemoveOre: not yet ported ({what})`, 3)
end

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

function RemoveOre.drawPlan(_self: RemoveOre, _plan: any, _list: any, _valid: boolean, _alpha: number?)
	notPorted("rendering")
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
