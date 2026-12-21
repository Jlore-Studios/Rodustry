--!strict
-- Rodustry: original file (GPL-3.0).
-- ColorMapper (src/core/world/ColorMapper.luau) against ColorMapper.java, from the colorMapper section
-- of data/upstream/vectors/buffers.json (tools/extract/Vectors.java): Java loads four blocks whose map
-- colors are transparent black, red, opaque black and red again (the loader's blocks in that order, the
-- first of them Blocks.air), then asks after each color, opaque black itself, an unclaimed color, 0 and
-- -1. Here the same four stands-ins ride a fake content loader and Blocks.air is pointed at the first
-- for the length of the test.

local fs = require("@lune/fs")
local assert = require("../../assert")
local json = require("../../../tools/json")
local Blocks = require("../../../src/core/content/Blocks")
local Color = require("../../../src/core/arc/graphics/Color")
local ColorMapper = require("../../../src/core/world/ColorMapper")
local Seq = require("../../../src/core/arc/struct/Seq")
local Vars = require("../../../src/core/Vars")

local vectors = json.decode(fs.readFile("data/upstream/vectors/buffers.json"))

return {
	["load maps each color to its last block, and opaque black to air"] = function()
		local varsAny = Vars :: any
		local savedContent, savedAir = varsAny.content, Blocks.air
		local colors = {
			Color.new(0, 0, 0, 0),
			Color.new(1, 0, 0, 1),
			Color.new(0, 0, 0, 1),
			Color.new(1, 0, 0, 1),
		}
		local blocks: { any } = {}
		local seq = Seq.new()
		for i, name in vectors.colorMapper.names do
			blocks[i] = { name = name, mapColor = colors[i] }
			seq:add(blocks[i])
		end
		varsAny.content = {
			blocks = function(_self: any): any
				return seq
			end,
		}
		Blocks.air = blocks[1]

		local ok, err = pcall(function()
			ColorMapper.load()
			for _, entry in vectors.colorMapper.cases do
				local got = ColorMapper.get(entry.color)
				assert.equal(if got == nil then nil else got.name, entry.block, `color {entry.color}`)
			end
			-- The shared red and the black override, by identity.
			assert.truthy(rawequal(ColorMapper.get(Color.rgba8888(1, 0, 0, 1)), blocks[4]), "the later red wins")
			assert.truthy(
				rawequal(ColorMapper.get(Color.rgba8888(0, 0, 0, 1)), blocks[1]),
				"opaque black is air, not the black block"
			)
			-- A second load starts from an empty map: with no blocks, everything is air.
			seq:clear()
			ColorMapper.load()
			assert.truthy(rawequal(ColorMapper.get(Color.rgba8888(1, 0, 0, 1)), blocks[1]))
		end)
		varsAny.content = savedContent
		Blocks.air = savedAir
		if not ok then
			error(err, 0)
		end
	end,
}
