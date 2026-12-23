--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/maps/filters/TerrainFilter.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: apply(GenerateInput) is applyGenerateInput.
local Blocks = require("../../content/Blocks")
local FilterOption = require("./FilterOption")
local GenerateFilter = require("./GenerateFilter")
local Mathf = require("../../arc/math/Mathf")
local Num = require("../../java/Num")

local f32 = Num.f32

local TerrainFilter = setmetatable({}, GenerateFilter)
TerrainFilter.__index = TerrainFilter
TerrainFilter.className = "TerrainFilter"

function TerrainFilter.construct(self: any)
	GenerateFilter.construct(self)
	self.scl = 40
	self.threshold = f32(0.9)
	self.octaves = 3
	self.falloff = 0.5
	self.magnitude = 1
	self.circleScl = f32(2.1)
	self.tilt = 0
	self.floor = Blocks.air
	self.block = Blocks.stoneWall
end

function TerrainFilter.new(): any
	local self = setmetatable({}, TerrainFilter)
	TerrainFilter.construct(self)
	return self
end

function TerrainFilter.options(self: any): { any }
	return {
		FilterOption.SliderOption.new("scale", function(): number
			return self.scl
		end, function(f: number)
			self.scl = f
		end, 1, 500),
		FilterOption.SliderOption.new("mag", function(): number
			return self.magnitude
		end, function(f: number)
			self.magnitude = f
		end, 0, 2),
		FilterOption.SliderOption.new("threshold", function(): number
			return self.threshold
		end, function(f: number)
			self.threshold = f
		end, 0, 1),
		FilterOption.SliderOption.new("circle-scale", function(): number
			return self.circleScl
		end, function(f: number)
			self.circleScl = f
		end, 0, 3),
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
		FilterOption.BlockOption.new("floor", function(): any
			return self.floor
		end, function(b: any)
			self.floor = b
		end, FilterOption.floorsOptional),
		FilterOption.BlockOption.new("wall", function(): any
			return self.block
		end, function(b: any)
			self.block = b
		end, FilterOption.wallsOnly),
	}
end

-- Iconc.blockStoneWall.
function TerrainFilter.icon(_self: any): string
	return utf8.char(63447)
end

function TerrainFilter.applyGenerateInput(self: any, input: any)
	local n = self:noise(
		input.x,
		f32(input.y + f32(input.x * self.tilt)),
		self.scl,
		self.magnitude,
		self.octaves,
		self.falloff
	)
	local dst = Mathf.dst(f32(input.x / input.width), f32(input.y / input.height), 0.5, 0.5)
	local noise = f32(n + f32(dst * self.circleScl))

	if self.floor ~= Blocks.air then
		input.floor = self.floor
	end

	if noise >= self.threshold then
		input.block = self.block
	end
end

return TerrainFilter
