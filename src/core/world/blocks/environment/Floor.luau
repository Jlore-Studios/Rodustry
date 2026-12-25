--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/environment/Floor.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-11. Changes: overloads and methods that share a name with a field renamed.

-- A floor: the ground a tile has under its block, and what units walk or swim on.
--
-- The translation:
-- - Floor(name) and Floor(name, variants) are construct(self, name, variants?), variants defaulting to 3.
--   variant(x, y) and variant(x, y, max) are one variant, max optional.
-- - The methods edges(x, y) and edge(x, y, rx, ry) share their names with the fields edges and edge: they are
--   getEdgesAt (Block has a getEdges of its own) and getEdge.
-- - getDisplayName for a floor that drops nothing is Block's. The texture fields stay nil until load, as a headless
--   game's do.
local Bits = require("../../../arc/struct/Bits")
local Block = require("../../Block")
local Blocks = require("../../../content/Blocks")
local Color = require("../../../arc/graphics/Color")
local Core = require("../../../arc/Core")
local Draw = require("../../../arc/graphics/g2d/Draw")
local Fx = require("../../../content/Fx")
local Geometry = require("../../../arc/math/geom/Geometry")
local Integer = require("../../../java/Integer")
local Log = require("../../../arc/util/Log")
local Mathf = require("../../../arc/math/Mathf")
local MultiPacker = require("../../../graphics/MultiPacker")
local Num = require("../../../java/Num")
local Pixmap = require("../../../arc/graphics/Pixmap")
local Point2 = require("../../../arc/math/geom/Point2")
local Seq = require("../../../arc/struct/Seq")
local Sounds = require("../../../gen/Sounds")
local StatusEffects = require("../../../content/StatusEffects")
local TileBitmask = require("../TileBitmask")
local Vars = require("../../../Vars")

local f32 = Num.f32

local Floor = setmetatable({}, Block)
Floor.__index = Floor

export type Floor = any

function Floor.construct(self: Floor, name: string, variants: number?)
	Block.construct(self, name)
	-- edge fallback, used mainly for ores
	self.edge = "stone"
	-- Multiplies unit velocity by this when walked on.
	self.speedMultiplier = 1
	-- Multiplies unit drag by this when walked on.
	self.dragMultiplier = 1
	-- Damage taken per tick on this tile.
	self.damageTaken = 0
	-- How many ticks it takes to drown on this. 0 to disable.
	self.drownTime = 0
	-- Effect when walking on this floor.
	self.walkEffect = Fx.none
	-- Sound made when walking.
	self.walkSound = Sounds.none
	-- Volume of sound made when walking.
	self.walkSoundVolume = f32(0.1)
	self.walkSoundPitchMin = f32(0.8)
	self.walkSoundPitchMax = f32(1.2)
	-- Effect displayed when drowning on this floor.
	self.drownUpdateEffect = Fx.bubble
	-- Status effect applied when walking on.
	self.status = StatusEffects.none
	-- Intensity of applied status effect.
	self.statusDuration = 60
	-- liquids that drop from this block, used for pumps.
	self.liquidDrop = nil
	-- Multiplier for pumped liquids, used for deep water.
	self.liquidMultiplier = 1
	-- whether this block is liquid.
	self.isLiquid = false
	-- for liquid floors, this is the opacity of the overlay drawn on top.
	self.overlayAlpha = f32(0.65)
	-- whether this floor supports an overlay floor
	self.supportsOverlay = false
	-- if false, this floor can't be used as an overlay (liquid underlay), even if the floor it's placed on supports it
	self.supportsBeingOverlaid = true
	-- shallow water flag used for generation
	self.shallow = false
	-- Group of blocks that this block does not draw edges on.
	self.blendGroup = self
	-- Whether this ore generates in maps by default.
	self.oreDefault = false
	-- Ore generation params.
	self.oreScale = 24
	self.oreThreshold = f32(0.828)
	-- Wall variant of this block. May be Blocks.air if not found.
	self.wall = Blocks.air
	-- Decoration block. Usually a rock. May be air.
	self.decoration = Blocks.air
	-- Whether units can draw shadows over this.
	self.canShadow = true
	-- If true, this floor ignores the obstructsLight flag of overlays.
	self.forceDrawLight = false
	-- Whether this overlay needs a surface to be on. False for floating blocks, like spawns.
	self.needsSurface = true
	-- If true, cores can be placed on this floor.
	self.allowCorePlacement = false
	-- If true, this ore is allowed on walls.
	self.wallOre = false
	-- Actual ID used for blend groups. Internal.
	self.blendId = -1
	-- If >0, this floor is drawn as parts of a large texture.
	self.tilingVariants = 0
	-- If true, this floor uses autotiling; variants are not supported. See https://github.com/GglLfr/tile-gen
	self.autotile = false
	-- If >1, the middle region of the autotile has random variants.
	self.autotileMidVariants = 1
	-- Variants of the main autotile sprite.
	self.autotileVariants = 1
	-- If true (default), this floor will draw edges of other floors on itself.
	self.drawEdgeIn = true
	-- If true (default), this floor will draw its edges onto other floors.
	self.drawEdgeOut = true

	self.tilingRegions = nil
	self.autotileRegions = nil
	self.autotileMidRegions = nil
	self.autotileVariantRegions = nil
	self.tilingSize = 0
	self.edges = nil
	self.blenders = Seq.new()
	self.blended = Bits.new(256)
	self.dirs = table.create(8, 0)
	self.edgeRegion = nil

	-- The constructor's body.
	self.variants = if variants == nil then 3 else variants
	self.placeableLiquid = true
	self.allowRectanglePlacement = true
	self.instantBuild = true
	self.ignoreBuildDarkness = true
	self.obstructsLight = false
	self.placeEffect = Fx.rotateBlock
end

function Floor.new(name: string, variants: number?): Floor
	local self = setmetatable({}, Floor)
	Floor.construct(self, name, variants)
	return self
end

function Floor.load(self: Floor)
	Block.load(self)

	local name = self.name
	if self.autotile then
		self.variants = 0
	end

	local tsize = Num.toInt(f32(Vars.tilesize / Draw.sclField))

	if self.tilingVariants > 0 and not Vars.headless then
		self.tilingRegions = table.create(self.tilingVariants)
		for i = 0, self.tilingVariants - 1 do
			local tile = Core.atlas:find(name .. "-tile" .. (i + 1))
			self.tilingRegions[i + 1] = tile:split(tsize, tsize)
			self.tilingSize = #self.tilingRegions[i + 1]
		end

		-- Java's loop reads tilingVariants again at every step, so the first bad tile ends it.
		local i = 0
		while i < self.tilingVariants do
			if #self.tilingRegions[i + 1] ~= self.tilingSize or #self.tilingRegions[i + 1][1] ~= self.tilingSize then
				Log.warn(
					"Block: @: In order to prevent crashes, tiling regions must all be valid regions with the same size. Tiling has been disabled. Sprite '@' has a width or height inconsistent with other tiles.",
					{ name, name .. "-tile" .. (i + 1) }
				)
				self.tilingVariants = 0
			end
			i += 1
		end
	end

	if self.variants > 0 then
		self.variantRegions = table.create(self.variants)

		for i = 0, self.variants - 1 do
			self.variantRegions[i + 1] = Core.atlas:find(name .. (i + 1))
		end
	else
		self.variantRegions = { Core.atlas:find(name) }
	end

	if self.autotile then
		self.autotileRegions = TileBitmask.load(name)

		if self.autotileVariants > 1 then
			self.autotileVariantRegions = TileBitmask.loadVariants(name, self.autotileVariants)
		end

		if self.autotileMidVariants > 1 then
			self.autotileMidRegions = table.create(self.autotileMidVariants)
			for i = 0, self.autotileMidVariants - 1 do
				self.autotileMidRegions[i + 1] =
					Core.atlas:find(if i == 0 then name .. "-13" else name .. "-mid-" .. (i + 1))
			end
		end
	end

	if Core.atlas:has(name .. "-edge") then
		self.edges = Core.atlas:find(name .. "-edge"):split(tsize, tsize)

		if #self.edges ~= 3 or #self.edges[1] ~= 3 then
			-- edges must be 3x3
			local err = Core.atlas:find("error")
			self.edges = { { err, err, err }, { err, err, err }, { err, err, err } }
		end
	end

	self.region = self.variantRegions[1]
	self.edgeRegion = Core.atlas:find("edge")
end

function Floor.init(self: Floor)
	Block.init(self)

	self.blendId = self.blendGroup.id

	if self.wall == Blocks.air then
		self.wall = Vars.content:block(self.name .. "-wall")
		if self.wall == nil then
			local name = string.gsub(self.name, "darksand", "dune")
			self.wall = Vars.content:block(name .. "-wall")
		end
	end

	-- keep default value if not found...
	if self.wall == nil then
		self.wall = Blocks.air
	end

	-- try to load the default boulder
	if self.decoration == nil then
		self.decoration = Vars.content:block(self.name .. "-boulder")
	end

	if self.isLiquid and self.walkEffect == Fx.none then
		self.walkEffect = Fx.ripple
	end

	if self.isLiquid and self.walkSound == Sounds.none then
		self.walkSound = Sounds.stepWater
	end
end

function Floor.getDisplayIcon(self: Floor, tile: any): any
	return if self.liquidDrop == nil then Block.getDisplayIcon(self, tile) else self.liquidDrop.uiIcon
end

function Floor.getDisplayName(self: Floor, tile: any): string
	if self.liquidDrop == nil then
		return Block.getDisplayName(self, tile)
	end
	return self.liquidDrop.localizedName
end

function Floor.createIcons(self: Floor, packer: any)
	Block.createIcons(self, packer)

	if self.blendGroup ~= self then
		return
	end

	if Core.atlas:has(self.name .. "-edge") then
		return
	end

	local image = packer:get(self:icons()[1])
	local edge = packer:get(Core.atlas:find(self.name .. "-edge-stencil", "edge-stencil"))
	local result = Pixmap.new(edge.width, edge.height)

	for x = 0, edge.width - 1 do
		for y = 0, edge.height - 1 do
			result:set(x, y, Color.muliInt(edge:get(x, y), image:get(x % image.width, y % image.height)))
		end
	end

	packer:add(MultiPacker.PageType.environment, self.name .. "-edge", result)
	result:dispose()
end

function Floor.drawBase(self: Floor, tile: any)
	self:drawMain(tile)

	if self.drawEdgeIn then
		self:drawEdges(tile)
	end

	self:drawOverlay(tile)

	if tile:overlay() ~= Blocks.air and tile:floor() == self and self.isLiquid then
		Draw.alpha(1 - self.overlayAlpha)
		self:drawMain(tile)
		Draw.color()
	end
end

function Floor.drawMain(self: Floor, tile: any)
	if self.tilingVariants > 0 then
		local size = self.tilingSize
		local index =
			Mathf.randomSeedInt(Point2.pack(Num.idiv(tile.x, size), Num.idiv(tile.y, size)), 0, self.tilingVariants - 1)
		local regions = self.tilingRegions[index + 1]
		Draw.rect(
			regions[Num.imod(tile.x, size) + 1][size - 1 - Num.imod(tile.y, size) + 1],
			tile:worldx(),
			tile:worldy()
		)
	elseif self.autotile then
		local bits = 0

		local regions = if self.autotileVariants > 1
			then self.autotileVariantRegions[self:variant(tile.x, tile.y, #self.autotileVariantRegions) + 1]
			else self.autotileRegions

		for i = 0, 7 do
			local other = tile:nearby(Geometry.d8(i))
			if self:checkAutotileSame(tile, other) then
				bits = bit32.bor(bits, bit32.lshift(1, i))
			end
		end

		local bit = TileBitmask.values[bits + 1]
		local region = if bit == 13 and self.autotileMidVariants > 1
			then self.autotileMidRegions[self:variant(tile.x, tile.y, #self.autotileMidRegions) + 1]
			else regions[bit + 1]
		Draw.rect(region, tile:worldx(), tile:worldy())
	else
		Draw.rect(self.variantRegions[self:variant(tile.x, tile.y) + 1], tile:worldx(), tile:worldy())
	end
	Draw.alpha(1)
end

function Floor.checkAutotileSame(self: Floor, tile: any, other: any): boolean
	return other ~= nil
		and (if self == tile:floor() then other:floor() else other:overlay()).blendGroup == self.blendGroup
end

-- variant(x, y), and variant(x, y, max): a random variant for a position, of max (the variant regions by default).
function Floor.variant(self: Floor, x: number, y: number, max: number?): number
	local count = if max == nil then #self.variantRegions else max
	return Mathf.randomSeedInt(Point2.pack(x, y), 0, math.max(0, count - 1))
end

function Floor.drawOverlay(self: Floor, tile: any)
	local floor = tile:overlay()
	if floor ~= Blocks.air and floor ~= self then
		floor:drawBase(tile)
	end
end

function Floor.icons(self: Floor): { any }
	return { Core.atlas:find(if Core.atlas:has(self.name) then self.name else self.name .. "1") }
end

-- Called when this floor is set on the specified tile.
function Floor.floorChanged(_self: Floor, _tile: any) end

-- Whether to index this floor by flag.
function Floor.shouldIndex(_self: Floor, _tile: any): boolean
	return true
end

-- TODO currently broken for dynamically edited floor tiles
-- True if this floor should be updated in the render loop, e.g. for effects. Do NOT overuse this!
function Floor.updateRender(_self: Floor, _tile: any): boolean
	return false
end

function Floor.renderUpdate(_self: Floor, _tile: any) end

-- Whether this floor has a valid surface on which to place things, e.g. scorch marks.
function Floor.hasSurface(self: Floor): boolean
	return not self.isLiquid and not self.solid
end

@native
function Floor.isDeep(self: Floor): boolean
	return self.drownTime > 0
end

-- A chunk's floor asks 900 tiles for their eight neighbors, on each of its layers, so the three below read the tiles
-- where tile.nearby(Geometry.d8(i)) finds them, and each neighbor's floor once.
function Floor.drawNonLayer(self: Floor, tile: any, layer: any)
	local blenders, blended, dirs = self.blenders, self.blended, self.dirs
	local tiles, x, y = Vars.world.tiles, tile.x, tile.y
	for i = 1, 8 do
		dirs[i] = 0
	end
	blenders:clear()
	blended:clear()

	for i, point in Geometry.d8Field do
		local other = tiles:get(x + point.x, y + point.y)
		-- special case: empty is, well, empty, so never draw emptiness on top, as that would just be an incorrect black
		-- texture
		if other ~= nil then
			local floor = other:floor()
			if floor.drawEdgeOut and floor.cacheLayer == layer and floor:getEdgesAt(x, y) ~= nil then
				if not blended:getAndSet(floor.id) then
					blenders:add(floor)
					dirs[i] = other:floorID()
				end
			end
		end
	end

	if blenders.size > 0 then
		self:drawBlended(tile, false)
	end
end

function Floor.drawEdges(self: Floor, tile: any)
	local blenders, blended, dirs = self.blenders, self.blended, self.dirs
	local tiles, x, y = Vars.world.tiles, tile.x, tile.y
	blenders:clear()
	blended:clear()
	for i = 1, 8 do
		dirs[i] = 0
	end
	local own = self == tile:floor()
	local realCache = tile:floor().cacheLayer
	-- What doEdge asks of this tile for each neighbor. A neighbor's own realBlendId is its blendId but over a liquid.
	local blendId, always = self:realBlendId(tile), self:getEdgesAt(x, y) == nil

	for i, point in Geometry.d8Field do
		local other = tiles:get(x + point.x, y + point.y)
		if other == nil then
			continue
		end
		local floor = other:floor()
		local ob = if own or other:overlay() == Blocks.air then floor else other:overlay()

		if
			ob.drawEdgeOut
			and floor.cacheLayer == realCache
			and (always or (if floor.isLiquid then ob:realBlendId(other) else ob.blendId) > blendId)
			and ob:getEdgesAt(x, y) ~= nil
		then
			if not blended:getAndSet(ob.id) then
				blenders:add(ob)
			end
			dirs[i] = ob.id
		end
	end

	if blenders.size > 0 then
		self:drawBlended(tile, true)
	end
end

function Floor.drawBlended(self: Floor, tile: any, checkId: boolean)
	local blenders, dirs = self.blenders, self.dirs
	local tiles, x, y, floor = Vars.world.tiles, tile.x, tile.y, tile:floor()
	-- prioritize the "actual" floor over other floors to fix weird square corners
	if blenders.size > 1 then
		blenders:sortFloatf(function(a: any): number
			return a.id + (if floor ~= self and a == floor then 99999 else 0)
		end)
	end

	for _, block in blenders do
		for i, point in Geometry.d8Field do
			if checkId and dirs[i] ~= block.id then
				continue
			end
			local other = tiles:get(x + point.x, y + point.y)
			if other == nil then
				continue
			end
			local ob = if self == floor or other:overlay() == Blocks.air then other:floor() else other:overlay()

			if ob == block then
				Draw.rect(block:getEdge(x, y, 1 - point.x, 1 - point.y), tile:worldx(), tile:worldy())
			end
		end
	end
end

local OreBlock: any = nil
function Floor.realBlendId(self: Floor, tile: any): number
	-- OreBlock is a Floor, so it can't load before this module: on first use.
	if OreBlock == nil then
		OreBlock = (require :: any)("./OreBlock")
	end
	if tile:floor().isLiquid and not tile:overlay():isAir() and not OreBlock.instanceOf(tile:overlay()) then
		return Num.int32(-Integer.bor(tile:overlay().blendId, Integer.shl(tile:floor().blendId, 15)))
	end
	return self.blendId
end

-- Returns the edge array that should be used to draw at the specified tile position. Java's edges(x, y).
function Floor.getEdgesAt(self: Floor, _x: number, _y: number): any
	return self.blendGroup:asFloor().edges
end

-- Java's edge(x, y, rx, ry).
function Floor.getEdge(self: Floor, x: number, y: number, rx: number, ry: number): any
	return self:getEdgesAt(x, y)[rx + 1][2 - ry + 1]
end

-- Whether the edges from other should be drawn onto this tile.
function Floor.doEdge(self: Floor, tile: any, otherTile: any, other: Floor): boolean
	return other:realBlendId(otherTile) > self:realBlendId(tile) or self:getEdgesAt(tile.x, tile.y) == nil
end

-- Whether being on this floor can damage a unit.
@native
function Floor.damages(self: Floor): boolean
	return self.damageTaken > 0 or (self.status ~= nil and self.status.damage > 0)
end

-- A floor's state in the render loop.
local UpdateRenderState = {}
UpdateRenderState.__index = UpdateRenderState
Floor.UpdateRenderState = UpdateRenderState

function UpdateRenderState.new(tile: any, floor: Floor): any
	return setmetatable({ tile = tile, floor = floor, data = 0 }, UpdateRenderState)
end

function Floor.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == Floor then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return Floor
