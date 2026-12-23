--!strict
--!native
-- Rodustry: derived from Mindustry core/src/mindustry/maps/filters/ScatterFilter.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: apply(GenerateInput) is applyGenerateInput; leaves() is added.
local Blocks = require("../../content/Blocks")
local FilterOption = require("./FilterOption")
local GenerateFilter = require("./GenerateFilter")
local Num = require("../../java/Num")

local f32 = Num.f32

local ScatterFilter = setmetatable({}, GenerateFilter)
ScatterFilter.__index = ScatterFilter
ScatterFilter.className = "ScatterFilter"

function ScatterFilter.construct(self: any)
	GenerateFilter.construct(self)
	self.chance = f32(0.013)
	self.flooronto = Blocks.air
	self.floor = Blocks.air
	self.block = Blocks.air
end

function ScatterFilter.new(): any
	local self = setmetatable({}, ScatterFilter)
	ScatterFilter.construct(self)
	return self
end

function ScatterFilter.options(self: any): { any }
	return {
		FilterOption.SliderOption.new("chance", function(): number
			return self.chance
		end, function(f: number)
			self.chance = f
		end, 0, 1),
		FilterOption.BlockOption.new("flooronto", function(): any
			return self.flooronto
		end, function(b: any)
			self.flooronto = b
		end, FilterOption.floorsOptional),
		FilterOption.BlockOption.new("floor", function(): any
			return self.floor
		end, function(b: any)
			self.floor = b
		end, FilterOption.floorsOptional),
		FilterOption.BlockOption.new("block", function(): any
			return self.block
		end, function(b: any)
			self.block = b
		end, FilterOption.wallsOresOptional),
	}
end

-- Iconc.blockBoulder.
function ScatterFilter.icon(_self: any): string
	return utf8.char(63435)
end

function ScatterFilter.leaves(self: any, floor: any, block: any, _overlay: any): boolean
	local flooronto = self.flooronto
	return (flooronto ~= Blocks.air and floor ~= flooronto)
		or (self.floor == Blocks.air and (self.block == Blocks.air or block ~= Blocks.air))
end

function ScatterFilter.applyGenerateInput(self: any, input: any)
	local block, floor, flooronto = self.block, self.floor, self.flooronto
	if
		block ~= Blocks.air
		and (input.floor == flooronto or flooronto == Blocks.air)
		and input.block == Blocks.air
		and self:getChance(input.x, input.y) <= self.chance
	then
		if not block:isOverlay() then
			input.block = block
		else
			input.overlay = block
		end
	end

	if
		floor ~= Blocks.air
		and (input.floor == flooronto or flooronto == Blocks.air)
		and self:getChance(input.x, input.y) <= self.chance
	then
		input.floor = floor
	end
end

return ScatterFilter
