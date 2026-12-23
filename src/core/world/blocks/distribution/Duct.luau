--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/distribution/Duct.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: partial: the block and its building; no drawing or placement line.

-- Erekir's belt: one item at a time, an item every speed ticks, drawn under what it
-- feeds. An armored one blends only head-on, as an armored conveyor does.
--
-- The translation: Duct implements Autotiler, so it copies its defaults below and
-- defines blends and blendsArmored (Autotiler's header).
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - Rendering: drawPlanRegion, icons and the building's drawing read the regions,
--     which stay nil.
--   - Placement: handlePlacementLine is Placement's.
local Autotiler = require("../Autotiler")
local Block = require("../../Block")
local BlockGroup = require("../../meta/BlockGroup")
local Blocks = require("../../../content/Blocks")
local Building: any = require("../../../entities/Building")
local BuildingCacheLayer = require("../../../graphics/BuildingCacheLayer")
local DuctBridge = require("./DuctBridge")
local DuctJunction = require("./DuctJunction")
local Edges = require("../../Edges")
local Env = require("../../meta/Env")
local Geometry = require("../../../arc/math/geom/Geometry")
local ItemBridge = require("./ItemBridge")
local LAccess = require("../../../logic/LAccess")
local Mathf = require("../../../arc/math/Mathf")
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

function Duct.getReplacement(self: Duct, req: any, plans: any): any
	if
		self.junctionReplacement == nil
		or not self.junctionReplacement:unlockedNow()
		or self.junctionReplacement:isHidden()
	then
		return self
	end
	-- Upstream asks for req's block, not the plan's it looks at, so this does too.
	local function cont(p: any): boolean
		return plans:containsBoolf(function(o: any): boolean
			return o.x == req.x + p.x
				and o.y == req.y + p.y
				and (Duct.instanceOf(req.block) or DuctJunction.instanceOf(req.block))
		end)
	end
	if not cont(Geometry.d4(req.rotation)) or not cont(Geometry.d4(req.rotation - 2)) then
		return self
	end
	local tile = req:tile()
	return if tile ~= nil
			and Duct.instanceOf(tile:block())
			and Mathf.modInt(tile.build.rotation - req.rotation, 2) == 1
		then self.junctionReplacement
		else self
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

-- Java's Duct.DuctBuild.
local DuctBuild = setmetatable({}, Building)
DuctBuild.__index = DuctBuild
Duct.DuctBuild = DuctBuild
Duct.buildClass = DuctBuild

function DuctBuild.construct(self: any, block: any)
	Building.construct(self, block)
	self.progressField = 0
	self.current = nil
	self.recDir = 0
	self.blendbits = 0
	self.xscl = 0
	self.yscl = 0
	self.blending = 0
	self.next = nil
	self.prev = nil
	self.nextc = nil
	self.capped = false
	self.backCapped = false
end

-- draw() and draw(under), which drawCached calls: drawUnder is the second, drawAt what both call.
function DuctBuild.draw(self: any)
	self:drawUnder(false)
end

function DuctBuild.drawCached(self: any)
	self:drawUnder(true)
end

function DuctBuild.drawUnder(_self: any, _under: boolean)
	notPorted("rendering")
end

function DuctBuild.payloadDraw(_self: any)
	notPorted("rendering")
end

function DuctBuild.updateTile(self: any)
	local speed = self.block.speed
	self.progressField = f32(self.progressField + f32(f32(self:edelta() / speed) * 2))

	if self.current ~= nil and self.next ~= nil then
		if self.progressField >= f32(1 - f32(1 / speed)) and self:moveForward(self.current) then
			self.items:remove(self.current, 1)
			self.current = nil
			self.progressField = math.fmod(self.progressField, f32(1 - f32(1 / speed)))
		end
	else
		self.progressField = 0
	end

	if self.current == nil and self.items:total() > 0 then
		self.current = self.items:first()
	end
end

function DuctBuild.acceptItem(self: any, source: any, _item: any): boolean
	if self.current ~= nil or self.items:total() ~= 0 then
		return false
	end
	if self.block.armored then
		--armored acceptance
		return (source.block.rotate and source:front() == self and source.block.hasItems and source.block.isDuct)
			or Edges.getFacingEdge(source.tile, self.tile):relativeTo(self.tile) == self.rotation
	end
	--standard acceptance - do not accept from front
	if source.block.rotate and self.next == source then
		return false
	end
	local facing = Edges.getFacingEdge(source.tile, self.tile)
	return facing ~= nil and math.abs(facing:relativeTo(self.tile.x, self.tile.y) - self.rotation) ~= 2
end

function DuctBuild.removeStack(self: any, item: any, amount: number): number
	local removed = Building.removeStack(self, item, amount)
	if item == self.current then
		self.current = nil
	end
	return removed
end

function DuctBuild.handleStack(self: any, item: any, amount: number, source: any)
	Building.handleStack(self, item, amount, source)
	self.current = item
end

function DuctBuild.handleItem(self: any, source: any, item: any)
	self.current = item
	self.progressField = -1
	self.recDir = self:relativeToEdge(source.tile)
	self.items:add(item, 1)
	self:noSleep()
end

function DuctBuild.onProximityUpdate(self: any)
	Building.onProximityUpdate(self)
	self:recache()

	local bits = self.block:buildBlending(self.tile, self.rotation, nil, true)
	self.blendbits = bits[1]
	self.xscl = bits[2]
	self.yscl = bits[3]
	self.blending = bits[5]
	local next = self:front()
	self.next = next
	self.nextc = if Building.instanceOf(next, DuctBuild) then next else nil

	local prev = self:back()
	self.prev = prev
	self.capped = next == nil or next.team ~= self.team or not next.block.hasItems
	self.backCapped = self.blendbits == 0 and (prev == nil or prev.team ~= self.team or not prev.block.hasItems)
end

function DuctBuild.version(_self: any): number
	return 1
end

function DuctBuild.write(self: any, write: any)
	Building.write(self, write)
	write:b(self.recDir)
end

function DuctBuild.read(self: any, read: any, revision: number)
	Building.read(self, read, revision)
	if revision >= 1 then
		self.recDir = read:b()
	end
	self.current = self.items:first()
end

function DuctBuild.sense(self: any, sensor: any): number
	if sensor == LAccess.progress then
		return self.progressField
	end
	return Building.sense(self, sensor)
end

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
