--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/maps/filters/SpawnPathFilter.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: none but the language's.

-- Carves a path from each core to each enemy spawn.
local Astar = require("../../ai/Astar")
local Blocks = require("../../content/Blocks")
local CoreBlock = require("../../world/blocks/storage/CoreBlock")
local FilterOption = require("./FilterOption")
local GenerateFilter = require("./GenerateFilter")
local Mathf = require("../../arc/math/Mathf")
local Num = require("../../java/Num")
local Structs = require("../../arc/util/Structs")
local Vars = require("../../Vars")

local SpawnPathFilter = setmetatable({}, GenerateFilter)
SpawnPathFilter.__index = SpawnPathFilter
SpawnPathFilter.className = "SpawnPathFilter"

function SpawnPathFilter.construct(self: any)
	GenerateFilter.construct(self)
	self.radius = 3
	self.block = Blocks.air
end

function SpawnPathFilter.new(): any
	local self = setmetatable({}, SpawnPathFilter)
	SpawnPathFilter.construct(self)
	return self
end

function SpawnPathFilter.options(self: any): { any }
	return {
		FilterOption.SliderOption
			.new("radius", function(): number
				return self.radius
			end, function(f: number)
				self.radius = Num.toInt(f)
			end, 1, 20, 1)
			:display(),
		FilterOption.BlockOption.new("wall", function(): any
			return self.block
		end, function(b: any)
			self.block = b
		end, FilterOption.wallsOnly),
	}
end

-- Iconc.blockCoreZone.
function SpawnPathFilter.icon(_self: any): string
	return utf8.char(63159)
end

function SpawnPathFilter.apply(self: any, tiles: any, _input: any)
	local world: any = Vars.world
	local cores: { any } = {}
	local spawns: { any } = {}

	for _, tile in tiles do
		if tile:overlay() == Blocks.spawn then
			table.insert(spawns, tile)
		end
		if CoreBlock.instanceOf(tile:block()) and tile:team() ~= Vars.state.rules.waveTeam then
			table.insert(cores, tile)
		end
	end

	local radius = self.radius
	for _, core in cores do
		for _, spawnTile in spawns do
			local path = Astar.pathfind(
				core.x,
				core.y,
				spawnTile.x,
				spawnTile.y,
				function(t: any): number
					return if t:solid() then 100 else 1
				end,
				Astar.manhattan,
				function(tile: any): boolean
					return not tile:floor():isDeep()
				end
			)
			for _, tile in path do
				for x = -radius, radius do
					for y = -radius, radius do
						local wx, wy = tile.x + x, tile.y + y
						if Structs.inBounds(wx, wy, world:width(), world:height()) and Mathf.within(x, y, radius) then
							local other = tiles:getn(wx, wy)
							if not other:synthetic() then
								other:setBlock(self.block)
							end
						end
					end
				end
			end
		end
	end
end

function SpawnPathFilter.isPost(_self: any): boolean
	return true
end

return SpawnPathFilter
