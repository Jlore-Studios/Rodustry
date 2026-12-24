--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/maps/filters/ClearFilter.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: apply(GenerateInput) is applyGenerateInput; leaves() is added.
local Blocks = require("../../content/Blocks")
local FilterOption = require("./FilterOption")
local GenerateFilter = require("./GenerateFilter")

local ClearFilter = setmetatable({}, GenerateFilter)
ClearFilter.__index = ClearFilter
ClearFilter.className = "ClearFilter"

function ClearFilter.construct(self: any)
	GenerateFilter.construct(self)
	self.target = Blocks.stone
	self.replace = Blocks.air
	self.ignore = Blocks.air
end

function ClearFilter.new(): any
	local self = setmetatable({}, ClearFilter)
	ClearFilter.construct(self)
	return self
end

function ClearFilter.options(self: any): { any }
	return {
		FilterOption.BlockOption.new("target", function(): any
			return self.target
		end, function(b: any)
			self.target = b
		end, FilterOption.anyOptional),
		FilterOption.BlockOption.new("replacement", function(): any
			return self.replace
		end, function(b: any)
			self.replace = b
		end, FilterOption.anyOptional),
		FilterOption.BlockOption.new("ignore", function(): any
			return self.ignore
		end, function(b: any)
			self.ignore = b
		end, FilterOption.anyOptional),
	}
end

-- Iconc.blockSnow.
function ClearFilter.icon(_self: any): string
	return utf8.char(63724)
end

function ClearFilter.leaves(self: any, floor: any, block: any, overlay: any): boolean
	local target = self.target
	return block ~= target and floor ~= target and overlay ~= target
end

function ClearFilter.applyGenerateInput(self: any, input: any)
	local target, replace, ignore = self.target, self.replace, self.ignore
	if ignore ~= Blocks.air and (input.block == ignore or input.floor == ignore or input.overlay == ignore) then
		return
	end

	if input.block == target or input.floor == target or (target:isOverlay() and input.overlay == target) then
		-- special case: when air is the result, replace only the overlay or wall
		if replace == Blocks.air then
			if input.overlay == target then
				input.overlay = Blocks.air
			else
				input.block = Blocks.air
			end
		elseif replace:isOverlay() then -- replace the best match based on type
			input.overlay = replace
		elseif replace:isFloor() then
			input.floor = replace
		else
			input.block = replace
		end
	end
end

return ClearFilter
