--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/maps/filters/NoiseFilter.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: apply(GenerateInput) is applyGenerateInput; leaves() is added.
local Blocks = require("../../content/Blocks")
local FilterOption = require("./FilterOption")
local GenerateFilter = require("./GenerateFilter")
local Num = require("../../java/Num")

local f32 = Num.f32

local NoiseFilter = setmetatable({}, GenerateFilter)
NoiseFilter.__index = NoiseFilter
NoiseFilter.className = "NoiseFilter"

function NoiseFilter.construct(self: any)
	GenerateFilter.construct(self)
	self.scl = 40
	self.threshold = 0.5
	self.octaves = 3
	self.falloff = 0.5
	self.tilt = 0
	self.floor = Blocks.stone
	self.block = Blocks.stoneWall
	self.target = Blocks.air
end

function NoiseFilter.new(): any
	local self = setmetatable({}, NoiseFilter)
	NoiseFilter.construct(self)
	return self
end

function NoiseFilter.options(self: any): { any }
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
		end, 0, 1),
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
		FilterOption.SliderOption.new("tilt", function(): number
			return self.tilt
		end, function(f: number)
			self.tilt = f
		end, -4, 4),
		FilterOption.BlockOption.new("target", function(): any
			return self.target
		end, function(b: any)
			self.target = b
		end, FilterOption.anyOptional),
		FilterOption.BlockOption.new("floor", function(): any
			return self.floor
		end, function(b: any)
			self.floor = b
		end, FilterOption.floorsOptional),
		FilterOption.BlockOption.new("wall", function(): any
			return self.block
		end, function(b: any)
			self.block = b
		end, FilterOption.wallsOptional),
	}
end

-- Iconc.blockPebbles.
function NoiseFilter.icon(_self: any): string
	return utf8.char(63686)
end

function NoiseFilter.leaves(self: any, floor: any, block: any, _overlay: any): boolean
	local target = self.target
	return target ~= Blocks.air and floor ~= target and block ~= target
end

function NoiseFilter.applyGenerateInput(self: any, input: any)
	local noise = self:noise(input.x, f32(input.y + f32(input.x * self.tilt)), self.scl, 1, self.octaves, self.falloff)
	local target = self.target

	if noise > self.threshold and (target == Blocks.air or input.floor == target or input.block == target) then
		if self.floor ~= Blocks.air then
			input.floor = self.floor
		end
		if self.block ~= Blocks.air and input.block ~= Blocks.air and not input.block:synthetic() then
			input.block = self.block
		end
	end
end

return NoiseFilter
