--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/maps/filters/MedianFilter.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: apply(GenerateInput) is applyGenerateInput.
local FilterOption = require("./FilterOption")
local GenerateFilter = require("./GenerateFilter")
local IntSeq = require("../../arc/struct/IntSeq")
local Mathf = require("../../arc/math/Mathf")
local Num = require("../../java/Num")
local Vars = require("../../Vars")

local f32 = Num.f32

local MedianFilter = setmetatable({}, GenerateFilter)
MedianFilter.__index = MedianFilter
MedianFilter.className = "MedianFilter"

function MedianFilter.construct(self: any)
	GenerateFilter.construct(self)
	self.radius = 2
	self.percentile = 0.5
end

function MedianFilter.new(): any
	local self = setmetatable({}, MedianFilter)
	MedianFilter.construct(self)
	return self
end

local blocks, floors = IntSeq.new(), IntSeq.new()

function MedianFilter.options(self: any): { any }
	return {
		FilterOption.SliderOption.new("radius", function(): number
			return self.radius
		end, function(f: number)
			self.radius = f
		end, 1, 10),
		FilterOption.SliderOption.new("percentile", function(): number
			return self.percentile
		end, function(f: number)
			self.percentile = f
		end, 0, 1),
	}
end

function MedianFilter.isBuffered(_self: any): boolean
	return true
end

-- Iconc.blockSporePine.
function MedianFilter.icon(_self: any): string
	return utf8.char(63711)
end

function MedianFilter.applyGenerateInput(self: any, input: any)
	local rad = Num.toInt(self.radius)
	blocks:clear()
	floors:clear()
	for x = -rad, rad do
		for y = -rad, rad do
			if Mathf.dst2(x, y) > rad * rad then
				continue
			end

			local tile = input:tile(input.x + x, input.y + y)
			blocks:add(tile:block().id)
			floors:add(tile:floor().id)
		end
	end

	floors:sort()
	blocks:sort()

	local percentile = self.percentile
	local floor = floors:get(math.min(Num.toInt(f32(floors.size * percentile)), floors.size - 1))
	local block = blocks:get(math.min(Num.toInt(f32(blocks.size * percentile)), blocks.size - 1))

	local content = Vars.content
	input.floor = content:block(floor)
	local found: any = content:block(block)
	if not found:synthetic() and not input.block:synthetic() then
		input.block = found
	end
end

return MedianFilter
