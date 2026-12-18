--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/liquid/Conduit.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: partial: the data, init and blends; no building, load or drawing.

-- The pipe liquid flows along: it moves forward what it holds each flow tick, and
-- leaks what a full pipe ahead can't take unless leaks is off.
--
-- The translation: Conduit implements Autotiler, so it copies its defaults below and
-- defines blends (Autotiler's header); the statics rotatePad, hpad and rotateOffsets
-- are module fields, as statics are. timerFlow takes the timer index after Block's.
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - The building: ConduitBuild, upstream's inner class (a ChainedBuilding), comes
--     with the buildings, and with it the liquid flow.
--   - Rendering: load cuts the rotated fluid frames, drawPlanRegion and icons read
--     the regions and the atlas, which stay nil and unported. rotateRegions stays
--     nil, as it is before load.
--   - Placement: handlePlacementLine is Placement's, and getReplacement past an unset
--     junctionReplacement reads BuildPlans and their tiles.
local Autotiler = require("../Autotiler")
local Block = require("../../Block")
local Blocks = require("../../../content/Blocks")
local BuildingCacheLayer = require("../../../graphics/BuildingCacheLayer")
local Color = require("../../../arc/graphics/Color")
local ItemBridge = require("../distribution/ItemBridge")
local LiquidBlock = require("./LiquidBlock")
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

function Conduit.getReplacement(self: Conduit, _req: any, _plans: any): any
	if self.junctionReplacement == nil then
		return self
	end
	return notPorted("BuildPlan")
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
