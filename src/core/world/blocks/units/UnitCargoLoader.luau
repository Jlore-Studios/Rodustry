--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/units/UnitCargoLoader.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: partial: the data and the units bar slot; no building or placement read.

-- Builds its tethered cargo drone, a manifold by default, which flies
-- this block's items out to the unload points. It holds its items for
-- the drone, so it never outputs them itself.
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - The building: UnitTransportSourceBuild, upstream's inner class,
--     comes with the buildings, and with it unitTetherBlockSpawned and
--     the unit id it writes.
--   - Placement past Block's: canPlaceOn and drawPlace read whether the
--     team may still make the drone (Units, M9).
--   - UI: the units bar is stored by Block's addBar, its contents error,
--     as every bar's do.
local Block = require("../../Block")
local Num = require("../../../java/Num")
local Pal = require("../../../graphics/Pal")
local UnitTypes = require("../../../content/UnitTypes")

local f32 = Num.f32

local UnitCargoLoader = setmetatable({}, Block)
UnitCargoLoader.__index = UnitCargoLoader

export type UnitCargoLoader = any

local function notPorted(what: string): never
	error(`UnitCargoLoader: not yet ported ({what})`, 3)
end

function UnitCargoLoader.construct(self: UnitCargoLoader, name: string)
	Block.construct(self, name)
	self.unitType = UnitTypes.manifold
	self.unitBuildTime = f32(60 * 8)

	self.polyStroke = f32(1.8)
	self.polyRadius = 8
	self.polySides = 6
	self.polyRotateSpeed = 1
	self.polyColor = Pal.accent

	self.solid = true
	self.update = true
	self.hasItems = true
	self.itemCapacity = 200
	self.ambientSound = nil -- Sounds.loopUnitBuilding (sounds aren't ported)
end

function UnitCargoLoader.new(name: string): UnitCargoLoader
	local self = setmetatable({}, UnitCargoLoader)
	UnitCargoLoader.construct(self, name)
	return self
end

function UnitCargoLoader.outputsItems(_self: UnitCargoLoader): boolean
	return false
end

function UnitCargoLoader.setBars(self: UnitCargoLoader)
	Block.setBars(self)

	self:addBar("units", function(_entity: any): any
		return notPorted("UI")
	end)
end

function UnitCargoLoader.canPlaceOn(self: UnitCargoLoader, tile: any, team: any, rotation: number): boolean
	return Block.canPlaceOn(self, tile, team, rotation) and notPorted("Units")
end

function UnitCargoLoader.drawPlace(_self: UnitCargoLoader, _x: number, _y: number, _rotation: number, _valid: boolean)
	notPorted("rendering")
end

function UnitCargoLoader.unitTetherBlockSpawned(_tile: any, _id: number)
	notPorted("buildings")
end

-- Whether x is a UnitCargoLoader: its class, or a superclass of its class, is UnitCargoLoader.
function UnitCargoLoader.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == UnitCargoLoader then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return UnitCargoLoader
