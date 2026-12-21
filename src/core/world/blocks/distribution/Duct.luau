--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/distribution/Duct.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: partial: the data, init and blends; no building or drawing.

-- Erekir's belt: one item at a time, an item every speed ticks, drawn under what it
-- feeds. An armored one blends only head-on, as an armored conveyor does.
--
-- The translation: Duct implements Autotiler, so it copies its defaults below and
-- defines blends and blendsArmored (Autotiler's header).
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - The building: DuctBuild, upstream's inner class, comes with the buildings,
--     and with it the item flow.
--   - Rendering: drawPlanRegion and icons read the regions, which stay nil.
--   - Placement: handlePlacementLine is Placement's, and getReplacement past an
--     unset, locked or hidden junctionReplacement reads BuildPlans and their tiles.
local Autotiler = require("../Autotiler")
local Edges = require("../../Edges")
local Block = require("../../Block")
local BlockGroup = require("../../meta/BlockGroup")
local Blocks = require("../../../content/Blocks")
local BuildingCacheLayer = require("../../../graphics/BuildingCacheLayer")
local DuctBridge = require("./DuctBridge")
local Env = require("../../meta/Env")
local Geometry = require("../../../arc/math/geom/Geometry")
local ItemBridge = require("./ItemBridge")
local Num = require("../../../java/Num")
local Point2 = require("../../../arc/math/geom/Point2")
local Stat = require("../../meta/Stat")
local StatUnit = require("../../meta/StatUnit")
local TargetPriority = require("../../../entities/TargetPriority")

local f32 = Num.f32

local Duct = setmetatable({}, Block)
Duct.__index = Duct

export type Duct = any

local function notPorted(what: string): never
	error(`Duct: not yet ported ({what})`, 3)
end

function Duct.construct(self: Duct, name: string)
	Block.construct(self, name)
	self.speed = f32(5)
	self.armored = false

	self.topRegions = nil
	self.botRegions = nil
	self.capRegion = nil

	self.bridgeReplacement = nil
	self.junctionReplacement = nil

	self.group = BlockGroup.transportation
	self.update = true
	self.solid = false
	self.hasItems = true
	self.conveyorPlacement = true
	self.unloadable = false
	self.itemCapacity = 1
	self.noUpdateDisabled = true
	self.underBullets = true
	self.rotate = true
	self.noSideBlend = true
	self.isDuct = true
	self.priority = TargetPriority.transport
	self.envEnabled = Num.int32(bit32.bor(Env.space, Env.terrestrial, Env.underwater))

	self.drawCached = true
	self.buildingCacheLayer = BuildingCacheLayer.under
end

function Duct.new(name: string): Duct
	local self = setmetatable({}, Duct)
	Duct.construct(self, name)
	return self
end

function Duct.setStats(self: Duct)
	Block.setStats(self)

	self.stats:add(Stat.itemsMoved, f32(60 / self.speed), StatUnit.itemsSecond)
end

function Duct.init(self: Duct)
	Block.init(self)

	if
		self.bridgeReplacement == nil
		or not (DuctBridge.instanceOf(self.bridgeReplacement) or ItemBridge.instanceOf(self.bridgeReplacement))
	then
		self.bridgeReplacement = Blocks.ductBridge
	end
	--if(junctionReplacement == null) junctionReplacement = Blocks.ductJunction;
end

function Duct.drawPlanRegion(_self: Duct, _plan: any, _list: any)
	notPorted("rendering")
end

function Duct.blendsArmored(
	_self: Duct,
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
	return otherblock.isDuct
		and Point2.equals(otherx + Geometry.d4(otherrot).x, othery + Geometry.d4(otherrot).y, tile.x, tile.y)
end

function Duct.blends(
	self: Duct,
	tile: any,
	rotation: number,
	otherx: number,
	othery: number,
	otherrot: number,
	otherblock: any
): boolean
	if not self.armored then
		return (
			otherblock:outputsItems()
			or (self:lookingAt(tile, rotation, otherx, othery, otherblock) and otherblock.hasItems)
		) and self:lookingAtEither(tile, rotation, otherx, othery, otherrot, otherblock)
	else
		return (otherblock:outputsItems() and self:blendsArmored(tile, rotation, otherx, othery, otherrot, otherblock))
			or (self:lookingAt(tile, rotation, otherx, othery, otherblock) and otherblock.hasItems)
	end
end

function Duct.icons(_self: Duct): { any }
	return notPorted("rendering")
end

function Duct.getReplacement(self: Duct, _req: any, _plans: any): any
	if
		self.junctionReplacement == nil
		or not self.junctionReplacement:unlockedNow()
		or self.junctionReplacement:isHidden()
	then
		return self
	end
	return notPorted("BuildPlan")
end

function Duct.handlePlacementLine(self: Duct, _plans: any)
	if self.bridgeReplacement == nil then
		return
	end
	notPorted("Placement")
end

-- Autotiler's defaults, the ones this class doesn't define.
Duct.sliced = Autotiler.sliced
Duct.topHalf = Autotiler.topHalf
Duct.botHalf = Autotiler.botHalf
Duct.getTiling = Autotiler.getTiling
Duct.buildBlending = Autotiler.buildBlending
Duct.transformCase = Autotiler.transformCase
Duct.facing = Autotiler.facing
Duct.blendsBuildPlan = Autotiler.blendsBuildPlan
Duct.blendsInt = Autotiler.blendsInt
Duct.notLookingAt = Autotiler.notLookingAt
Duct.lookingAtEither = Autotiler.lookingAtEither
Duct.lookingAt = Autotiler.lookingAt

-- Whether x is a Duct: its class, or a superclass of its class, is Duct.
function Duct.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == Duct then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return Duct
