--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/Autotiler.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: partial: SliceMode, the holder and the pure defaults; no Tile or regions.

-- How a block's sprite joins its neighbours: the blends() a block defines, and the default
-- blending, slicing and facing reads around it.
--
-- The translation: an interface's defaults live here, and a block that implements Autotiler
-- copies the ones it doesn't define (CLAUDE.md, rule 3). The blends overloads are blends
-- (the abstract blends(tile, rotation, otherx, othery, otherrot, otherblock) each class
-- defines, so it isn't here), blendsBuildPlan (the BuildPlan[] one) and blendsInt (the
-- direction one). SliceMode is the nested enum, and AutotilerHolder the nested holder.
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - The world and plans: getTiling, buildBlending, blendsBuildPlan and blendsInt read a
--     Tile's neighbours and the input handler's plans.
--   - Rendering: sliced, topHalf and botHalf cut TextureRegions through Tmp.tr1, and no
--     regions are ported.
local Edges = require("../Edges")
local Geometry = require("../../arc/math/geom/Geometry")
local JavaEnum = require("../../java/JavaEnum")
local Point2 = require("../../arc/math/geom/Point2")

local Autotiler = {}

local function notPorted(what: string): never
	error(`Autotiler: not yet ported ({what})`, 3)
end

-- The mode to slice a texture at.
Autotiler.SliceMode = table.freeze({
	none = JavaEnum.value("none", 0),
	bottom = JavaEnum.value("bottom", 1),
	top = JavaEnum.value("top", 2),
})

-- Holds some static temporary variables, required due to some RoboVM bugs. blendFinder is
-- upstream's: it records the plan in each of the four spots around the plan being tiled.
local AutotilerHolder = {}
AutotilerHolder.blendresult = { 0, 0, 0, 0, 0 }
AutotilerHolder.directionals = {}
AutotilerHolder.plan = nil
AutotilerHolder.blendFinder = function(other: any): boolean
	local plan: any = AutotilerHolder.plan
	if other.breaking or other == plan then
		return false
	end

	local i = 0
	for _, point in Geometry.d4Field do
		local x, y = plan.x + point.x, plan.y + point.y
		if
			x >= other.x - (other.block.size - 1) // 2
			and x <= other.x + (other.block.size // 2)
			and y >= other.y - (other.block.size - 1) // 2
			and y <= other.y + (other.block.size // 2)
		then
			AutotilerHolder.directionals[i + 1] = other
		end
		i += 1
	end

	--this technically doesn't "find" anything, since it needs to scan up to 4 conveyors in every direction.
	return false
end
Autotiler.AutotilerHolder = AutotilerHolder

function Autotiler.sliced(_self: any, _input: any, _mode: any): any
	return notPorted("rendering")
end

function Autotiler.topHalf(_self: any, _input: any): any
	return notPorted("rendering")
end

function Autotiler.botHalf(_self: any, _input: any): any
	return notPorted("rendering")
end

function Autotiler.getTiling(_self: any, _plan: any, _list: any): any
	return notPorted("World")
end

function Autotiler.buildBlending(_self: any, _tile: any, _rotation: number, _directional: any, _world: boolean): any
	return notPorted("World")
end

-- Transforms the autotiler setting the connection and the y-scale. bits keeps Java's
-- indices in its comments: bits[1] (Java's bits[0]) the connection, bits[3] (Java's
-- bits[2]) the y scale.
function Autotiler.transformCase(_self: any, num: number, bits: { number })
	if num == 0 then
		bits[1] = 3
	elseif num == 1 then
		bits[1] = 4
	elseif num == 2 then
		bits[1] = 2
	elseif num == 3 then
		bits[1] = 2
		bits[3] = -1
	elseif num == 4 then
		bits[1] = 1
		bits[3] = -1
	elseif num == 5 then
		bits[1] = 1
	end
end

-- Check if a position is facing the secondary position at a rotation.
function Autotiler.facing(_self: any, x: number, y: number, rotation: number, x2: number, y2: number): boolean
	return Point2.equals(x + Geometry.d4(rotation).x, y + Geometry.d4(rotation).y, x2, y2)
end

function Autotiler.blendsBuildPlan(
	_self: any,
	_tile: any,
	_rotation: number,
	_directional: any,
	_direction: number,
	_checkWorld: boolean
): boolean
	return notPorted("World")
end

function Autotiler.blendsInt(_self: any, _tile: any, _rotation: number, _direction: number): boolean
	return notPorted("World")
end

function Autotiler.blendsArmored(
	_self: any,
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
	-- Past here upstream reads the other block's facing edge, unless the other block
	-- outputs to its rotation, which closes that clause first. Java calls
	-- getFacingEdge twice there; it only reads the grid, so once answers for both.
	if not otherblock:rotatedOutput(otherx, othery, tile) then
		local facing = Edges.getFacingEdge(otherblock, otherx, othery, tile)
		return facing ~= nil and facing:relativeTo(tile) == rotation
	end
	return Point2.equals(otherx + Geometry.d4(otherrot).x, othery + Geometry.d4(otherrot).y, tile.x, tile.y)
end

-- Whether this other block is *not* looking at this one.
function Autotiler.notLookingAt(
	_self: any,
	tile: any,
	_rotation: number,
	otherx: number,
	othery: number,
	otherrot: number,
	otherblock: any
): boolean
	return not (
		otherblock:rotatedOutput(otherx, othery, tile)
		and Point2.equals(otherx + Geometry.d4(otherrot).x, othery + Geometry.d4(otherrot).y, tile.x, tile.y)
	)
end

-- Whether this tile is looking at the other tile, or the other tile is looking at this
-- one. If the other tile does not rotate, it is always considered to be facing this one.
function Autotiler.lookingAtEither(
	_self: any,
	tile: any,
	rotation: number,
	otherx: number,
	othery: number,
	otherrot: number,
	otherblock: any
): boolean
	return --block is facing the other
		Point2.equals(tile.x + Geometry.d4(rotation).x, tile.y + Geometry.d4(rotation).y, otherx, othery)
			--does not output to rotated direction
			or not otherblock:rotatedOutput(otherx, othery, tile)
			--other block is facing this one
			or Point2.equals(otherx + Geometry.d4(otherrot).x, othery + Geometry.d4(otherrot).y, tile.x, tile.y)
end

function Autotiler.lookingAt(
	_self: any,
	tile: any,
	rotation: number,
	otherx: number,
	othery: number,
	otherblock: any
): boolean
	local facing = Edges.getFacingEdge(otherblock, otherx, othery, tile)
	return facing ~= nil
		and Point2.equals(tile.x + Geometry.d4(rotation).x, tile.y + Geometry.d4(rotation).y, facing.x, facing.y)
end

return table.freeze(Autotiler)
