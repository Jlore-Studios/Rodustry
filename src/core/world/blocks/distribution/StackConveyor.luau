--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/distribution/StackConveyor.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: partial: the block and its building; no drawing.

-- A conveyor for stacks: a loading dock gathers a full stack, the line moves it in
-- steps, and an unloading dock (or, outputRouter off, a router end) hands it out.
-- It wants power to run at speed, baseEfficiency of it for free.
--
-- The translation: StackConveyor implements Autotiler, so it copies its defaults
-- below and defines blends (Autotiler's header). The protected statics stateMove,
-- stateLoad and stateUnload are module fields, as statics are.
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - Rendering: drawPlanRegion and the building's drawing read the regions, which
--     stay nil, and the glow with them. The sounds are nil, as every block's are.
local Autotiler = require("../Autotiler")
local Block = require("../../Block")
local BlockGroup = require("../../meta/BlockGroup")
local Building: any = require("../../../entities/Building")
local BuildingCacheLayer = require("../../../graphics/BuildingCacheLayer")
local Conveyor = require("./Conveyor")
local Fx = require("../../../content/Fx")
local Geometry = require("../../../arc/math/geom/Geometry")
local Integer = require("../../../java/Integer")
local Mathf = require("../../../arc/math/Mathf")
local Num = require("../../../java/Num")
local Pal = require("../../../graphics/Pal")
local Point2 = require("../../../arc/math/geom/Point2")
local Sounds = require("../../../gen/Sounds")
local Stat = require("../../meta/Stat")
local StatUnit = require("../../meta/StatUnit")
local TargetPriority = require("../../../entities/TargetPriority")
local Vars = require("../../../Vars")

local f32 = Num.f32

local StackConveyor = setmetatable({}, Block)
StackConveyor.__index = StackConveyor

export type StackConveyor = any

StackConveyor.stateMove = 0
StackConveyor.stateLoad = 1
StackConveyor.stateUnload = 2

local stateMove = StackConveyor.stateMove
local stateLoad = StackConveyor.stateLoad
local stateUnload = StackConveyor.stateUnload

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

	self.ambientSound = Sounds.loopConveyor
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
	local b = tile.build
	if Building.instanceOf(b, StackConveyor.StackConveyorBuild) then
		local state = b.state
		if state == stateLoad then --standard conveyor mode
			return otherblock:outputsItems()
				and self:lookingAtEither(tile, rotation, otherx, othery, otherrot, otherblock)
		elseif state == stateUnload and not self.outputRouter then --router mode
			local other = Vars.world:build(otherx, othery)
			local s = if Building.instanceOf(other, StackConveyor.StackConveyorBuild) then other else nil
			return otherblock.acceptsItems
				and (not otherblock.noSideBlend or self:lookingAtEither(
					tile,
					rotation,
					otherx,
					othery,
					otherrot,
					otherblock
				))
				and (self:notLookingAt(tile, rotation, otherx, othery, otherrot, otherblock) or (StackConveyor.instanceOf(
					otherblock
				) and self:facing(otherx, othery, otherrot, tile.x, tile.y)))
				and not (s ~= nil and s.state == stateUnload)
				and not (
					s ~= nil
					and s.state == stateMove
					and not self:facing(otherx, othery, otherrot, tile.x, tile.y)
				)
		end
	end
	return otherblock:outputsItems()
		and self:blendsArmored(tile, rotation, otherx, othery, otherrot, otherblock)
		and StackConveyor.instanceOf(otherblock)
end

function StackConveyor.drawPlanRegion(_self: StackConveyor, _plan: any, _list: any)
	notPorted("rendering")
end

function StackConveyor.rotatedOutput(self: StackConveyor, x: number, y: number, _destination: any?): boolean
	local s = Vars.world:build(x, y)
	if Building.instanceOf(s, StackConveyor.StackConveyorBuild) then
		return s.state ~= stateUnload
	end
	return Block.rotatedOutput(self, x, y)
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

-- Java's StackConveyor.StackConveyorBuild.
local StackConveyorBuild = setmetatable({}, Building)
StackConveyorBuild.__index = StackConveyorBuild
StackConveyor.StackConveyorBuild = StackConveyorBuild
StackConveyor.buildClass = StackConveyorBuild

function StackConveyorBuild.construct(self: any, block: any)
	Building.construct(self, block)
	self.state = 0
	self.blendprox = 0

	self.link = -1
	self.cooldown = 0
	self.lastItem = nil

	self.proxUpdating = false
end

function StackConveyorBuild.drawCached(_self: any)
	notPorted("rendering")
end

function StackConveyorBuild.draw(_self: any)
	notPorted("rendering")
end

function StackConveyorBuild.dropped(self: any)
	Building.dropped(self)
	local prev = Geometry.d4((self.rotation + 2) % 4)
	if self.items:any() then
		self.link = Point2.pack(self.tile.x + prev.x, self.tile.y + prev.y)
		self.cooldown = 0
	else
		self.link = -1
	end
end

function StackConveyorBuild.drawCracks(_self: any)
	notPorted("rendering")
end

function StackConveyorBuild.payloadDraw(_self: any)
	notPorted("rendering")
end

function StackConveyorBuild.onProximityUpdate(self: any)
	Building.onProximityUpdate(self)
	self:recache()

	local block, tile, rotation = self.block, self.tile, self.rotation
	local lastState = self.state

	-- blends reads this building's state, so it is set in Java's order.
	self.state = stateMove

	local bits = block:buildBlending(tile, rotation, nil, true)
	if bits[1] == 0 and block:blendsInt(tile, rotation, 0) then
		local back = self:back()
		if
			not block:blendsInt(tile, rotation, 2)
			or (Building.instanceOf(back, StackConveyorBuild) and back.state == stateUnload)
		then
			self.state = stateLoad -- a 0 that faces into a conveyor with none behind it
		end
	end
	if
		block.outputRouter
		and bits[1] == 0
		and not block:blendsInt(tile, rotation, 0)
		and block:blendsInt(tile, rotation, 2)
	then
		self.state = stateUnload -- a 0 that faces into none with a conveyor behind it
	end
	if not block.outputRouter and not Building.instanceOf(self:front(), StackConveyorBuild) then
		self.state = stateUnload -- a 0 that faces into none with a conveyor behind it
	end

	if not Vars.headless then
		self.blendprox = 0

		for i = 0, 3 do
			if
				block:blendsInt(tile, rotation, i)
				and (
					self.state ~= stateUnload
					or block.outputRouter
					or i == 0
					or Building.instanceOf(self:nearby(Mathf.modInt(rotation - i, 4)), StackConveyorBuild)
				)
			then
				self.blendprox = Integer.bor(self.blendprox, Integer.shl(1, i))
			end
		end
	end

	--cannot load when facing
	if self.state == stateLoad then
		for _, near in self.proximity do
			if Building.instanceOf(near, StackConveyorBuild) and near:front() == self then
				self.state = stateMove
				break
			end
		end
	end

	--update other conveyor state when this conveyor's state changes
	if self.state ~= lastState then
		self.proxUpdating = true
		for _, near in self.proximity do
			if
				not (Building.instanceOf(near, StackConveyorBuild) and near.proxUpdating and near.state ~= stateUnload)
			then
				near:onProximityUpdate()
			end
		end
		self.proxUpdating = false
	end
end

function StackConveyorBuild.canUnload(self: any): boolean
	return self.state ~= stateLoad
end

function StackConveyorBuild.updateTile(self: any)
	local block, items = self.block, self.items
	--the item still needs to be "reeled" in when disabled
	local eff = if self.enabled then f32(self.efficiency + block.baseEfficiency) else 1

	--reel in crater
	if self.cooldown > 0 then
		self.cooldown = Mathf.clamp(f32(self.cooldown - f32(f32(block.speed * eff) * self:delta())), 0, block.recharge)
	end

	--indicates empty state
	if self.link == -1 then
		return
	end

	--crater needs to be centered
	if self.cooldown > 0 then
		return
	end

	--get current item
	if self.lastItem == nil or not items:has(self.lastItem) then
		self.lastItem = items:first()
	end

	--do not continue if disabled, will still allow one to be reeled in to prevent visual stacking
	if not self.enabled then
		return
	end

	if self.state == stateUnload then --unload
		-- Java's condition is (lastItem != null && !outputRouter) ? moveForward(lastItem) : dump(lastItem).
		while true do
			local moved
			if self.lastItem ~= nil and not block.outputRouter then
				moved = self:moveForward(self.lastItem)
			else
				moved = self:dump(self.lastItem)
			end
			if not moved then
				break
			end

			if not block.outputRouter then
				items:remove(self.lastItem, 1)
			end

			if not items:has(self.lastItem) then
				self:poofOut()
				self.lastItem = nil
				break
			end
		end
	else --transfer
		if self.state ~= stateLoad or items:total() >= self:getMaximumAccepted(self.lastItem) then
			local e = self:front()
			if Building.instanceOf(e, StackConveyorBuild) and e.team == self.team and e.link == -1 then
				e.items:add(items)
				e.lastItem = self.lastItem
				e.link = self.tile:pos()
				--▲ to | from ▼
				self.link = -1
				items:clear()

				self.cooldown = block.recharge
				e.cooldown = 1
			end
		end
	end
end

function StackConveyorBuild.overwrote(self: any, builds: any)
	local build = builds:first()
	if Building.instanceOf(build, Conveyor.ConveyorBuild) then
		local item = build.items:first()
		if item ~= nil then
			self:handleStack(item, build.items:get(item), nil)
		end
	end
end

function StackConveyorBuild.shouldAmbientSound(_self: any): boolean
	return false --has no moving parts;
end

function StackConveyorBuild.poofIn(self: any)
	self.link = self.tile:pos()
	self.block.loadEffect:at(self)
end

function StackConveyorBuild.poofOut(self: any)
	self.block.unloadEffect:at(self)
	self.link = -1
end

function StackConveyorBuild.acceptStack(self: any, item: any, amount: number, source: any): number
	if self.items:any() and not self.items:has(item) then
		return 0
	end
	return Building.acceptStack(self, item, amount, source)
end

function StackConveyorBuild.handleItem(self: any, source: any, item: any)
	if self.items:isEmpty() and self.tile ~= nil then
		self:poofIn()
	end
	Building.handleItem(self, source, item)
	self.lastItem = item
end

function StackConveyorBuild.handleStack(self: any, item: any, amount: number, source: any)
	if amount <= 0 then
		return
	end
	if self.items:isEmpty() and self.tile ~= nil then
		self:poofIn()
	end
	Building.handleStack(self, item, amount, source)
	self.lastItem = item
end

-- Java's try/finally: nothing in super.removeStack throws.
function StackConveyorBuild.removeStack(self: any, item: any, amount: number): number
	local removed = Building.removeStack(self, item, amount)
	if self.items:isEmpty() then
		self:poofOut()
	end
	return removed
end

function StackConveyorBuild.itemTaken(self: any, _item: any)
	if self.items:isEmpty() then
		self:poofOut()
	end
end

function StackConveyorBuild.acceptItem(self: any, source: any, item: any): boolean
	local items = self.items
	if self == source then
		return items:total() < self.block.itemCapacity and (not items:any() or items:has(item)) --player threw items
	end
	if self.cooldown > f32(self.block.recharge - 1) then
		return false --still cooling down
	end
	return not (
		self.state ~= stateLoad --not a loading dock
		or (items:any() and not items:has(item)) --incompatible items
		or items:total() >= self:getMaximumAccepted(item) --filled to capacity
		or self:front() == source
	)
end

function StackConveyorBuild.write(self: any, write: any)
	Building.write(self, write)

	write:i(self.link)
	write:f(self.cooldown)
end

function StackConveyorBuild.read(self: any, read: any, revision: number)
	Building.read(self, read, revision)

	self.link = read:i()
	self.cooldown = read:f()
	self.lastItem = self.items:first()
end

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
