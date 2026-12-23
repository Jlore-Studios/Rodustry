--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/maps/filters/OreFilter.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: apply(GenerateInput) is applyGenerateInput; leaves() is added.
local Blocks = require("../../content/Blocks")
local FilterOption = require("./FilterOption")
local GenerateFilter = require("./GenerateFilter")
local Num = require("../../java/Num")

local f32 = Num.f32

local OreFilter = setmetatable({}, GenerateFilter)
OreFilter.__index = OreFilter
OreFilter.className = "OreFilter"

function OreFilter.construct(self: any)
	GenerateFilter.construct(self)
	self.scl = 23
	self.threshold = f32(0.81)
	self.octaves = 2
	self.falloff = f32(0.3)
	self.tilt = 0
	self.ore = Blocks.oreCopper
	self.target = Blocks.air
end

function OreFilter.new(): any
	local self = setmetatable({}, OreFilter)
	OreFilter.construct(self)
	return self
end

function OreFilter.options(self: any): { any }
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
		FilterOption.BlockOption.new("ore", function(): any
			return self.ore
		end, function(b: any)
			self.ore = b
		end, FilterOption.oresOnly),
		FilterOption.BlockOption.new("target", function(): any
			return self.target
		end, function(b: any)
			self.target = b
		end, FilterOption.oresFloorsOptional),
	}
end

-- Iconc.blockOreCopper.
function OreFilter.icon(_self: any): string
	return utf8.char(63684)
end

function OreFilter.leaves(self: any, floor: any, _block: any, overlay: any): boolean
	local target = self.target
	return overlay == Blocks.spawn or (target ~= Blocks.air and floor ~= target and overlay ~= target)
end

function OreFilter.applyGenerateInput(self: any, input: any)
	local noise = self:noise(input.x, f32(input.y + f32(input.x * self.tilt)), self.scl, 1, self.octaves, self.falloff)
	local target = self.target

	if
		noise > self.threshold
		and input.overlay ~= Blocks.spawn
		and (target == Blocks.air or input.floor == target or input.overlay == target)
		and input.floor:asFloor():hasSurface()
	then
		input.overlay = self.ore
	end
end

return OreFilter
