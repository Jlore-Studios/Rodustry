--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/maps/filters/CoreSpawnFilter.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: none beyond the language.

-- Selects X spawns from the core spawn pool.
local CoreBlock = require("../../world/blocks/storage/CoreBlock")
local GenerateFilter = require("./GenerateFilter")
local IntSeq = require("../../arc/struct/IntSeq")
local Vars = require("../../Vars")

local CoreSpawnFilter = setmetatable({}, GenerateFilter)
CoreSpawnFilter.__index = CoreSpawnFilter
CoreSpawnFilter.className = "CoreSpawnFilter"

function CoreSpawnFilter.construct(self: any)
	GenerateFilter.construct(self)
	self.amount = 1
end

function CoreSpawnFilter.new(): any
	local self = setmetatable({}, CoreSpawnFilter)
	CoreSpawnFilter.construct(self)
	return self
end

-- Disabled upstream until necessary: an amount slider, 1 to 10.
function CoreSpawnFilter.options(_self: any): { any }
	return {}
end

-- Iconc.blockCoreShard.
function CoreSpawnFilter.icon(_self: any): string
	return utf8.char(63593)
end

function CoreSpawnFilter.apply(self: any, tiles: any, _input: any)
	local spawns = IntSeq.new()
	for _, tile in tiles do
		if tile:team() == Vars.state.rules.defaultTeam and CoreBlock.instanceOf(tile:block()) and tile:isCenter() then
			spawns:add(tile:pos())
		end
	end

	spawns:shuffle()

	local used = math.min(spawns.size, self.amount)
	for i = used, spawns.size - 1 do
		tiles:getp(spawns:get(i)):remove()
	end
end

function CoreSpawnFilter.isPost(_self: any): boolean
	return true
end

return CoreSpawnFilter
