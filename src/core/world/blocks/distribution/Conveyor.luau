--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/distribution/Conveyor.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: partial: the data, init and the placement reads; no building or drawing.

-- The belt everything rides: items move along it to the block it faces, at most
-- capacity of them held itemSpace apart.
--
-- The translation: Conveyor implements Autotiler, so it copies its defaults below and
-- defines blends (Autotiler's header); the private statics itemSpace and capacity are
-- module fields, as statics are.
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - The building: ConveyorBuild, upstream's inner class (a ChainedBuilding), comes
--     with the buildings, and with it the item flow.
--   - Rendering: drawPlanRegion and icons read the regions, which stay nil.
--     The sounds are nil, as every block's are.
--   - Placement: handlePlacementLine is Placement's, and getReplacement past an unset
--     junctionReplacement reads BuildPlans and their tiles.
local Autotiler = require("../Autotiler")
local Block = require("../../Block")
local BlockGroup = require("../../meta/BlockGroup")
local Blocks = require("../../../content/Blocks")
local DuctBridge = require("./DuctBridge")
local ItemBridge = require("./ItemBridge")
local Num = require("../../../java/Num")
local Stat = require("../../meta/Stat")
local StatUnit = require("../../meta/StatUnit")
local TargetPriority = require("../../../entities/TargetPriority")

local f32 = Num.f32

local Conveyor = setmetatable({}, Block)
Conveyor.__index = Conveyor

export type Conveyor = any

Conveyor.itemSpace = f32(0.4)
Conveyor.capacity = 3

local function notPorted(what: string): never
	error(`Conveyor: not yet ported ({what})`, 3)
end

function Conveyor.construct(self: Conveyor, name: string)
	Block.construct(self, name)
	self.regions = nil

	self.speed = 0
	self.displayedSpeed = 0
	self.pushUnits = true

	self.junctionReplacement = nil
	self.bridgeReplacement = nil

	self.rotate = true
	self.update = true
	self.group = BlockGroup.transportation
	self.hasItems = true
	self.itemCapacity = Conveyor.capacity
	self.priority = TargetPriority.transport
	self.conveyorPlacement = true
	self.underBullets = true

	self.ambientSound = nil -- Sounds.loopConveyor (sounds aren't ported)
	self.ambientSoundVolume = f32(0.0022)
	self.unloadable = false
	self.noUpdateDisabled = false
end

function Conveyor.new(name: string): Conveyor
	local self = setmetatable({}, Conveyor)
	Conveyor.construct(self, name)
	return self
end

function Conveyor.setStats(self: Conveyor)
	Block.setStats(self)

	--have to add a custom calculated speed, since the actual movement speed is apparently not linear
	self.stats:add(Stat.itemsMoved, self.displayedSpeed, StatUnit.itemsSecond)
end

function Conveyor.init(self: Conveyor)
	Block.init(self)

	if self.junctionReplacement == nil then
		self.junctionReplacement = Blocks.junction
	end
	if
		self.bridgeReplacement == nil
		or not (ItemBridge.instanceOf(self.bridgeReplacement) or DuctBridge.instanceOf(self.bridgeReplacement))
	then
		self.bridgeReplacement = Blocks.itemBridge
	end
end

function Conveyor.drawPlanRegion(_self: Conveyor, _plan: any, _list: any)
	notPorted("rendering")
end

function Conveyor.blends(
	self: Conveyor,
	tile: any,
	rotation: number,
	otherx: number,
	othery: number,
	otherrot: number,
	otherblock: any
): boolean
	return (
		otherblock:outputsItems()
		or (self:lookingAt(tile, rotation, otherx, othery, otherblock) and otherblock.hasItems)
	) and self:lookingAtEither(tile, rotation, otherx, othery, otherrot, otherblock)
end

--stack conveyors should be bridged over, not replaced
function Conveyor.canReplace(self: Conveyor, other: any): boolean
	local StackConveyor = (require :: any)("./StackConveyor")
	return Block.canReplace(self, other) and not StackConveyor.instanceOf(other)
end

function Conveyor.handlePlacementLine(self: Conveyor, _plans: any)
	if self.bridgeReplacement == nil then
		return
	end
	notPorted("Placement")
end

function Conveyor.icons(_self: Conveyor): { any }
	return notPorted("rendering")
end

function Conveyor.isAccessible(_self: Conveyor): boolean
	return true
end

function Conveyor.getReplacement(self: Conveyor, _req: any, _plans: any): any
	if self.junctionReplacement == nil then
		return self
	end
	return notPorted("BuildPlan")
end

-- Autotiler's defaults, the ones this class doesn't define.
Conveyor.sliced = Autotiler.sliced
Conveyor.topHalf = Autotiler.topHalf
Conveyor.botHalf = Autotiler.botHalf
Conveyor.getTiling = Autotiler.getTiling
Conveyor.buildBlending = Autotiler.buildBlending
Conveyor.transformCase = Autotiler.transformCase
Conveyor.facing = Autotiler.facing
Conveyor.blendsBuildPlan = Autotiler.blendsBuildPlan
Conveyor.blendsInt = Autotiler.blendsInt
Conveyor.blendsArmored = Autotiler.blendsArmored
Conveyor.notLookingAt = Autotiler.notLookingAt
Conveyor.lookingAtEither = Autotiler.lookingAtEither
Conveyor.lookingAt = Autotiler.lookingAt

-- Whether x is a Conveyor: its class, or a superclass of its class, is Conveyor.
function Conveyor.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == Conveyor then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return Conveyor
