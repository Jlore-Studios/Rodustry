--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/liquid/Conduit.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: partial: the data, init, blends, getReplacement and building; no load or drawing.

-- The pipe liquid flows along: it moves forward what it holds each flow tick, and
-- leaks what a full pipe ahead can't take unless leaks is off.
--
-- The translation: Conduit implements Autotiler, so it copies its defaults below and
-- defines blends (Autotiler's header); the statics rotatePad, hpad and rotateOffsets
-- are module fields, as statics are. timerFlow takes the timer index after Block's.
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - Rendering: load cuts the rotated fluid frames, drawPlanRegion and icons read
--     the regions and the atlas, which stay nil and unported. rotateRegions stays
--     nil, as it is before load. The building's draws error too.
--   - Placement: handlePlacementLine is Placement's.
local Autotiler = require("../Autotiler")
local Block = require("../../Block")
local Blocks = require("../../../content/Blocks")
local BuildingCacheLayer = require("../../../graphics/BuildingCacheLayer")
local ChainedBuilding = require("../distribution/ChainedBuilding")
local Building: any = require("../../../entities/Building")
local Color = require("../../../arc/graphics/Color")
local Geometry = require("../../../arc/math/geom/Geometry")
local ItemBridge = require("../distribution/ItemBridge")
local LiquidBlock = require("./LiquidBlock")
local LiquidJunction = require("./LiquidJunction")
local Mathf = require("../../../arc/math/Mathf")
local Num = require("../../../java/Num")
local TargetPriority = require("../../../entities/TargetPriority")

local f32 = Num.f32

local Conduit = setmetatable({}, LiquidBlock)
Conduit.__index = Conduit

export type Conduit = any

Conduit.rotatePad = f32(6)
Conduit.hpad = f32(Conduit.rotatePad / 2 / 4)
Conduit.rotateOffsets = {
	{ Conduit.hpad, Conduit.hpad },
	{ -Conduit.hpad, Conduit.hpad },
	{ -Conduit.hpad, -Conduit.hpad },
	{ Conduit.hpad, -Conduit.hpad },
}

local function notPorted(what: string): never
	error(`Conduit: not yet ported ({what})`, 3)
end

function Conduit.construct(self: Conduit, name: string)
	LiquidBlock.construct(self, name)
	self.timerFlow = self.timers
	self.timers += 1

	self.botColor = Color.valueOf("565656")

	self.topRegions = nil
	self.botRegions = nil
	self.capRegion = nil
	self.rotateRegions = nil

	self.padCorners = true
	self.leaks = true
	self.junctionReplacement = nil
	self.bridgeReplacement = nil
	self.rotBridgeReplacement = nil

	self.rotate = true
	self.solid = false
	self.floating = true
	self.underBullets = true
	self.conveyorPlacement = true
	self.noUpdateDisabled = true
	self.canOverdrive = false
	self.priority = TargetPriority.transport
	self.drawCached = true
	self.buildingCacheLayer = BuildingCacheLayer.under
end

function Conduit.new(name: string): Conduit
	local self = setmetatable({}, Conduit)
	Conduit.construct(self, name)
	return self
end

function Conduit.init(self: Conduit)
	Block.init(self)

	if self.junctionReplacement == nil then
		self.junctionReplacement = Blocks.liquidJunction
	end
	if self.bridgeReplacement == nil or not ItemBridge.instanceOf(self.bridgeReplacement) then
		self.bridgeReplacement = Blocks.bridgeConduit
	end
end

function Conduit.load(_self: Conduit)
	notPorted("rendering")
end

function Conduit.drawPlanRegion(_self: Conduit, _plan: any, _list: any)
	notPorted("rendering")
end

function Conduit.getReplacement(self: Conduit, req: any, plans: any): any
	if self.junctionReplacement == nil then
		return self
	end

	-- Upstream asks for req's block, not the plan's it looks at, so this does too.
	local function cont(p: any): boolean
		return plans:containsBoolf(function(o: any): boolean
			return o.x == req.x + p.x
				and o.y == req.y + p.y
				and (Conduit.instanceOf(req.block) or LiquidJunction.instanceOf(req.block))
		end)
	end
	return if cont(Geometry.d4(req.rotation))
			and cont(Geometry.d4(req.rotation - 2))
			and req:tile() ~= nil
			and Conduit.instanceOf(req:tile():block())
			and Mathf.modInt(req:build().rotation - req.rotation, 2) == 1
		then self.junctionReplacement
		else self
end

function Conduit.blends(
	self: Conduit,
	tile: any,
	rotation: number,
	otherx: number,
	othery: number,
	otherrot: number,
	otherblock: any
): boolean
	return otherblock.hasLiquids
		and (otherblock.outputsLiquid or self:lookingAt(tile, rotation, otherx, othery, otherblock))
		and self:lookingAtEither(tile, rotation, otherx, othery, otherrot, otherblock)
end

function Conduit.handlePlacementLine(self: Conduit, _plans: any)
	if self.bridgeReplacement == nil then
		return
	end
	notPorted("Placement")
end

function Conduit.icons(_self: Conduit): { any }
	return notPorted("rendering")
end

-- Autotiler's defaults, the ones this class doesn't define.
Conduit.sliced = Autotiler.sliced
Conduit.topHalf = Autotiler.topHalf
Conduit.botHalf = Autotiler.botHalf
Conduit.getTiling = Autotiler.getTiling
Conduit.buildBlending = Autotiler.buildBlending
Conduit.transformCase = Autotiler.transformCase
Conduit.facing = Autotiler.facing
Conduit.blendsBuildPlan = Autotiler.blendsBuildPlan
Conduit.blendsInt = Autotiler.blendsInt
Conduit.blendsArmored = Autotiler.blendsArmored
Conduit.notLookingAt = Autotiler.notLookingAt
Conduit.lookingAtEither = Autotiler.lookingAtEither
Conduit.lookingAt = Autotiler.lookingAt

-- Java's Conduit.ConduitBuild. draw(under) is drawBool, beside draw().
local LiquidBuild: any = LiquidBlock.LiquidBuild
local ConduitBuild: any = setmetatable({}, LiquidBuild)
ConduitBuild.__index = ConduitBuild
Conduit.ConduitBuild = ConduitBuild
Conduit.buildClass = ConduitBuild
ConduitBuild[ChainedBuilding] = true

function ConduitBuild.construct(self: any, block: any)
	LiquidBuild.construct(self, block)
	self.smoothLiquid = 0
	self.blendbits = 0
	self.xscl = 1
	self.yscl = 1
	self.blending = 0
	self.capped = false
	self.backCapped = false
end

function ConduitBuild.drawCached(self: any)
	self:drawBool(true)
end

function ConduitBuild.draw(self: any)
	self:drawBool(false)
end

function ConduitBuild.drawBool(_self: any, _under: boolean)
	notPorted("rendering")
end

function ConduitBuild.drawAt(
	_self: any,
	_x: number,
	_y: number,
	_bits: number,
	_rotation: number,
	_slice: any,
	_under: boolean
)
	notPorted("rendering")
end

function ConduitBuild.onProximityUpdate(self: any)
	LiquidBuild.onProximityUpdate(self)
	self:recache()

	local bits = self.block:buildBlending(self.tile, self.rotation, nil, true)
	self.blendbits = bits[1]
	self.xscl = bits[2]
	self.yscl = bits[3]
	self.blending = bits[5]

	local next, prev = self:front(), self:back()
	self.capped = next == nil or next.team ~= self.team or not next.block.hasLiquids
	self.backCapped = self.blendbits == 0 and (prev == nil or prev.team ~= self.team or not prev.block.hasLiquids)
end

function ConduitBuild.acceptLiquid(self: any, source: any, liquid: any): boolean
	self:noSleep()
	local liquids, tile = self.liquids, self.tile
	return (liquids:current() == liquid or liquids:currentAmount() < f32(0.2))
		and (tile == nil or source == self or (source:relativeTo(tile.x, tile.y) + 2) % 4 ~= self.rotation)
end

function ConduitBuild.updateTile(self: any)
	local block, liquids = self.block, self.liquids
	self.smoothLiquid =
		Mathf.lerpDelta(self.smoothLiquid, f32(liquids:currentAmount() / block.liquidCapacity), f32(0.05))

	if liquids:currentAmount() > f32(0.0001) and self:timer(block.timerFlow, 1) then
		self:moveLiquidForward(block.leaks, liquids:current())
		self:noSleep()
	else
		self:sleep()
	end
end

function ConduitBuild.next(self: any): any?
	local next = self.tile:nearby(self.rotation)
	if next ~= nil and Building.instanceOf(next.build, ConduitBuild) then
		return next.build
	end
	return nil
end

-- Whether x is a Conduit: its class, or a superclass of its class, is Conduit.
function Conduit.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == Conduit then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return Conduit
