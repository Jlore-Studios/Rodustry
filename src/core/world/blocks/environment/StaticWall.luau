--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/environment/StaticWall.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-11. Changes: partial: all but the drawing.

-- A wall of the map itself: solid, cached with the walls, and replaced only by another static wall.
--
-- Partial (port/status.json), each missing path erroring "not yet ported (<what>)": drawBase and
-- load (rendering). The texture fields stay nil.
local Block = require("../../Block")
local CacheLayer = require("../../../graphics/CacheLayer")
local Fx = require("../../../content/Fx")
local Mathf = require("../../../arc/math/Mathf")
local Point2 = require("../../../arc/math/geom/Point2")
local Prop = require("./Prop")
local Vars: any = require("../../../Vars")

local StaticWall = setmetatable({}, Prop)
StaticWall.__index = StaticWall

export type StaticWall = any

local function notPorted(what: string): never
	error(`StaticWall: not yet ported ({what})`, 3)
end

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

function StaticWall.drawBase(_self: StaticWall, _tile: any)
	notPorted("rendering")
end

function StaticWall.variant(_self: StaticWall, x: number, y: number, max: number): number
	return Mathf.randomSeedInt(Point2.pack(x, y), 0, math.max(0, max - 1))
end

function StaticWall.checkAutotileSame(self: StaticWall, _tile: any, other: any): boolean
	return other ~= nil and other:block() == self
end

function StaticWall.load(_self: StaticWall)
	notPorted("rendering")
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
