--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/environment/SpawnBlock.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-11. Changes: partial: no drawing.

-- An enemy spawn point, an overlay that only the editor draws.
--
-- Partial (port/status.json): drawBase (rendering) errors "not yet ported".
local OverlayFloor = require("./OverlayFloor")

local SpawnBlock = setmetatable({}, OverlayFloor)
SpawnBlock.__index = SpawnBlock

export type SpawnBlock = any

function SpawnBlock.construct(self: SpawnBlock, name: string)
	OverlayFloor.construct(self, name)
	self.variants = 0
	self.needsSurface = false
end

function SpawnBlock.new(name: string): SpawnBlock
	local self = setmetatable({}, SpawnBlock)
	SpawnBlock.construct(self, name)
	return self
end

function SpawnBlock.drawBase(self: SpawnBlock, tile: any)
	-- tile instanceof EditorTile
	if tile:isEditorTile() then
		OverlayFloor.drawBase(self, tile)
	end
end

return SpawnBlock
