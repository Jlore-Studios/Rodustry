--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/distribution/StackConveyor.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: partial: the data and blends' fallback; no building or drawing.

-- A conveyor for stacks: a loading dock gathers a full stack, the line moves it in
-- steps, and an unloading dock (or, outputRouter off, a router end) hands it out.
-- It wants power to run at speed, baseEfficiency of it for free.
--
-- The translation: StackConveyor implements Autotiler, so it copies its defaults
-- below and defines blends (Autotiler's header). The protected statics stateMove,
-- stateLoad and stateUnload are module fields, as statics are.
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - The building: StackConveyorBuild, upstream's inner class, comes with the
--     buildings, and with it the states blends and rotatedOutput read off a tile's
--     build: blends is live only where the tile holds no build (upstream's
--     fall-through), and rotatedOutput reads the world, so both error past that.
--   - Rendering: drawPlanRegion reads the regions, which stay nil, and the glow
--     with them. The sounds are nil, as every block's are.
local Autotiler = require("../Autotiler")
local Block = require("../../Block")
local BlockGroup = require("../../meta/BlockGroup")
local BuildingCacheLayer = require("../../../graphics/BuildingCacheLayer")
local Fx = require("../../../content/Fx")
local Mathf = require("../../../arc/math/Mathf")
local Num = require("../../../java/Num")
local Pal = require("../../../graphics/Pal")
local Stat = require("../../meta/Stat")
local StatUnit = require("../../meta/StatUnit")
local TargetPriority = require("../../../entities/TargetPriority")

local f32 = Num.f32

local StackConveyor = setmetatable({}, Block)
StackConveyor.__index = StackConveyor

export type StackConveyor = any

StackConveyor.stateMove = 0
StackConveyor.stateLoad = 1
StackConveyor.stateUnload = 2

local function notPorted(what: string): never
	error(`StackConveyor: not yet ported ({what})`, 3)
end

function StackConveyor.construct(self: StackConveyor, name: string)
	Block.construct(self, name)
	self.regions = nil
	self.edgeRegion = nil
	self.stackRegion = nil
	--requires power to work properly
	self.glowRegion = nil
	self.edgeGlowRegion = nil

	self.glowAlpha = f32(1)
	self.glowColor = Pal.redLight

	self.baseEfficiency = 0
	self.speed = 0
	self.outputRouter = true
	-- (minimum) amount of loading docks needed to fill a line.
	self.recharge = f32(2)
	self.loadEffect = Fx.conveyorPoof
	self.unloadEffect = Fx.conveyorPoof

	self.rotate = true
	self.update = true
	self.group = BlockGroup.transportation
	self.hasItems = true
	self.itemCapacity = 10
	self.conveyorPlacement = true
	self.underBullets = true
	self.priority = TargetPriority.transport
	self.drawCached = true
	self.buildingCacheLayer = BuildingCacheLayer.under

	self.ambientSound = nil -- Sounds.loopConveyor (sounds aren't ported)
	self.ambientSoundVolume = f32(0.004)
end

function StackConveyor.new(name: string): StackConveyor
	local self = setmetatable({}, StackConveyor)
	StackConveyor.construct(self, name)
	return self
end

function StackConveyor.setStats(self: StackConveyor)
	Block.setStats(self)

	self.stats:add(Stat.itemsMoved, Mathf.round(f32(f32(self.itemCapacity * self.speed) * 60)), StatUnit.itemsSecond)
end

function StackConveyor.blends(
	self: StackConveyor,
	tile: any,
	rotation: number,
	otherx: number,
	othery: number,
	otherrot: number,
	otherblock: any
): boolean
	if tile.build ~= nil then
		-- Upstream reads the state off a StackConveyorBuild here, which the port
		-- can't yet tell from any other build.
		return notPorted("buildings")
	end
	return otherblock:outputsItems()
		and self:blendsArmored(tile, rotation, otherx, othery, otherrot, otherblock)
		and StackConveyor.instanceOf(otherblock)
end

function StackConveyor.drawPlanRegion(_self: StackConveyor, _plan: any, _list: any)
	notPorted("rendering")
end

function StackConveyor.rotatedOutput(_self: StackConveyor, _x: number, _y: number, _destination: any?): boolean
	return notPorted("World")
end

-- Autotiler's defaults, the ones this class doesn't define.
StackConveyor.sliced = Autotiler.sliced
StackConveyor.topHalf = Autotiler.topHalf
StackConveyor.botHalf = Autotiler.botHalf
StackConveyor.getTiling = Autotiler.getTiling
StackConveyor.buildBlending = Autotiler.buildBlending
StackConveyor.transformCase = Autotiler.transformCase
StackConveyor.facing = Autotiler.facing
StackConveyor.blendsBuildPlan = Autotiler.blendsBuildPlan
StackConveyor.blendsInt = Autotiler.blendsInt
StackConveyor.blendsArmored = Autotiler.blendsArmored
StackConveyor.notLookingAt = Autotiler.notLookingAt
StackConveyor.lookingAtEither = Autotiler.lookingAtEither
StackConveyor.lookingAt = Autotiler.lookingAt

-- Whether x is a StackConveyor: its class, or a superclass of its class, is StackConveyor.
function StackConveyor.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == StackConveyor then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return StackConveyor
