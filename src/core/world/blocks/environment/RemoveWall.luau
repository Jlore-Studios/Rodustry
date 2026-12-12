--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/environment/RemoveWall.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-11. Changes: partial: no drawing or Tile.

-- The editor's tool that removes a wall (a static block) from a tile.
--
-- Partial (port/status.json), each missing path erroring "not yet ported (<what>)": drawPlan (rendering), and
-- canPlaceOn and placeEnded, which read and set the Tile's block.
local Block = require("../../Block")
local Blocks = require("../../../content/Blocks")
local Fx = require("../../../content/Fx")

local RemoveWall = setmetatable({}, Block)
RemoveWall.__index = RemoveWall

export type RemoveWall = any

local function notPorted(what: string): never
	error(`RemoveWall: not yet ported ({what})`, 3)
end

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

function RemoveWall.drawPlan(_self: RemoveWall, _plan: any, _list: any, _valid: boolean, _alpha: number?)
	notPorted("rendering")
end

function RemoveWall.canPlaceOn(_self: RemoveWall, _tile: any, _team: any, _rotation: number): boolean
	-- tile.block() != Blocks.air
	return notPorted("Tile")
end

function RemoveWall.canReplace(_self: RemoveWall, other: any): boolean
	return other ~= Blocks.air and not other:synthetic()
end

function RemoveWall.placeEnded(_self: RemoveWall, _tile: any, _builder: any, _rotation: number, _config: any)
	-- tile.setBlock(Blocks.air), and its overlay too if that's a wall ore
	notPorted("Tile")
end

return RemoveWall
