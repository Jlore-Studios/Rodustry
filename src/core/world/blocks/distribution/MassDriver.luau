--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/distribution/MassDriver.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: partial: all but the reload stat's text.

-- Shoots its items in a bolt to a linked driver up to range away: the two align,
-- the shooter fires a full minDistribute, and the receiver takes them on landing.
--
-- The translation: Point2.class, one config key, is the Point2 module, and
-- Integer.class, the other, is Block.INTEGER (Block's header), as ItemBridge's
-- are; the handlers write the building's link as upstream's do. DriverState is the
-- nested enum (its all, upstream's values()), and DriverBulletData the nested
-- Poolable the bolt carries: made whole here, its items sized to the content as
-- upstream's field initializer sizes them.
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - UI: the reload stat's text.
--   - The bolt: upstream's field initializer makes a MassDriverBolt, which registers
--     as bullet content. Here bullet stays nil in a hand-made driver, as a turret's
--     drawer does: a content build's dump carries the bolt as its own bullet entry
--     and the reference to it replaces the nil, where making one in construct would
--     register a second, orphan bolt in that build (HANDOFF.md, Open problems).
local Angles = require("../../../arc/math/Angles")
local Block = require("../../Block")
local Building: any = require("../../../entities/Building")
local Draw = require("../../../arc/graphics/g2d/Draw")
local Drawf = require("../../../graphics/Drawf")
local Effect: any = require("../../../entities/Effect")
local Env = require("../../meta/Env")
local Fx = require("../../../content/Fx")
local JavaEnum = require("../../../java/JavaEnum")
local LAccess = require("../../../logic/LAccess")
local Layer = require("../../../graphics/Layer")
local Lines = require("../../../arc/graphics/g2d/Lines")
local Mathf = require("../../../arc/math/Mathf")
local Num = require("../../../java/Num")
local OrderedSet = require("../../../arc/struct/OrderedSet")
local Pal = require("../../../graphics/Pal")
local Point2 = require("../../../arc/math/geom/Point2")
local Pool = require("../../../arc/util/pooling/Pool")
local Pools = require("../../../arc/util/pooling/Pools")
local RotBlock = require("../RotBlock")
local Stat = require("../../meta/Stat")
local StatUnit = require("../../meta/StatUnit")
local Time = require("../../../arc/util/Time")
local Tmp = require("../../../arc/util/Tmp")
local Vars = require("../../../Vars")

local f32 = Num.f32
local tilesize = Vars.tilesize

local MassDriver = setmetatable({}, Block)
MassDriver.__index = MassDriver

export type MassDriver = any

local DriverState: { [string]: any } = {
	idle = JavaEnum.value("idle", 0), --nothing is shooting at this mass driver and it does not have any target
	accepting = JavaEnum.value("accepting", 1), --currently getting shot at, unload items
	shooting = JavaEnum.value("shooting", 2),
}
DriverState.all = table.freeze(JavaEnum.values(DriverState))
MassDriver.DriverState = table.freeze(DriverState)

local DriverBulletData = {}
DriverBulletData.__index = DriverBulletData
DriverBulletData[Pool.Poolable] = true
MassDriver.DriverBulletData = DriverBulletData

export type DriverBulletData = any

function DriverBulletData.new(): DriverBulletData
	local self = setmetatable({}, DriverBulletData)
	self.from = nil
	self.to = nil
	local items = table.create(Vars.content:items().size, 0)
	self.items = items
	return self
end

function DriverBulletData.reset(self: DriverBulletData)
	self.from = nil
	self.to = nil
end

local function notPorted(what: string): never
	error(`MassDriver: not yet ported ({what})`, 3)
end

function MassDriver.construct(self: MassDriver, name: string)
	Block.construct(self, name)
	self.range = 0
	self.rotateSpeed = f32(5)
	self.translation = f32(7)
	self.minDistribute = 10
	self.knockback = f32(4)
	self.reload = f32(100)
	self.bullet = nil -- new MassDriverBolt() (the header says why it waits)
	self.bulletSpeed = f32(5.5)
	self.bulletLifetime = f32(200)
	self.shootEffect = Fx.shootBig2
	self.smokeEffect = Fx.shootBigSmoke2
	self.receiveEffect = Fx.mineBig
	self.shootSound = nil -- Sounds.massdriver (sounds aren't ported)
	self.receiveSound = nil -- Sounds.massdriverReceive (sounds aren't ported)
	self.shootSoundVolume = f32(0.5)
	self.shake = f32(3)
	self.baseRegion = nil

	self.update = true
	self.solid = true
	self.configurable = true
	self.hasItems = true
	self.hasPower = true
	self.outlineIcon = true
	self.sync = true
	self.envEnabled = Num.int32(bit32.bor(self.envEnabled, Env.space))

	--point2 is relative
	self:config(Point2, function(tile: any, point: any)
		tile.link = Point2.pack(point.x + tile:tileX(), point.y + tile:tileY())
	end)
	self:config(Block.INTEGER, function(tile: any, point: any)
		tile.link = point
	end)
end

function MassDriver.new(name: string): MassDriver
	local self = setmetatable({}, MassDriver)
	MassDriver.construct(self, name)
	return self
end

function MassDriver.load(self: MassDriver)
	Block.load(self)

	self.bullet:load() --double loading is fine
end

function MassDriver.setStats(self: MassDriver)
	Block.setStats(self)

	self.stats:add(Stat.shootRange, f32(self.range / Vars.tilesize), StatUnit.blocks)
	-- The value is a StatValue (a function); displaying it needs the UI tables, as every StatValue's does.
	self.stats:add(Stat.reload, function(_table: any)
		notPorted("UI")
	end)
	self.stats:add(Stat.receiveRate, 60, StatUnit.itemsSecond)
end

function MassDriver.icons(self: MassDriver): { any }
	return { self.baseRegion, self.region }
end

function MassDriver.drawPlace(self: MassDriver, x: number, y: number, rotation: number, valid: boolean)
	Block.drawPlace(self, x, y, rotation, valid)

	Drawf.dashCircle(x * tilesize, y * tilesize, self.range, Pal.accent)

	--check if a mass driver is selected while placing this driver
	local config = (Vars :: any).control.input.config
	if not config:isShown() then
		return
	end
	local selected = config:getSelected()
	if selected == nil or selected.block ~= self or not selected:within(x * tilesize, y * tilesize, self.range) then
		return
	end

	--if so, draw a dotted line towards it while it is in range
	local sin = Mathf.absin(Time.time, 6, 1)
	Tmp.v1
		:set(x * tilesize + self.offset, y * tilesize + self.offset)
		:sub(selected.x, selected.y)
		:limit((self.size / 2 + 1) * tilesize + sin + 0.5)
	local x2, y2 = x * tilesize - Tmp.v1.x, y * tilesize - Tmp.v1.y
	local x1, y1 = selected.x + Tmp.v1.x, selected.y + Tmp.v1.y
	local segs = Num.toInt(selected:dst(x * tilesize, y * tilesize) / tilesize)

	Lines.stroke(4, Pal.gray)
	Lines.dashLine(x1, y1, x2, y2, segs)
	Lines.stroke(2, Pal.placing)
	Lines.dashLine(x1, y1, x2, y2, segs)
	Draw.reset()
end

-- Java's MassDriver.MassDriverBuild. Its rotation, a float, hides Building's, the int every save starts with, so here
-- it is rotationField and Building's keeps the name.
local MassDriverBuild: any = setmetatable({}, Building)
MassDriverBuild.__index = MassDriverBuild
MassDriverBuild[RotBlock] = true
MassDriver.MassDriverBuild = MassDriverBuild
MassDriver.buildClass = MassDriverBuild

function MassDriverBuild.construct(self: any, block: any)
	Building.construct(self, block)
	self.link = -1
	self.rotationField = 90
	self.reloadCounter = 0
	self.state = DriverState.idle
	--TODO use queue? this array usually holds about 3 shooters max anyway
	self.waitingShooters = OrderedSet.new()
end

function MassDriverBuild.buildRotation(self: any): number
	return self.rotationField
end

function MassDriverBuild.currentShooter(self: any): any?
	return if self.waitingShooters:isEmpty() then nil else self.waitingShooters:first()
end

function MassDriverBuild.updateTile(self: any)
	local block, items, waitingShooters = self.block, self.items, self.waitingShooters
	local itemCapacity, minDistribute = block.itemCapacity, block.minDistribute
	local link = Vars.world:build(self.link)
	local hasLink = self:linkValid()

	if hasLink then
		self.link = link:pos()
	end

	--reload regardless of state
	if self.reloadCounter > 0 then
		self.reloadCounter = Mathf.clamp(f32(self.reloadCounter - f32(self:edelta() / block.reload)))
	end

	local current = self:currentShooter()

	--cleanup waiting shooters that are not valid
	if current ~= nil and not self:shooterValid(current) then
		waitingShooters:remove(current)
	end

	--switch states
	if self.state == DriverState.idle then
		--start accepting when idle and there's space
		if not waitingShooters:isEmpty() and itemCapacity - items:total() >= minDistribute then
			self.state = DriverState.accepting
		elseif hasLink then --switch to shooting if there's a valid link.
			self.state = DriverState.shooting
		end
	end

	--dump when idle or accepting
	if self.state == DriverState.idle or self.state == DriverState.accepting then
		self:dumpAccumulate()
	end

	--skip when there's no power
	if self.efficiency <= 0 then
		return
	end

	if self.state == DriverState.accepting then
		--if there's nothing shooting at this, bail - OR, items full
		if self:currentShooter() == nil or itemCapacity - items:total() < minDistribute then
			self.state = DriverState.idle
			return
		end

		--align to shooter rotation
		self.rotationField = Angles.moveToward(
			self.rotationField,
			self:angleTo(self:currentShooter()),
			f32(block.rotateSpeed * self.efficiency)
		)
	elseif self.state == DriverState.shooting then
		--if there's nothing to shoot at OR someone wants to shoot at this thing, bail
		if not hasLink or (not waitingShooters:isEmpty() and itemCapacity - items:total() >= minDistribute) then
			self.state = DriverState.idle
			return
		end

		local targetRotation = self:angleTo(link)

		if
			items:total() >= minDistribute --must shoot minimum amount of items
			and link.block.itemCapacity - link.items:total() >= minDistribute --must have minimum amount of space
		then
			local other = link
			other.waitingShooters:add(self)

			if self.reloadCounter <= f32(0.0001) then
				--align to target location
				self.rotationField =
					Angles.moveToward(self.rotationField, targetRotation, f32(block.rotateSpeed * self.efficiency))

				--fire when it's the first in the queue and angles are ready.
				if
					other:currentShooter() == self
					and other.state == DriverState.accepting
					and Angles.near(self.rotationField, targetRotation, 2)
					and Angles.near(other.rotationField, f32(targetRotation + 180), 2)
				then
					--actually fire
					self:fire(other)
					local timeToArrive = Num.min(
						f32(block.bulletLifetime / self.timeScale),
						f32(self:dst(other) / f32(block.bulletSpeed * self.timeScale))
					)
					Time.run(timeToArrive, function()
						--remove waiting shooters, it's done firing
						other.waitingShooters:remove(self)
						other.state = DriverState.idle
					end)
					--driver is immediately idle
					self.state = DriverState.idle
				end
			end
		end
	end
end

function MassDriverBuild.sense(self: any, sensor: any): number
	if sensor == LAccess.progress then
		return Mathf.clamp(f32(1 - self.reloadCounter))
	end
	return Building.sense(self, sensor)
end

function MassDriverBuild.draw(self: any)
	local block, x, y, rotation = self.block, self.x, self.y, self.rotationField
	Draw.rect(block.baseRegion, x, y)

	Draw.z(Layer.turret)

	local kick = f32(self.reloadCounter * block.knockback)
	local dx, dy = Angles.trnsx(f32(rotation + 180), kick), Angles.trnsy(f32(rotation + 180), kick)

	Drawf.shadow(block.region, x + dx - block.size // 2, y + dy - block.size // 2, rotation - 90)
	Draw.rect(block.region, x + dx, y + dy, rotation - 90)
end

function MassDriverBuild.drawConfigure(self: any)
	local x, y, size = self.x, self.y, self.block.size
	local sin = Mathf.absin(Time.time, 6, 1)

	Draw.color(Pal.accent)
	Lines.stroke(1)
	Drawf.circles(x, y, (self.tile:block().size / 2 + 1) * tilesize + sin - 2, Pal.accent)

	for _, shooter in self.waitingShooters do
		Drawf.circles(shooter.x, shooter.y, (self.tile:block().size / 2 + 1) * tilesize + sin - 2, Pal.place)
		Drawf.arrow(shooter.x, shooter.y, x, y, size * tilesize + sin, 4 + sin, Pal.place)
	end

	if self:linkValid() then
		local target = Vars.world:build(self.link)
		Drawf.circles(target.x, target.y, (target.block.size / 2 + 1) * tilesize + sin - 2, Pal.place)
		Drawf.arrow(x, y, target.x, target.y, size * tilesize + sin, 4 + sin)
	end

	Drawf.dashCircle(x, y, self.block.range, Pal.accent)
end

function MassDriverBuild.onConfigureBuildTapped(self: any, other: any): boolean
	if self == other then
		if self.link == -1 then
			self:deselect()
		end
		self:configure(-1)
		return false
	end

	if self.link == other:pos() then
		self:configure(-1)
		return false
	elseif other.block == self.block and other:dst(self.tile) <= self.block.range and other.team == self.team then
		self:configure(other:pos())
		return false
	end

	return true
end

function MassDriverBuild.acceptItem(self: any, _source: any, _item: any): boolean
	--mass drivers that output only cannot accept items
	return self.items:total() < self.block.itemCapacity and self:linkValid()
end

function MassDriverBuild.fire(self: any, target: any)
	local block, items, content = self.block, self.items, Vars.content
	--reset reload, use power.
	self.reloadCounter = 1

	local data = Pools.obtain(DriverBulletData, DriverBulletData.new)
	data.from = self
	data.to = target
	local totalUsed = 0
	for i = 0, content:items().size - 1 do
		local item = content:item(i)
		local maxTransfer = math.min(items:get(item), self.tile:block().itemCapacity - totalUsed)
		data.items[i + 1] = maxTransfer
		totalUsed += maxTransfer
		items:remove(item, maxTransfer)
	end

	local angle = self.tile:angleTo(target)
	local fromX = f32(self.x + Angles.trnsx(angle, block.translation))
	local fromY = f32(self.y + Angles.trnsy(angle, block.translation))

	block.bullet:create(
		self,
		self.team,
		fromX,
		fromY,
		angle,
		f32(totalUsed / 2),
		f32(block.bulletSpeed * self.timeScale),
		f32(block.bulletLifetime / self.timeScale),
		data
	)

	block.shootEffect:at(fromX, fromY, angle)

	block.smokeEffect:at(fromX, fromY, angle)

	Effect.shake(block.shake, block.shake, self)

	-- shootSound.at(...): sounds aren't ported, but its pitch is drawn from the game's random numbers.
	Mathf.range(f32(0.2))
end

function MassDriverBuild.handlePayload(self: any, bullet: any, data: any)
	local block, items, content = self.block, self.items, Vars.content
	local itemCapacity = block.itemCapacity
	local totalItems = items:total()

	--add all the items possible
	for i = 0, #data.items - 1 do
		local maxAdd = math.min(data.items[i + 1], itemCapacity * 2 - totalItems)
		items:add(content:item(i), maxAdd)
		data.items[i + 1] -= maxAdd
		totalItems += maxAdd

		if totalItems >= itemCapacity * 2 then
			break
		end
	end

	Effect.shake(block.shake, block.shake, self)
	block.receiveEffect:at(bullet)
	-- receiveSound.at(...): sounds aren't ported, but its pitch is drawn from the game's random numbers.
	Mathf.range(f32(0.2))

	self.reloadCounter = 1
	bullet:remove()
end

function MassDriverBuild.shooterValid(self: any, other: any): boolean
	return Building.instanceOf(other, MassDriverBuild)
		and other:isValid()
		and other.efficiency > 0
		and other.block == self.block
		and other.link == self:pos()
		and self:within(other, self.block.range)
end

function MassDriverBuild.linkValid(self: any): boolean
	if self.link == -1 then
		return false
	end
	local other = Vars.world:build(self.link)
	return Building.instanceOf(other, MassDriverBuild)
		and other.block == self.block
		and other.team == self.team
		and self:within(other, self.block.range)
end

function MassDriverBuild.config(self: any): any
	if self.tile == nil then
		return nil
	end
	return Point2.unpack(self.link):sub(self.tile.x, self.tile.y)
end

function MassDriverBuild.write(self: any, write: any)
	Building.write(self, write)
	write:i(self.link)
	write:f(self.rotationField)
	write:b(self.state.ordinal)
end

function MassDriverBuild.read(self: any, read: any, revision: number)
	Building.read(self, read, revision)
	self.link = read:i()
	self.rotationField = read:f()
	self.state = DriverState.all[read:b() + 1]
end

-- Whether x is a MassDriver: its class, or a superclass of its class, is MassDriver.
function MassDriver.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == MassDriver then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return MassDriver
