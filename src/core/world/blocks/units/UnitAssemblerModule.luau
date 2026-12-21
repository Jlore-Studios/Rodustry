--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/units/UnitAssemblerModule.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: partial: the data, setStats and icons; no building or link.

-- One dock of a unit assembler: it takes a payload in and passes it to
-- the assembler whose area it borders, and its tier, with the other
-- modules', picks the assembler's plan.
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - The building: UnitAssemblerModuleBuild, upstream's inner class,
--     comes with the buildings.
--   - The link: getLink asks Vars.indexer for the team's assemblers, so
--     canPlaceOn and drawPlace wait with it.
--   - Rendering: drawPlanRegion and the side regions.
local PayloadBlock = require("../payloads/PayloadBlock")
local Stat = require("../../meta/Stat")

local UnitAssemblerModule = setmetatable({}, PayloadBlock)
UnitAssemblerModule.__index = UnitAssemblerModule

export type UnitAssemblerModule = any

local function notPorted(what: string): never
	error(`UnitAssemblerModule: not yet ported ({what})`, 3)
end

function UnitAssemblerModule.construct(self: UnitAssemblerModule, name: string)
	PayloadBlock.construct(self, name)
	self.sideRegion1 = nil
	self.sideRegion2 = nil

	self.tier = 1

	self.rotate = true
	self.rotateDraw = false
	self.acceptsPayload = true
end

function UnitAssemblerModule.new(name: string): UnitAssemblerModule
	local self = setmetatable({}, UnitAssemblerModule)
	UnitAssemblerModule.construct(self, name)
	return self
end

function UnitAssemblerModule.setStats(self: UnitAssemblerModule)
	PayloadBlock.setStats(self)

	self.stats:add(Stat.moduleTier, self.tier)
end

function UnitAssemblerModule.drawPlace(
	_self: UnitAssemblerModule,
	_x: number,
	_y: number,
	_rotation: number,
	_valid: boolean
)
	notPorted("rendering")
end

function UnitAssemblerModule.canPlaceOn(self: UnitAssemblerModule, tile: any, team: any, rotation: number): boolean
	return self:getLink(team, tile.x, tile.y, rotation) ~= nil
end

function UnitAssemblerModule.drawPlanRegion(_self: UnitAssemblerModule, _plan: any, _list: any)
	notPorted("rendering")
end

function UnitAssemblerModule.icons(self: UnitAssemblerModule): { any }
	return { self.region, self.topRegion }
end

function UnitAssemblerModule.getLink(
	_self: UnitAssemblerModule,
	_team: any,
	_x: number,
	_y: number,
	_rotation: number
): any
	return notPorted("the world")
end

-- Whether x is a UnitAssemblerModule: its class, or a superclass of its class, is UnitAssemblerModule.
function UnitAssemblerModule.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == UnitAssemblerModule then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return UnitAssemblerModule
