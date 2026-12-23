--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/maps/filters/BlendFilter.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: apply(GenerateInput) is applyGenerateInput.
local Blocks = require("../../content/Blocks")
local FilterOption = require("./FilterOption")
local GenerateFilter = require("./GenerateFilter")
local Num = require("../../java/Num")

local BlendFilter = setmetatable({}, GenerateFilter)
BlendFilter.__index = BlendFilter
BlendFilter.className = "BlendFilter"

function BlendFilter.construct(self: any)
	GenerateFilter.construct(self)
	self.radius = 2
	self.block = Blocks.sand
	self.floor = Blocks.sandWater
	self.ignore = Blocks.air
end

function BlendFilter.new(): any
	local self = setmetatable({}, BlendFilter)
	BlendFilter.construct(self)
	return self
end

function BlendFilter.options(self: any): { any }
	return {
		FilterOption.SliderOption.new("radius", function(): number
			return self.radius
		end, function(f: number)
			self.radius = f
		end, 1, 10),
		FilterOption.BlockOption.new("block", function(): any
			return self.block
		end, function(b: any)
			self.block = b
		end, FilterOption.anyOptional),
		FilterOption.BlockOption.new("floor", function(): any
			return self.floor
		end, function(b: any)
			self.floor = b
		end, FilterOption.anyOptional),
		FilterOption.BlockOption.new("ignore", function(): any
			return self.ignore
		end, function(b: any)
			self.ignore = b
		end, FilterOption.anyOptional),
	}
end

function BlendFilter.isBuffered(_self: any): boolean
	return true
end

-- Iconc.blockSandFloor.
function BlendFilter.icon(_self: any): string
	return utf8.char(63102)
end

function BlendFilter.applyGenerateInput(self: any, input: any)
	local block, floor, ignore = self.block, self.floor, self.ignore
	if
		input.floor == block
		or block == Blocks.air
		or input.floor == ignore
		or (not floor:isFloor() and (input.block == block or input.block == ignore))
	then
		return
	end

	local rad = Num.toInt(self.radius)

	local function find(): boolean
		for x = -rad, rad do
			for y = -rad, rad do
				if x * x + y * y > rad * rad then
					continue
				end
				local tile = input:tile(input.x + x, input.y + y)

				if tile:floor() == block or tile:block() == block or tile:overlay() == block then
					return true
				end
			end
		end
		return false
	end

	if find() then
		if not floor:isFloor() then
			input.block = floor
		else
			input.floor = floor
		end
	end
end

return BlendFilter
