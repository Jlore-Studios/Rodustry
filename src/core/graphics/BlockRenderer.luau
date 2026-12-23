--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/graphics/BlockRenderer.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: partial: its constants.

-- Draws the world's blocks. Partial (port/status.json): only the constants that the blocks' and the buildings' own
-- drawing reads. Making a renderer errors "not yet ported".
local Color = require("../arc/graphics/Color")
local Num = require("../java/Num")

local BlockRenderer = {}
BlockRenderer.__index = BlockRenderer

-- TODO cracks take up far to much space, so I had to limit it to 7. this means larger blocks won't have cracks - draw
-- tiling mirrored stuff instead?
BlockRenderer.crackRegions = 8
BlockRenderer.maxCrackSize = 7
BlockRenderer.chunkSize = 30
BlockRenderer.maxSpritesPerCacheTile = 6

BlockRenderer.shadowColor = Color.new(0, 0, 0, Num.f32(0.71))
BlockRenderer.blendShadowColor = Color.white:cpy():lerp(Color.black, BlockRenderer.shadowColor.a)

function BlockRenderer.new(): any
	error("BlockRenderer: not yet ported (the renderer)", 2)
end

return BlockRenderer
