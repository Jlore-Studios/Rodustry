--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/Autotiler.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: the blends overloads have names of their own, and a client keeps how plans bend (KeptPlans).

-- How a block's sprite joins its neighbours: the blends() a block defines, and the default
-- blending, slicing and facing reads around it.
--
-- The translation: an interface's defaults live here, and a block that implements Autotiler
-- copies the ones it doesn't define (CLAUDE.md, rule 3). The blends overloads are blends
-- (the abstract blends(tile, rotation, otherx, othery, otherrot, otherblock) each class
-- defines, so it isn't here), blendsBuildPlan (the BuildPlan[] one) and blendsInt (the
-- direction one). SliceMode is the nested enum, and AutotilerHolder the nested holder.
-- topHalf and botHalf cut Tmp.tr1, as upstream's do, so a cut region lasts until the next.
local Edges = require("../Edges")
local Geometry = require("../../arc/math/geom/Geometry")
local Integer = require("../../java/Integer")
local JavaEnum = require("../../java/JavaEnum")
local Mathf = require("../../arc/math/Mathf")
local Num = require("../../java/Num")
local Point2 = require("../../arc/math/geom/Point2")
local Tmp = require("../../arc/util/Tmp")

local Autotiler = {}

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

-- Slices a texture region: bottom keeps its second half, top its first.
function Autotiler.sliced(self: any, input: any, mode: any): any
	return if mode == Autotiler.SliceMode.none
		then input
		elseif mode == Autotiler.SliceMode.bottom then self:botHalf(input)
		else self:topHalf(input)
end

function Autotiler.topHalf(_self: any, input: any): any
	local region = Tmp.tr1
	region:set(input)
	region:setWidth(Num.idiv(region.width, 2))
	return region
end

function Autotiler.botHalf(_self: any, input: any): any
	local region = Tmp.tr1
	region:set(input)
	local width = region.width
	region:setWidth(Num.idiv(width, 2))
	region:setX(region:getX() + width)
	return region
end

local function tilingOf(self: any, plan: any, list: any): { number }?
	local tile = plan:tile()
	if tile == nil then
		return nil
	end
	local directionals: any = AutotilerHolder.directionals

	table.clear(directionals)
	AutotilerHolder.plan = plan
	-- Block, on first use: it is loaded by the time any block tiles.
	local Block = (require :: any)("../Block")
	Block.findPlan(list, plan.x, plan.y, plan.block.size + 2, AutotilerHolder.blendFinder)

	return self:buildBlending(tile, plan.rotation, directionals, plan.worldContext)
end

-- The input handler's list knows how its plans bent in the last picture (KeptPlans).
function Autotiler.getTiling(self: any, plan: any, list: any): { number }?
	local kept = if type(list) == "table" then list.kept else nil
	if kept ~= nil then
		return kept:tiling(self, plan, list, tilingOf)
	end
	return tilingOf(self, plan, list)
end

-- Returns an array of blending values, the same array each call (Java's indices, one lower than Luau's):
-- [0]: the type of connection:
--   - 0: straight
--   - 1: curve (top)
--   - 2: straight (bottom)
--   - 3: all sides
--   - 4: straight (top)
-- [1]: X scale
-- [2]: Y scale
-- [3]: a 4-bit mask with bits 0-3 indicating blend state in that direction (0 being 0 degrees, 1 being 90, etc)
-- [4]: same as [3] but only blends with non-square sprites
function Autotiler.buildBlending(self: any, tile: any, rotation: number, directional: any, world: boolean): { number }
	local blendresult = AutotilerHolder.blendresult
	blendresult[1] = 0
	blendresult[2] = 1
	blendresult[3] = 1

	-- Upstream asks up to three times for a direction, and all of them at least once. The answers only read the world.
	local ahead = self:blendsBuildPlan(tile, rotation, directional, 0, world)
	local right = self:blendsBuildPlan(tile, rotation, directional, 1, world)
	local behind = self:blendsBuildPlan(tile, rotation, directional, 2, world)
	local left = self:blendsBuildPlan(tile, rotation, directional, 3, world)
	local function blends(direction: number): boolean
		return if direction == 0 then ahead elseif direction == 1 then right elseif direction == 2 then behind else left
	end

	local num = if behind
			and right
			and left
		then 0
		elseif right and left then 1
		elseif right and behind then 2
		elseif left and behind then 3
		elseif right then 4
		elseif left then 5
		else -1
	self:transformCase(num, blendresult)

	-- Calculate bitmask for direction.

	blendresult[4] = 0

	for i = 0, 3 do
		if blends(i) then
			blendresult[4] = Integer.bor(blendresult[4], Integer.shl(1, i))
		end
	end

	-- Calculate direction for non-square sprites.

	blendresult[5] = 0

	for i = 0, 3 do
		if blends(i) and tile ~= nil then
			local near = tile:nearbyBuild(Mathf.modInt(rotation - i, 4))
			if near ~= nil and not near.block.squareSprite then
				blendresult[5] = Integer.bor(blendresult[5], Integer.shl(1, i))
			end
		end
	end

	return blendresult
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
	self: any,
	tile: any,
	rotation: number,
	directional: any,
	direction: number,
	checkWorld: boolean
): boolean
	if directional ~= nil then
		local req = directional[Mathf.modInt(rotation - direction, 4) + 1]
		if req ~= nil and self:blends(tile, rotation, req.x, req.y, req.rotation, req.block) then
			return true
		end
	end
	return checkWorld and self:blendsInt(tile, rotation, direction)
end

-- TODO docs -- use for direction?
function Autotiler.blendsInt(self: any, tile: any, rotation: number, direction: number): boolean
	local other = tile:nearbyBuild(Mathf.modInt(rotation - direction, 4))
	return other ~= nil
		and other.team == tile:team()
		and self:blends(tile, rotation, other:tileX(), other:tileY(), other.rotation, other.block)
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
