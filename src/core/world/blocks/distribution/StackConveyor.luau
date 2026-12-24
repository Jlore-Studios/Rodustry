--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/distribution/StackConveyor.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: they rest.

-- A conveyor for stacks: a loading dock gathers a full stack, the line moves it in
-- steps, and an unloading dock (or, outputRouter off, a router end) hands it out.
-- It wants power to run at speed, baseEfficiency of it for free.
--
-- The translation: StackConveyor implements Autotiler, so it copies its defaults
-- below and defines blends (Autotiler's header). The protected statics stateMove,
-- stateLoad and stateUnload are module fields, as statics are.
local Autotiler = require("../Autotiler")
local Blending = require("../../../arc/graphics/Blending")
local Block = require("../../Block")
local BlockGroup = require("../../meta/BlockGroup")
local Building: any = require("../../../entities/Building")
local BuildingCacheLayer = require("../../../graphics/BuildingCacheLayer")
local Conveyor = require("./Conveyor")
local Draw = require("../../../arc/graphics/g2d/Draw")
local Fx = require("../../../content/Fx")
local Geometry = require("../../../arc/math/geom/Geometry")
local Idle = require("../../../entities/Idle")
local Integer = require("../../../java/Integer")
local Interp = require("../../../arc/math/Interp")
local Layer = require("../../../graphics/Layer")
local Mathf = require("../../../arc/math/Mathf")
local Num = require("../../../java/Num")
local Pal = require("../../../graphics/Pal")
local Point2 = require("../../../arc/math/geom/Point2")
local Sounds = require("../../../gen/Sounds")
local Stat = require("../../meta/Stat")
local StatUnit = require("../../meta/StatUnit")
local TargetPriority = require("../../../entities/TargetPriority")
local Tmp = require("../../../arc/util/Tmp")
local Vars = require("../../../Vars")

local f32 = Num.f32
local tilesize = Vars.tilesize
local SliceMode = Autotiler.SliceMode

local StackConveyor = setmetatable({}, Block)
StackConveyor.__index = StackConveyor

export type StackConveyor = any

StackConveyor.stateMove = 0
StackConveyor.stateLoad = 1
StackConveyor.stateUnload = 2

local stateMove = StackConveyor.stateMove
local stateLoad = StackConveyor.stateLoad
local stateUnload = StackConveyor.stateUnload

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

function StackConveyor.drawPlanRegion(self: StackConveyor, plan: any, list: any)
	local bits = self:getTiling(plan, list)

	if bits == nil then
		return
	end

	local region = self.regions[1]
	Draw.rect(region, plan:drawx(), plan:drawy(), plan.rotation * 90)

	for i = 0, 3 do
		if bit32.band(bits[4], bit32.lshift(1, i)) == 0 then
			Draw.rect(self.edgeRegion, plan:drawx(), plan:drawy(), (plan.rotation - i) * 90)
		end
	end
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

function StackConveyorBuild.drawCached(self: any)
	local block, x, y, rotation = self.block, self.x, self.y, self.rotation
	local blendprox = self.blendprox

	Draw.rect(block.regions[self.state + 1], x, y, self:rotdeg())

	for i = 0, 3 do
		if bit32.band(blendprox, bit32.lshift(1, i)) == 0 then
			Draw.rect(block.edgeRegion, x, y, (rotation - i) * 90)
		end
	end

	--draw inputs
	if self.state == stateLoad then
		for i = 0, 3 do
			local dir = Mathf.modInt(rotation - i, 4)
			local near = self:nearby(dir)
			if
				bit32.band(blendprox, bit32.lshift(1, i)) ~= 0
				and i ~= 0
				and near ~= nil
				and not near.block.squareSprite
			then
				Draw.rect(
					block:sliced(block.regions[1], SliceMode.bottom),
					x + Geometry.d4x(dir) * tilesize * 0.75,
					y + Geometry.d4y(dir) * tilesize * 0.75,
					dir * 90
				)
			end
		end
	elseif self.state == stateUnload then --front unload
		--TOOD hacky front check
		if bit32.band(blendprox, 1) ~= 0 and self:front() ~= nil and not self:front().block.squareSprite then
			Draw.rect(
				block:sliced(block.regions[1], SliceMode.top),
				x + Geometry.d4x(rotation) * tilesize * 0.75,
				y + Geometry.d4y(rotation) * tilesize * 0.75,
				rotation * 90
			)
		end
	end
end

function StackConveyorBuild.draw(self: any)
	Idle.settled(self)
	local block, x, y, rotation = self.block, self.x, self.y, self.rotation
	Draw.z(Layer.block - 0.1)

	local from = Vars.world:tile(self.link)

	if block.glowRegion:found() and self.power ~= nil and self.power.status > 0 then
		Draw.z(Layer.blockAdditive)
		Draw.color(block.glowColor, block.glowAlpha * self.power.status)
		Draw.blend(Blending.additive)
		Draw.rect(if self.state == stateLoad then block.edgeGlowRegion else block.glowRegion, x, y, rotation * 90)
		Draw.blend()
		Draw.color()
		Draw.z(Layer.block - 0.1)
	end

	if self.link == -1 or from == nil or self.lastItem == nil then
		return
	end

	local fromRot = if from.build == nil then rotation else from.build.rotation

	--offset
	Tmp.v1:set(from:worldx(), from:worldy())
	Tmp.v2:set(x, y)
	Tmp.v1:interpolate(Tmp.v2, f32(1 - self.cooldown), Interp.linear)

	--rotation
	local a = fromRot % 4 * 90
	local b = rotation % 4 * 90
	if fromRot % 4 == 3 and rotation % 4 == 0 then
		a = -1 * 90
	end
	if fromRot % 4 == 0 and rotation % 4 == 3 then
		a = 4 * 90
	end

	if block.glowRegion:found() then
		Draw.z(Layer.blockAdditive + 0.01)
	end

	--stack
	Draw.rect(
		block.stackRegion,
		Tmp.v1.x,
		Tmp.v1.y,
		Mathf.lerp(a, b, Interp.smooth(f32(1 - Mathf.clamp(f32(self.cooldown * 2), 0, 1))))
	)

	--item
	local size = Vars.itemSize * Mathf.lerp(math.min(self.items:total() / block.itemCapacity, 1), 1, 0.4)
	Draw.rect(self.lastItem.fullIcon, Tmp.v1.x, Tmp.v1.y, size, size, 0)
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

function StackConveyorBuild.drawCracks(self: any)
	Draw.z(Layer.block - 0.15)
	Building.drawCracks(self)
end

function StackConveyorBuild.payloadDraw(self: any)
	Draw.rect(self.block.fullIcon, self.x, self.y)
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
		local hot = self.cooldown > f32(block.recharge - 1)
		self.cooldown = Mathf.clamp(f32(self.cooldown - f32(f32(block.speed * eff) * self:delta())), 0, block.recharge)
		if hot and self.cooldown <= f32(block.recharge - 1) then
			-- it takes items from now on
			Idle.tell(self)
		end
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
				Idle.wake(e)
				e.items:add(items)
				e.lastItem = self.lastItem
				e.link = self.tile:pos()
				--▲ to | from ▼
				self.link = -1
				items:clear()

				self.cooldown = block.recharge
				e.cooldown = 1
				Idle.tell(self)
			end
		end
	end
end

-- One rests while its stack is on its way, or there is none, or nobody takes it (Idle.luau). Whoever waits for it to be without one follows
-- it, and is told where its link goes.
function StackConveyorBuild.idleFor(self: any): (number, number?, boolean?)
	local items = self.items
	if getmetatable(self).updateTile ~= StackConveyorBuild.updateTile or not self.enabled then
		return 0
	end
	local block, cooldown = self.block, self.cooldown
	if cooldown > 0 then
		local speed = block.speed * (self.efficiency + block.baseEfficiency) * self.timeScale
		-- until it takes items again, or has the stack
		local hot = cooldown - (block.recharge - 1)
		local left = if self.state == stateLoad and hot > 0 then hot elseif self.link == -1 then math.huge else cooldown
		return if speed > 0 then math.min(Idle.steady(self), left / speed - 0.01) else 0, nil, true
	elseif self.link == -1 then
		return Idle.steady(self), nil, true
	elseif self.lastItem == nil or not items:has(self.lastItem) then
		return 0
	end
	local ahead = self:front()
	if self.state == stateUnload then
		if self.block.outputRouter then
			return if self:dumpBlocked(self.lastItem) then Idle.steady(self) else 0, nil, true
		elseif ahead ~= nil then
			if ahead.team ~= self.team then
				Idle.follow(ahead, self)
			elseif ahead:acceptItem(self, self.lastItem) or not Idle.watchAccept(ahead, self, self) then
				return 0
			end
		end
	elseif self.state ~= stateLoad or items:total() >= self:getMaximumAccepted(self.lastItem) then
		if ahead ~= nil then
			if Building.instanceOf(ahead, StackConveyorBuild) and ahead.team == self.team and ahead.link == -1 then
				return 0
			end
			Idle.follow(ahead, self)
		end
	end
	return Idle.steady(self), nil, true
end

-- The stack comes nearer.
function StackConveyorBuild.catchUp(self: any, idle: any, from: number, to: number)
	local cooldown = self.cooldown
	if cooldown > 0 then
		local block, deltas, kept, scale = self.block, idle.deltas, Idle.KEPT, self.timeScale
		local pace = f32(block.speed * f32(self.efficiency + block.baseEfficiency))
		for pass = from + 1, to do
			cooldown = Mathf.clamp(f32(cooldown - f32(pace * f32(deltas[pass % kept + 1] * scale))), 0, block.recharge)
			if cooldown == 0 then
				break
			end
		end
		self.cooldown = cooldown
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
	Idle.wake(self)
	self.link = self.tile:pos()
	self.block.loadEffect:at(self)
end

function StackConveyorBuild.poofOut(self: any)
	self.block.unloadEffect:at(self)
	Idle.wake(self)
	self.link = -1
	Idle.tell(self)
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
	-- a rest of a loading dock ends before this does (idleFor)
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

-- It takes nothing if it isn't a loading dock, nor while it cools down, is full or holds another item.
Idle.accepting(StackConveyorBuild, function(self: any, _source: any, who: any): boolean
	Idle.watch(self.items, who)
	Idle.follow(self, who)
	return true
end)

function StackConveyorBuild.write(self: any, write: any)
	Idle.settled(self)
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
