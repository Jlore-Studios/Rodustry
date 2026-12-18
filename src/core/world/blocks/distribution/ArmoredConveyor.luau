--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/distribution/ArmoredConveyor.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: partial: the data and blends; no building.

-- A conveyor with sides: it takes items only from conveyors and from blocks facing
-- it head-on, so its blending is the armored one.
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - The building: ArmoredConveyorBuild, upstream's inner class, comes with the
--     buildings; its side rule for acceptItem comes with it.
--   - Edges: blendsArmored past the spots facing each other, as Autotiler's does,
--     and blends through lookingAt (Autotiler's header).
local Conveyor = require("./Conveyor")
local Geometry = require("../../../arc/math/geom/Geometry")
local Point2 = require("../../../arc/math/geom/Point2")

local ArmoredConveyor = setmetatable({}, Conveyor)
ArmoredConveyor.__index = ArmoredConveyor

export type ArmoredConveyor = any

local function notPorted(what: string): never
	error(`ArmoredConveyor: not yet ported ({what})`, 3)
end

function ArmoredConveyor.construct(self: ArmoredConveyor, name: string)
	Conveyor.construct(self, name)
	self.noSideBlend = true
end

function ArmoredConveyor.new(name: string): ArmoredConveyor
	local self = setmetatable({}, ArmoredConveyor)
	ArmoredConveyor.construct(self, name)
	return self
end

function ArmoredConveyor.blends(
	self: ArmoredConveyor,
	tile: any,
	rotation: number,
	otherx: number,
	othery: number,
	otherrot: number,
	otherblock: any
): boolean
	return (otherblock:outputsItems() and self:blendsArmored(tile, rotation, otherx, othery, otherrot, otherblock))
		or (self:lookingAt(tile, rotation, otherx, othery, otherblock) and otherblock.hasItems)
end

function ArmoredConveyor.blendsArmored(
	_self: ArmoredConveyor,
	tile: any,
	rotation: number,
	otherx: number,
	othery: number,
	otherrot: number,
	otherblock: any
): boolean
	if Point2.equals(tile.x + Geometry.d4(rotation).x, tile.y + Geometry.d4(rotation).y, otherx, othery) then
		return true
	end
	-- Past here upstream reads the other block's facing edge (Edges), unless the
	-- other block outputs to its rotation, which closes that clause first.
	if not otherblock:rotatedOutput(otherx, othery, tile) then
		return notPorted("Edges")
	end
	return Conveyor.instanceOf(otherblock)
		and Point2.equals(otherx + Geometry.d4(otherrot).x, othery + Geometry.d4(otherrot).y, tile.x, tile.y)
end

-- Whether x is an ArmoredConveyor: its class, or a superclass of its class, is ArmoredConveyor.
function ArmoredConveyor.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == ArmoredConveyor then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return ArmoredConveyor
