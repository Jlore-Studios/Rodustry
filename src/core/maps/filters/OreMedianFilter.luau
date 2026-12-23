--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/maps/filters/OreMedianFilter.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: apply(GenerateInput) is applyGenerateInput.
local Blocks = require("../../content/Blocks")
local FilterOption = require("./FilterOption")
local GenerateFilter = require("./GenerateFilter")
local IntSeq = require("../../arc/struct/IntSeq")
local Mathf = require("../../arc/math/Mathf")
local Num = require("../../java/Num")
local Vars = require("../../Vars")

local f32 = Num.f32

local OreMedianFilter = setmetatable({}, GenerateFilter)
OreMedianFilter.__index = OreMedianFilter
OreMedianFilter.className = "OreMedianFilter"

function OreMedianFilter.construct(self: any)
	GenerateFilter.construct(self)
	self.radius = 2
	self.percentile = 0.5
end

function OreMedianFilter.new(): any
	local self = setmetatable({}, OreMedianFilter)
	OreMedianFilter.construct(self)
	return self
end

local blocks = IntSeq.new()

function OreMedianFilter.options(self: any): { any }
	return {
		FilterOption.SliderOption.new("radius", function(): number
			return self.radius
		end, function(f: number)
			self.radius = f
		end, 1, 12),
		FilterOption.SliderOption.new("percentile", function(): number
			return self.percentile
		end, function(f: number)
			self.percentile = f
		end, 0, 1),
	}
end

function OreMedianFilter.isBuffered(_self: any): boolean
	return true
end

-- Iconc.blockOreLead.
function OreMedianFilter.icon(_self: any): string
	return utf8.char(63683)
end

function OreMedianFilter.applyGenerateInput(self: any, input: any)
	if input.overlay == Blocks.spawn then
		return
	end

	local cx = Num.idiv(input.x, 2) * 2
	local cy = Num.idiv(input.y, 2) * 2
	if input.overlay ~= Blocks.air then
		local overlay = input.overlay
		if
			not (
				input:tile(cx + 1, cy):overlay() == overlay
				and input:tile(cx, cy):overlay() == overlay
				and input:tile(cx + 1, cy + 1):overlay() == overlay
				and input:tile(cx, cy + 1):overlay() == overlay
				and not input:tile(cx + 1, cy):block():isStatic()
				and not input:tile(cx, cy):block():isStatic()
				and not input:tile(cx + 1, cy + 1):block():isStatic()
				and not input:tile(cx, cy + 1):block():isStatic()
			)
		then
			input.overlay = Blocks.air
		end
	end

	local rad = Num.toInt(self.radius)

	blocks:clear()
	for x = -rad, rad do
		for y = -rad, rad do
			if Mathf.dst2(x, y) > rad * rad then
				continue
			end

			local tile = input:tile(input.x + x, input.y + y)
			if tile:overlay() ~= Blocks.spawn then
				blocks:add(tile:overlay().id)
			end
		end
	end

	blocks:sort()

	local index = math.min(Num.toInt(f32(blocks.size * self.percentile)), blocks.size - 1)
	local overlay = blocks:get(index)

	input.overlay = Vars.content:block(overlay)
end

return OreMedianFilter
