--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/maps/filters/DistortFilter.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: apply(GenerateInput) is applyGenerateInput.
local FilterOption = require("./FilterOption")
local GenerateFilter = require("./GenerateFilter")
local Num = require("../../java/Num")

local f32 = Num.f32

local DistortFilter = setmetatable({}, GenerateFilter)
DistortFilter.__index = DistortFilter
DistortFilter.className = "DistortFilter"

function DistortFilter.construct(self: any)
	GenerateFilter.construct(self)
	self.scl = 40
	self.mag = 5
end

function DistortFilter.new(): any
	local self = setmetatable({}, DistortFilter)
	DistortFilter.construct(self)
	return self
end

function DistortFilter.options(self: any): { any }
	return {
		FilterOption.SliderOption.new("scale", function(): number
			return self.scl
		end, function(f: number)
			self.scl = f
		end, 1, 200),
		FilterOption.SliderOption.new("mag", function(): number
			return self.mag
		end, function(f: number)
			self.mag = f
		end, 0.5, 100),
	}
end

function DistortFilter.isBuffered(_self: any): boolean
	return true
end

-- Iconc.blockTendrils.
function DistortFilter.icon(_self: any): string
	return utf8.char(63685)
end

function DistortFilter.applyGenerateInput(self: any, input: any)
	local scl, mag = self.scl, self.mag
	local half = f32(mag / 2)
	local tile = input:tile(
		f32(f32(input.x + self:noise(input, scl, mag)) - half),
		f32(f32(input.y + self:noise(1, input, scl, mag)) - half)
	)

	input.floor = tile:floor()
	if not tile:block():synthetic() and not input.block:synthetic() then
		input.block = tile:block()
	end
	input.overlay = tile:overlay()
end

return DistortFilter
