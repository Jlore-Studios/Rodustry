--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/maps/filters/RandomItemFilter.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: none beyond the language.
local CoreBlock = require("../../world/blocks/storage/CoreBlock")
local GenerateFilter = require("./GenerateFilter")
local Mathf = require("../../arc/math/Mathf")
local Num = require("../../java/Num")
local Seq = require("../../arc/struct/Seq")
local StorageBlock = require("../../world/blocks/storage/StorageBlock")

local f32 = Num.f32

local RandomItemFilter = setmetatable({}, GenerateFilter)
RandomItemFilter.__index = RandomItemFilter
RandomItemFilter.className = "RandomItemFilter"

function RandomItemFilter.construct(self: any)
	GenerateFilter.construct(self)
	-- ItemStacks.
	self.drops = Seq.new()
	self.chance = f32(0.3)
end

function RandomItemFilter.new(): any
	local self = setmetatable({}, RandomItemFilter)
	RandomItemFilter.construct(self)
	return self
end

function RandomItemFilter.options(_self: any): { any }
	return {}
end

function RandomItemFilter.apply(self: any, tiles: any, _input: any)
	for _, tile in tiles do
		if StorageBlock.instanceOf(tile:block()) and not CoreBlock.instanceOf(tile:block()) then
			for _, stack in self.drops do
				if Mathf.chance(self.chance) then
					tile.build.items:add(stack.item, math.min(Mathf.randomInt(stack.amount), tile:block().itemCapacity))
				end
			end
		end
	end
end

function RandomItemFilter.isPost(_self: any): boolean
	return true
end

return RandomItemFilter
