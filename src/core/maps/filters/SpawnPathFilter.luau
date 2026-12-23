--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/maps/filters/SpawnPathFilter.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: partial: the fields, options and flags; carving the path needs Astar.

-- Carves a path from each core to each enemy spawn.
--
-- Partial (port/status.json): apply walks Astar.pathfind's path, so it errors "not yet ported" until Astar lands.
local Blocks = require("../../content/Blocks")
local FilterOption = require("./FilterOption")
local GenerateFilter = require("./GenerateFilter")
local Num = require("../../java/Num")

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

function SpawnPathFilter.apply(_self: any, _tiles: any, _input: any)
	error("SpawnPathFilter: not yet ported (Astar)", 2)
end

function SpawnPathFilter.isPost(_self: any): boolean
	return true
end

return SpawnPathFilter
