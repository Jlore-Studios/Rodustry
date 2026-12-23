--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/environment/StaticWall.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-11. Changes: partial: all but the drawing.

-- A wall of the map itself: solid, cached with the walls, and replaced only by another static wall.
--
-- Partial (port/status.json), each missing path erroring "not yet ported (<what>)": drawBase and
-- load (rendering). The texture fields stay nil.
local Block = require("../../Block")
local CacheLayer = require("../../../graphics/CacheLayer")
local Core = require("../../../arc/Core")
local Draw = require("../../../arc/graphics/g2d/Draw")
local Fx = require("../../../content/Fx")
local Geometry = require("../../../arc/math/geom/Geometry")
local Mathf = require("../../../arc/math/Mathf")
local Num = require("../../../java/Num")
local Point2 = require("../../../arc/math/geom/Point2")
local Prop = require("./Prop")
local TileBitmask = require("../TileBitmask")
local Vars: any = require("../../../Vars")

local StaticWall = setmetatable({}, Prop)
StaticWall.__index = StaticWall

export type StaticWall = any

function StaticWall.construct(self: StaticWall, name: string)
	Prop.construct(self, name)
	self.large = nil
	self.split = nil
	-- If true, this wall uses autotiling; variants are not supported. See https://github.com/GglLfr/tile-gen
	self.autotile = false
	-- If >1, the middle region of the autotile has random variants.
	self.autotileMidVariants = 1

	self.autotileRegions = nil
	self.autotileMidRegions = nil

	self.breakable = false
	self.alwaysReplace = false
	self.unitMoveBreakable = false
	self.solid = true
	self.variants = 2
	self.cacheLayer = CacheLayer.walls
	self.allowRectanglePlacement = true
	self.placeEffect = Fx.rotateBlock
	self.instantBuild = true
	self.ignoreBuildDarkness = true
	self.placeableLiquid = true
end

function StaticWall.new(name: string): StaticWall
	local self = setmetatable({}, StaticWall)
	StaticWall.construct(self, name)
	return self
end

function StaticWall.drawBase(self: StaticWall, tile: any)
	if self.autotile then
		local bits = 0

		for i = 0, 7 do
			local other = tile:nearby(Geometry.d8(i))
			if self:checkAutotileSame(tile, other) then
				bits = bit32.bor(bits, bit32.lshift(1, i))
			end
		end

		local bit = TileBitmask.values[bits + 1]
		local region = if bit == 13 and self.autotileMidVariants > 1
			then self.autotileMidRegions[self:variant(tile.x, tile.y, #self.autotileMidRegions) + 1]
			else self.autotileRegions[bit + 1]
		Draw.rect(region, tile:worldx(), tile:worldy())
	else
		local rx = Num.idiv(tile.x, 2) * 2
		local ry = Num.idiv(tile.y, 2) * 2

		if
			Core.atlas:isFound(self.large)
			and self:eq(rx, ry)
			and Mathf.randomSeed(Point2.pack(rx, ry)) < 0.5
			and #self.split >= 2
			and #self.split[1] >= 2
		then
			Draw.rect(self.split[Num.imod(tile.x, 2) + 1][1 - Num.imod(tile.y, 2) + 1], tile:worldx(), tile:worldy())
		elseif self.variants > 0 then
			Draw.rect(
				self.variantRegions[Mathf.randomSeedInt(tile:pos(), 0, math.max(0, #self.variantRegions - 1)) + 1],
				tile:worldx(),
				tile:worldy()
			)
		else
			Draw.rect(self.region, tile:worldx(), tile:worldy())
		end
	end

	-- draw ore on top
	if tile:overlay().wallOre then
		tile:overlay():drawBase(tile)
	end
end

function StaticWall.variant(_self: StaticWall, x: number, y: number, max: number): number
	return Mathf.randomSeedInt(Point2.pack(x, y), 0, math.max(0, max - 1))
end

function StaticWall.checkAutotileSame(self: StaticWall, _tile: any, other: any): boolean
	return other ~= nil and other:block() == self
end

function StaticWall.load(self: StaticWall)
	Prop.load(self)
	local size = Num.idiv(self.large.width, 2)
	self.split = self.large:split(size, size)
	if self.split ~= nil then
		for _, arr in self.split do
			for _, reg in arr do
				reg.scale = self.region.scale
			end
		end
	end

	if self.autotile then
		self.autotileRegions = TileBitmask.load(self.name)
		if self.autotileMidVariants > 1 then
			self.autotileMidRegions = table.create(self.autotileMidVariants)
			for i = 0, self.autotileMidVariants - 1 do
				self.autotileMidRegions[i + 1] =
					Core.atlas:find(if i == 0 then self.name .. "-13" else self.name .. "-mid-" .. (i + 1))
			end
		end
	end
end

function StaticWall.canReplace(self: StaticWall, other: any): boolean
	return StaticWall.instanceOf(other) or Block.canReplace(self, other)
end

function StaticWall.eq(self: StaticWall, rx: number, ry: number): boolean
	local world = Vars.world
	return rx < world:width() - 1
		and ry < world:height() - 1
		and world:tile(rx + 1, ry):block() == self
		and world:tile(rx, ry + 1):block() == self
		and world:tile(rx, ry):block() == self
		and world:tile(rx + 1, ry + 1):block() == self
end

function StaticWall.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == StaticWall then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return StaticWall
