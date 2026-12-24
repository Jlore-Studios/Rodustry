--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/distribution/ArmoredConveyor.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: one that stands still can be waited for, and asks once where a source is.

-- A conveyor with sides: it takes items only from conveyors and from blocks facing
-- it head-on, so its blending is the armored one.
local BeltFlow = require("./BeltFlow")
local Conveyor = require("./Conveyor")
local Edges = require("../../Edges")
local Geometry = require("../../../arc/math/geom/Geometry")
local Idle = require("../../../entities/Idle")
local Point2 = require("../../../arc/math/geom/Point2")

local ArmoredConveyor = setmetatable({}, Conveyor)
ArmoredConveyor.__index = ArmoredConveyor

export type ArmoredConveyor = any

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
	-- Past here upstream reads the other block's facing edge, unless the other
	-- block outputs to its rotation, which closes that clause first. Java calls
	-- getFacingEdge twice there; it only reads the grid, so once answers for both.
	if not otherblock:rotatedOutput(otherx, othery, tile) then
		local facing = Edges.getFacingEdge(otherblock, otherx, othery, tile)
		return facing ~= nil and facing:relativeTo(tile) == rotation
	end
	return Conveyor.instanceOf(otherblock)
		and Point2.equals(otherx + Geometry.d4(otherrot).x, othery + Geometry.d4(otherrot).y, tile.x, tile.y)
end

-- Java's ArmoredConveyor.ArmoredConveyorBuild.
local ArmoredConveyorBuild = setmetatable({}, Conveyor.ConveyorBuild)
ArmoredConveyorBuild.__index = ArmoredConveyorBuild
ArmoredConveyor.ArmoredConveyorBuild = ArmoredConveyorBuild
ArmoredConveyor.buildClass = ArmoredConveyorBuild

function ArmoredConveyorBuild.acceptItem(self: any, source: any, item: any): boolean
	-- What it said of the source it keeps as `side`: 0 for one that faces it.
	return Conveyor.ConveyorBuild.acceptItem(self, source, item)
		and (self.side == 0 or Conveyor.instanceOf(source.block))
end

Idle.accepting(ArmoredConveyorBuild, Conveyor.watched)
BeltFlow.join(ArmoredConveyorBuild, Conveyor.sideOf, function(source: any): boolean
	return Conveyor.instanceOf(source.block)
end)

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
