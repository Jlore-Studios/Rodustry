--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/maps/filters/RiverNoiseFilter.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: apply(GenerateInput) is applyGenerateInput; leaves() is added.
local Blocks = require("../../content/Blocks")
local FilterOption = require("./FilterOption")
local GenerateFilter = require("./GenerateFilter")
local Num = require("../../java/Num")

local f32 = Num.f32

local RiverNoiseFilter = setmetatable({}, GenerateFilter)
RiverNoiseFilter.__index = RiverNoiseFilter
RiverNoiseFilter.className = "RiverNoiseFilter"

function RiverNoiseFilter.construct(self: any)
	GenerateFilter.construct(self)
	self.scl = 40
	self.threshold = 0
	self.threshold2 = f32(0.1)
	self.octaves = 1
	self.falloff = 0.5
	self.floor = Blocks.water
	self.floor2 = Blocks.deepwater
	self.block = Blocks.sandWall
	self.target = Blocks.air
end

function RiverNoiseFilter.new(): any
	local self = setmetatable({}, RiverNoiseFilter)
	RiverNoiseFilter.construct(self)
	return self
end

function RiverNoiseFilter.options(self: any): { any }
	return {
		FilterOption.SliderOption.new("scale", function(): number
			return self.scl
		end, function(f: number)
			self.scl = f
		end, 1, 500),
		FilterOption.SliderOption.new("threshold", function(): number
			return self.threshold
		end, function(f: number)
			self.threshold = f
		end, -1, 1),
		FilterOption.SliderOption.new("threshold2", function(): number
			return self.threshold2
		end, function(f: number)
			self.threshold2 = f
		end, -1, 1),
		FilterOption.SliderOption.new("octaves", function(): number
			return self.octaves
		end, function(f: number)
			self.octaves = f
		end, 1, 10),
		FilterOption.SliderOption.new("falloff", function(): number
			return self.falloff
		end, function(f: number)
			self.falloff = f
		end, 0, 1),
		FilterOption.BlockOption.new("target", function(): any
			return self.target
		end, function(b: any)
			self.target = b
		end, FilterOption.anyOptional),
		FilterOption.BlockOption.new("block", function(): any
			return self.block
		end, function(b: any)
			self.block = b
		end, FilterOption.wallsOptional),
		FilterOption.BlockOption.new("floor", function(): any
			return self.floor
		end, function(b: any)
			self.floor = b
		end, FilterOption.floorsOptional),
		FilterOption.BlockOption.new("floor2", function(): any
			return self.floor2
		end, function(b: any)
			self.floor2 = b
		end, FilterOption.floorsOptional),
	}
end

-- Iconc.blockShallowWater.
function RiverNoiseFilter.icon(_self: any): string
	return utf8.char(63741)
end

function RiverNoiseFilter.leaves(self: any, floor: any, block: any, _overlay: any): boolean
	local target = self.target
	return target ~= Blocks.air and floor ~= target and block ~= target
end

function RiverNoiseFilter.applyGenerateInput(self: any, input: any)
	local noise = self:rnoise(input.x, input.y, Num.toInt(self.octaves), self.scl, self.falloff, 1)
	local target = self.target

	if noise >= self.threshold and (target == Blocks.air or input.floor == target or input.block == target) then
		if self.floor ~= Blocks.air then
			input.floor = self.floor
		end

		if input.block.solid and self.block ~= Blocks.air and input.block ~= Blocks.air then
			input.block = self.block
		end

		if noise >= self.threshold2 and self.floor2 ~= Blocks.air then
			input.floor = self.floor2
		end
	end
end

return RiverNoiseFilter
