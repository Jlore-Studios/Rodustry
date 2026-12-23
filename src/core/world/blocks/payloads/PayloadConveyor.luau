--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/payloads/PayloadConveyor.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: partial: all but rendering; the field progress is progressField.

-- A 3x3 belt that carries one payload a step at a time (moveTime ticks a
-- step, eased by interp), up to payloadLimit across, shoving the units that
-- stand on it (pushUnits, against moveForce).
--
-- Its moveTime, moveForce, payloadLimit, pushUnits, interp, topRegion and
-- edgeRegion hide Block's fields of the same names in Java; here the one
-- table simply takes these values, as it does for every hiding block.
--
-- Not yet ported, each path erroring so (port/status.json):
--   - Rendering: icons, drawPlace, drawBottom, draw, payloadDraw and clipRegion.
--   - NetServer.syncBuilding, which hurries a dropped payload's building to the clients, is left out: src/net's
--     snapshots carry it.
local Block = require("../../Block")
local BlockGroup = require("../../meta/BlockGroup")
local Building = require("../../../entities/Building")
local BuildPayload = require("./BuildPayload")
local Core = require("../../../arc/Core")
local Draw = require("../../../arc/graphics/g2d/Draw")
local Drawf = require("../../../graphics/Drawf")
local Env = require("../../meta/Env")
local Geometry = require("../../../arc/math/geom/Geometry")
local Interp = require("../../../arc/math/Interp")
local Intersector = require("../../../arc/math/geom/Intersector")
local Layer = require("../../../graphics/Layer")
local Mathf = require("../../../arc/math/Mathf")
local Num = require("../../../java/Num")
local Payload = require("./Payload")
local PayloadBlock = require("./PayloadBlock")
local Stat = require("../../meta/Stat")
local StatUnit = require("../../meta/StatUnit")
local StatValues = require("../../meta/StatValues")
local TargetPriority = require("../../../entities/TargetPriority")
local Time = require("../../../arc/util/Time")
local Tmp = require("../../../arc/util/Tmp")
local UnitPayload = require("./UnitPayload")
local Vars = require("../../../Vars")

local f32, idiv, imod = Num.f32, Num.idiv, Num.imod

local PayloadConveyor = setmetatable({}, Block)
PayloadConveyor.__index = PayloadConveyor

export type PayloadConveyor = any

function PayloadConveyor.construct(self: PayloadConveyor, name: string)
	Block.construct(self, name)
	self.moveTime = 45
	self.moveForce = 201
	self.topRegion = nil
	self.edgeRegion = nil
	self.interp = Interp.pow5
	self.payloadLimit = 3
	self.pushUnits = true

	self.group = BlockGroup.payloads
	self.size = 3
	self.rotate = true
	self.update = true
	self.outputsPayload = true
	self.acceptsUnitPayloads = true
	self.priority = TargetPriority.transport
	self.envEnabled = Num.int32(bit32.bor(self.envEnabled, Env.space, Env.underwater))
	self.sync = true
	self.underBullets = true
end

function PayloadConveyor.new(name: string): PayloadConveyor
	local self = setmetatable({}, PayloadConveyor)
	PayloadConveyor.construct(self, name)
	return self
end

function PayloadConveyor.icons(self: PayloadConveyor): { any }
	return { Core.atlas:find(self.name .. "-icon") }
end

function PayloadConveyor.drawPlace(self: PayloadConveyor, x: number, y: number, rotation: number, valid: boolean)
	Block.drawPlace(self, x, y, rotation, valid)

	local ntrns = self.size

	for i = 0, 3 do
		local tile = Vars.world:tile(x + Geometry.d4x(i) * ntrns, y + Geometry.d4y(i) * ntrns)
		if
			tile ~= nil
			and tile.build ~= nil
			and tile:isCenter()
			and tile.build.block.outputsPayload
			and tile.build.block.size == self.size
			and (i == rotation or tile:block().rotate and i == (tile.build.rotation + 2) % 4)
		then
			Drawf.selected(tile.x, tile.y, tile:block(), tile.build.team.color)
		end
	end
end

function PayloadConveyor.setStats(self: PayloadConveyor)
	Block.setStats(self)

	self.stats:add(Stat.payloadCapacity, StatValues.squared(self.payloadLimit, StatUnit.blocksSquared))
end

function PayloadConveyor.init(self: PayloadConveyor)
	Block.init(self)

	--increase clip size for oversize loads
	self.clipSize = Num.max(self.clipSize, f32(self.size * Vars.tilesize * f32(2.1)))
end

-- PayloadConveyorBuild: the belt. A step is moveTime ticks of the shared clock, so every belt steps together, and a
-- payload moves on at the step after the one it arrived in. Its progress field shares Building's progress() name, so
-- it is progressField.
local PayloadConveyorBuild = setmetatable({}, Building)
PayloadConveyorBuild.__index = PayloadConveyorBuild
PayloadConveyor.PayloadConveyorBuild = PayloadConveyorBuild
PayloadConveyor.buildClass = PayloadConveyorBuild

export type PayloadConveyorBuild = any

function PayloadConveyorBuild.construct(self: PayloadConveyorBuild, block: any)
	Building.construct(self, block)
	self.item = nil
	self.progressField = 0
	self.itemRotation = 0
	self.animation = 0
	self.curInterp = 0
	self.lastInterp = 0
	self.next = nil
	self.blocked = false
	self.step = -1
	self.stepAccepted = -1
end

function PayloadConveyorBuild.canControlSelect(self: PayloadConveyorBuild, unit: any): boolean
	if
		self.item ~= nil
		or not unit.type.allowedInPayloads
		or unit.spawnedByCore
		or f32(unit.hitSize / Vars.tilesize) > self.block.payloadLimit
	then
		return false
	end
	local on = unit:tileOn()
	return on ~= nil and on.build == self
end

function PayloadConveyorBuild.onControlSelect(self: PayloadConveyorBuild, player: any)
	self:handleUnitPayload(player, function(p: any)
		self.item = p
	end)
end

function PayloadConveyorBuild.takePayload(self: PayloadConveyorBuild): any?
	local t = self.item
	self.item = nil
	return t
end

function PayloadConveyorBuild.onProximityUpdate(self: PayloadConveyorBuild)
	Building.onProximityUpdate(self)

	local size = self.block.size
	local d4 = Geometry.d4(self.rotation)
	local accept = self:nearby(d4.x * (idiv(size, 2) + 1), d4.y * (idiv(size, 2) + 1))
	--next block must be aligned and of the same size
	local aligned = false
	if accept ~= nil then
		local other = accept.block.size
		if other == size then
			--same size
			aligned = self:tileX() + d4.x * size == accept:tileX() and self:tileY() + d4.y * size == accept:tileY()
		elseif other > size then
			--differing sizes
			local margin = (other - size) * Vars.tilesize / 2
			--check orientation: Y alignment, or X alignment
			aligned = if imod(self.rotation, 2) == 0
				then math.abs(f32(accept.y - self.y)) <= margin
				else math.abs(f32(accept.x - self.x)) <= margin
		end
	end
	if aligned then
		self.next = accept
	else
		self.next = nil
	end
	self:checkBlocked()
end

function PayloadConveyorBuild.checkBlocked(self: PayloadConveyorBuild)
	local ntrns = 1 + idiv(self.block.size, 2)
	local d4 = Geometry.d4(self.rotation)
	local nextTile = self.tile:nearby(d4.x * ntrns, d4.y * ntrns)
	self.blocked = (
		nextTile ~= nil
		and nextTile:solid()
		and not (nextTile:block().outputsPayload or nextTile:block().acceptsPayload)
	) or (self.next ~= nil and self.next:payloadCheck(self.rotation))
end

function PayloadConveyorBuild.getPayload(self: PayloadConveyorBuild): any?
	return self.item
end

function PayloadConveyorBuild.updateTile(self: PayloadConveyorBuild)
	if self.item ~= nil then
		self.item:update(nil, self)
		if self.item:isDead() then
			self.item = nil
		end
	end

	local moveTime = self.block.moveTime
	if self.enabled then
		self.lastInterp = self.curInterp
		self.curInterp = self:fract()
		--rollover skip
		if self.lastInterp > self.curInterp then
			self.lastInterp = 0
		end
		self.progressField = math.fmod(self:time(), moveTime)
	end

	self:updatePayload()

	if not self.enabled then
		return
	end

	if self.item ~= nil and self.next == nil then
		PayloadBlock.pushOutput(self.item, f32(self.progressField / moveTime))
	end

	--TODO nondeterministic input priority
	local curStep = self:curStep()
	if curStep > self.step then
		local valid = self.step ~= -1
		self.step = curStep
		local had = self.item ~= nil

		if valid and self.stepAccepted ~= curStep and self.item ~= nil then
			self:checkBlocked()
			if self.next ~= nil then
				--trigger update forward
				self.next:updateTile()

				--TODO add self to queue of next conveyor, then check if this conveyor was selected next frame - selection happens deterministically
				if self.next ~= nil and self.next:acceptPayload(self, self.item) then
					--move forward.
					self.next:handlePayload(self, self.item)
					self.item = nil
					self:moved()
				end
			elseif not self.blocked then
				--dump item forward
				if self.item:dump() then
					self.item = nil
					self:moved()
					-- NetServer.syncBuilding(this) sends the building to the clients: src/net's snapshots do that.
				end
			end
		end

		if had and self.item ~= nil then
			self:moveFailed()
		end
	end
end

function PayloadConveyorBuild.moveFailed(_self: PayloadConveyorBuild) end

function PayloadConveyorBuild.moved(_self: PayloadConveyorBuild) end

function PayloadConveyorBuild.drawBottom(self: PayloadConveyorBuild)
	Building.draw(self)
end

function PayloadConveyorBuild.onDestroyed(self: PayloadConveyorBuild)
	if self.item ~= nil then
		self.item:destroyed()
	end
	Building.onDestroyed(self)
end

function PayloadConveyorBuild.draw(self: PayloadConveyorBuild)
	Building.draw(self)

	local block, tile = self.block, self.tile
	local fract = self:fract()
	local dst = f32(0.8)

	local glow = Num.max(f32(f32(dst - f32(math.abs(f32(fract - 0.5)) * 2)) / dst), 0)
	Draw.mixcol(self.team.color, glow)

	local s = Vars.tilesize * block.size
	local trnext, trprev, rot = s * fract, s * (fract - 1), self:rotdeg()

	--next
	local clipped = self:clipRegion(tile:getHitbox(Tmp.r1), tile:getHitbox(Tmp.r2):move(trnext, 0), block.topRegion)
	local widthNext = (s - clipped.width * clipped:scl()) * 0.5
	local heightNext = (s - clipped.height * clipped:scl()) * 0.5
	Tmp.v1:set(widthNext, heightNext):rotate(rot)
	Draw.rect(clipped, self.x + Tmp.v1.x, self.y + Tmp.v1.y, rot)

	--prev
	clipped = self:clipRegion(tile:getHitbox(Tmp.r1), tile:getHitbox(Tmp.r2):move(trprev, 0), block.topRegion)
	local widthPrev = (clipped.width * clipped:scl() - s) * 0.5
	local heightPrev = (clipped.height * clipped:scl() - s) * 0.5
	Tmp.v1:set(widthPrev, heightPrev):rotate(rot)
	Draw.rect(clipped, self.x + Tmp.v1.x, self.y + Tmp.v1.y, rot)

	for i = 0, 3 do
		if self:blends(i) and i ~= self.rotation then
			Draw.alpha(f32(1 - Interp.pow5In(fract)))
			--prev from back
			Tmp.v1:set(widthPrev, heightPrev):rotate(i * 90 + 180)
			Draw.rect(clipped, self.x + Tmp.v1.x, self.y + Tmp.v1.y, i * 90 + 180)
		end
	end

	Draw.reset()

	for i = 0, 3 do
		if not self:blends(i) then
			Draw.rect(block.edgeRegion, self.x, self.y, i * 90)
		end
	end

	Draw.z(Layer.blockOver)

	if self.item ~= nil then
		self.item:draw()
	end
end

function PayloadConveyorBuild.payloadDraw(self: PayloadConveyorBuild)
	Draw.rect(self.block.fullIcon, self.x, self.y)
end

function PayloadConveyorBuild.time(_self: PayloadConveyorBuild): number
	return Time.time
end

function PayloadConveyorBuild.unitOn(self: PayloadConveyorBuild, unit: any)
	local block = self.block
	if not block.pushUnits or not self.enabled or self.lastInterp == 0 then
		return
	end

	--calculate derivative of units moved last frame
	local delta = f32(f32(f32(self.curInterp - self.lastInterp) * block.size) * Vars.tilesize)
	Tmp.v1:trns(self:rotdeg(), f32(delta * block.moveForce)):scl(f32(1 / Num.max(unit:mass(), 201)))
	unit:move(Tmp.v1.x, Tmp.v1.y)
end

function PayloadConveyorBuild.acceptPayload(self: PayloadConveyorBuild, source: any, payload: any): boolean
	return self.item == nil
		and payload:fits(self.block.payloadLimit)
		and (source == self or (self.enabled and self.progressField <= 5))
end

function PayloadConveyorBuild.handlePayload(self: PayloadConveyorBuild, source: any, payload: any)
	self.item = payload
	self.stepAccepted = self:curStep()
	self.itemRotation = if source == self then self:rotdeg() else source:angleTo(self)
	self.animation = 0

	self:updatePayload()
end

function PayloadConveyorBuild.senseContent(self: PayloadConveyorBuild, content: any): number
	local item = self.item
	if UnitPayload.instanceOf(item) and item.unit.type == content then
		return 1
	end
	if BuildPayload.instanceOf(item) and item.build.block == content then
		return 1
	end
	return Building.senseContent(self, content)
end

function PayloadConveyorBuild.onRemoved(self: PayloadConveyorBuild)
	Building.onRemoved(self)
	if self.item ~= nil then
		self.item:dump()
	end
end

function PayloadConveyorBuild.write(self: PayloadConveyorBuild, write: any)
	Building.write(self, write)

	write:f(self.progressField)
	write:f(self.itemRotation)
	Payload.write(self.item, write)
end

function PayloadConveyorBuild.read(self: PayloadConveyorBuild, read: any, revision: number)
	Building.read(self, read, revision)

	--for derelicts
	self.progressField = read:f()
	self.itemRotation = read:f()
	self.item = Payload.read(read)
end

-- updatePayload(), and Building's updatePayload(unitHolder, buildingHolder) when a holder is given (PayloadBlockBuild's
-- says why).
function PayloadConveyorBuild.updatePayload(self: PayloadConveyorBuild, unitHolder: any?, buildingHolder: any?)
	if unitHolder ~= nil or buildingHolder ~= nil then
		Building.updatePayload(self, unitHolder, buildingHolder)
		return
	end
	if self.item ~= nil then
		if self.animation > self:fract() then
			self.animation = Mathf.lerp(self.animation, f32(0.8), f32(0.15))
		end

		self.animation = Num.max(self.animation, self:fract())

		local fract = self.animation
		local rot = Mathf.slerp(self.itemRotation, self:rotdeg(), fract)

		local size = self.block.size
		if fract < 0.5 then
			Tmp.v1:trns(f32(self.itemRotation + 180), f32(f32(f32(0.5 - fract) * Vars.tilesize) * size))
		else
			Tmp.v1:trns(self:rotdeg(), f32(f32(f32(fract - 0.5) * Vars.tilesize) * size))
		end

		local vx, vy = Tmp.v1.x, Tmp.v1.y

		self.item:set(f32(self.x + vx), f32(self.y + vy), rot)
	end
end

function PayloadConveyorBuild.blends(self: PayloadConveyorBuild, direction: number): boolean
	if direction == self.rotation then
		return not self.blocked or self.next ~= nil
	end
	return PayloadBlock.blends(self, direction)
end

function PayloadConveyorBuild.clipRegion(_self: PayloadConveyorBuild, bounds: any, sprite: any, region: any): any
	local over = Tmp.r3

	local overlaps = Intersector.intersectRectangles(bounds, sprite, over)

	local out = Tmp.tr1
	out:set(region.texture)
	out.scale = region.scale

	if overlaps then
		local w = f32(region.u2 - region.u)
		local h = f32(region.v2 - region.v)
		local x, y = region.u, region.v
		local newX = f32(f32(f32(f32(over.x - sprite.x) / sprite.width) * w) + x)
		local newY = f32(f32(f32(f32(over.y - sprite.y) / sprite.height) * h) + y)
		local newW = f32(f32(over.width / sprite.width) * w)
		local newH = f32(f32(over.height / sprite.height) * h)

		out:set(newX, newY, f32(newX + newW), f32(newY + newH))
	else
		out:set(0, 0, 0, 0)
	end

	return out
end

function PayloadConveyorBuild.curStep(self: PayloadConveyorBuild): number
	return Num.toInt(f32(self:time() / self.block.moveTime))
end

function PayloadConveyorBuild.fract(self: PayloadConveyorBuild): number
	return self.block.interp(f32(self.progressField / self.block.moveTime))
end

-- Whether x is a PayloadConveyor: its class, or a superclass of its class, is PayloadConveyor.
function PayloadConveyor.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == PayloadConveyor then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return PayloadConveyor
