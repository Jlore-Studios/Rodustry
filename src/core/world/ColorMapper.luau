--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/ColorMapper.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: none.

-- The block a map image's color stands for, by each block's map color: image map loading
-- reads a pixel and asks here. load rebuilds the map from the content (a later block wins a
-- shared color), and opaque black is air whatever a block claims. Held to Java's by
-- data/upstream/vectors/buffers.json, whose cases run load over a loader holding four
-- blocks, two of them sharing a color and one of them black.
local Color = require("../arc/graphics/Color")
local IntMap = require("../arc/struct/IntMap")
local Blocks = require("../content/Blocks")
local Vars = require("../Vars")

local ColorMapper = {}

local color2block = IntMap.new()

function ColorMapper.get(color: number): any
	return color2block:get(color, Blocks.air)
end

function ColorMapper.load()
	color2block:clear()

	for _, block in Vars.content:blocks() do
		color2block:put(block.mapColor:rgba(), block)
	end

	color2block:put(Color.rgba8888(0, 0, 0, 1), Blocks.air)
end

return ColorMapper
