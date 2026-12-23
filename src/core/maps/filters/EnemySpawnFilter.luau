--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/maps/filters/EnemySpawnFilter.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: none beyond the language.

-- Selects X spawns from the spawn pool.
local Blocks = require("../../content/Blocks")
local FilterOption = require("./FilterOption")
local GenerateFilter = require("./GenerateFilter")
local IntSeq = require("../../arc/struct/IntSeq")
local Num = require("../../java/Num")

local EnemySpawnFilter = setmetatable({}, GenerateFilter)
EnemySpawnFilter.__index = EnemySpawnFilter
EnemySpawnFilter.className = "EnemySpawnFilter"

function EnemySpawnFilter.construct(self: any)
	GenerateFilter.construct(self)
	self.amount = 1
end

function EnemySpawnFilter.new(): any
	local self = setmetatable({}, EnemySpawnFilter)
	EnemySpawnFilter.construct(self)
	return self
end

function EnemySpawnFilter.options(self: any): { any }
	return {
		FilterOption.SliderOption
			.new("amount", function(): number
				return self.amount
			end, function(f: number)
				self.amount = Num.toInt(f)
			end, 1, 10)
			:display(),
	}
end

-- Iconc.blockSpawn.
function EnemySpawnFilter.icon(_self: any): string
	return utf8.char(63743)
end

function EnemySpawnFilter.apply(self: any, tiles: any, _input: any)
	local spawns = IntSeq.new()
	for _, tile in tiles do
		if tile:overlay() == Blocks.spawn then
			spawns:add(tile:pos())
		end
	end

	spawns:shuffle()

	local used = math.min(spawns.size, self.amount)
	for i = used, spawns.size - 1 do
		local tile = tiles:getp(spawns:get(i))
		tile:clearOverlay()
	end
end

function EnemySpawnFilter.isPost(_self: any): boolean
	return true
end

return EnemySpawnFilter
