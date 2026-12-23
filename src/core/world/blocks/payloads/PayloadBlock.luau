--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/payloads/PayloadBlock.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: partial: all but rendering; one method for each overloaded pair (updatePayload, dumpPayload).

-- The base of the payload blocks that hold one payload and slide it in and
-- out: how fast it moves and turns, and whether a neighbour feeds it
-- (blends, the alignment read every one of them shares).
--
-- Not yet ported, each path erroring so (port/status.json):
--   - Rendering: load, findFactoryRegion and drawPayload.
local Angles = require("../../../arc/math/Angles")
local Block = require("../../Block")
local BlockGroup = require("../../meta/BlockGroup")
local Building = require("../../../entities/Building")
local BuildPayload = require("./BuildPayload")
local Core = require("../../../arc/Core")
local Draw = require("../../../arc/graphics/g2d/Draw")
local Env = require("../../meta/Env")
local Geometry = require("../../../arc/math/geom/Geometry")
local Groups = require("../../../gen/Groups")
local Layer = require("../../../graphics/Layer")
local Mathf = require("../../../arc/math/Mathf")
local Num = require("../../../java/Num")
local Payload = require("./Payload")
local Tmp = require("../../../arc/util/Tmp")
local UnitPayload = require("./UnitPayload")
local Vars = require("../../../Vars")
local Vec2 = require("../../../arc/math/geom/Vec2")

local f32 = Num.f32
local idiv = Num.idiv
local imod = Num.imod

local PayloadBlock = setmetatable({}, Block)
PayloadBlock.__index = PayloadBlock

export type PayloadBlock = any

function PayloadBlock.construct(self: PayloadBlock, name: string)
	Block.construct(self, name)
	self.payloadSpeed = f32(0.7)
	self.payloadRotateSpeed = 3

	self.regionSuffix = ""
	self.topRegion = nil
	self.outRegion = nil
	self.inRegion = nil

	self.update = true
	self.sync = true
	self.group = BlockGroup.payloads
	self.acceptsUnitPayloads = true
	self.envEnabled = Num.int32(bit32.bor(self.envEnabled, Env.space, Env.underwater))
end

function PayloadBlock.new(name: string): PayloadBlock
	local self = setmetatable({}, PayloadBlock)
	PayloadBlock.construct(self, name)
	return self
end

function PayloadBlock.load(self: PayloadBlock)
	Block.load(self)

	self.topRegion = self:findFactoryRegion("-top")
	self.outRegion = self:findFactoryRegion("-out")
	self.inRegion = self:findFactoryRegion("-in")
end

function PayloadBlock.findFactoryRegion(self: PayloadBlock, suf: string): any
	local region = Core.atlas:find(self.name .. suf)

	local mod = self.minfo.mod
	if not region:found() and mod ~= nil then
		region = Core.atlas:find(`{mod.name}-factory{suf}-{self.size}{self.regionSuffix}`)
	end
	if not region:found() then
		region = Core.atlas:find(`factory{suf}-{self.size}{self.regionSuffix}`)
	end

	return region
end

-- Whether the building in the given direction feeds this one: it outputs
-- payloads, and lines up with this block, facing it if it rotates.
function PayloadBlock.blends(build: any, direction: number): boolean
	local size = build.block.size
	local trns = idiv(build.block.size, 2) + 1
	local accept = build:nearby(Geometry.d4(direction).x * trns, Geometry.d4(direction).y * trns)
	if accept == nil or not accept.block.outputsPayload then
		return false
	end

	--if size is the same, block must either be facing this one, or not be rotating
	if
		accept.block.size == size
		and imod(math.abs(accept:tileX() - build:tileX()), size) == 0 --check alignment
		and imod(math.abs(accept:tileY() - build:tileY()), size) == 0
		and (
			(
				accept.block.rotate
				and accept:tileX() + Geometry.d4(accept.rotation).x * size == build:tileX()
				and accept:tileY() + Geometry.d4(accept.rotation).y * size == build:tileY()
			)
			or not accept.block.rotate
			or not accept.block.outputFacing
		)
	then
		return true
	end

	--if the other block is smaller, check alignment
	if accept.block.size ~= size then
		--check orientation; make sure it's aligned properly with this block.
		local aligned
		if imod(accept.rotation, 2) == 0 then
			--check Y alignment
			aligned = math.abs(accept.y - build.y)
				<= math.abs(size * Vars.tilesize - accept.block.size * Vars.tilesize) / 2
		else
			--check X alignment
			aligned = math.abs(accept.x - build.x)
				<= math.abs(size * Vars.tilesize - accept.block.size * Vars.tilesize) / 2
		end
		--make sure it's facing this block
		return aligned and (not accept.block.rotate or accept:front() == build or not accept.block.outputFacing)
	end

	return false
end

-- Pushes units on the ground out from under a payload that is on its way out.
function PayloadBlock.pushOutput(payload: any, progress: number)
	local thresh = f32(0.55)
	if progress >= thresh then
		local legStep = UnitPayload.instanceOf(payload) and payload.unit.type.allowLegStep
		local size = payload:size()
		local radius = f32(size / 2)
		local x, y = payload:x(), payload:y()
		local scl = Mathf.clamp(f32(f32(f32(progress - thresh) / f32(1 - thresh)) * f32(1.1)))

		Groups.unit:intersect(f32(x - radius), f32(y - radius), size, size, function(u: any)
			local dst = u:dst(payload)
			local rs = f32(radius + f32(u.hitSize / 2))
			if u:isGrounded() and u.type.allowLegStep == legStep and dst < rs then
				u.vel:add(Tmp.v1:set(f32(u.x - x), f32(u.y - y)):setLength(Num.min(f32(rs - dst), 1)):scl(scl))
			end
		end)
	end
end

-- PayloadBlockBuild: the building every payload block's extends, holding one payload at payVector from its middle.
-- Java's type parameter (the payload's class) is only a cast, which Luau has no use for.
local PayloadBlockBuild = setmetatable({}, Building)
PayloadBlockBuild.__index = PayloadBlockBuild
PayloadBlock.PayloadBlockBuild = PayloadBlockBuild
PayloadBlock.buildClass = PayloadBlockBuild

export type PayloadBlockBuild = any

function PayloadBlockBuild.construct(self: PayloadBlockBuild, block: any)
	Building.construct(self, block)
	self.payload = nil
	--TODO redundant; already stored in payload?
	self.payVector = Vec2.new()
	self.payRotation = 0
	self.carried = false
end

function PayloadBlockBuild.acceptUnitPayload(_self: PayloadBlockBuild, _unit: any): boolean
	return false
end

function PayloadBlockBuild.canControlSelect(self: PayloadBlockBuild, unit: any): boolean
	if
		unit.spawnedByCore
		or not unit.type.allowedInPayloads
		or self.payload ~= nil
		or not self:acceptUnitPayload(unit)
	then
		return false
	end

	--ground units can be accepted when they are near solid blocks
	local block = self.block
	if unit:isGrounded() and not unit.type.allowLegStep and block.solid then
		return unit:within(self, f32(f32(block.size * Vars.tilesize * f32(0.7)) + f32(unit.hitSize / 2)))
	end
	local on = unit:tileOn()
	return on ~= nil and on.build == self
end

function PayloadBlockBuild.onControlSelect(self: PayloadBlockBuild, player: any)
	local x, y = player.x, player.y
	self:handleUnitPayload(player, function(p: any)
		self.payload = p
	end)
	local half = self.block.size * Vars.tilesize / 2
	self.payVector:set(x, y):sub(self):clamp(-half, -half, half, half)
	self.payRotation = player.rotation
end

function PayloadBlockBuild.acceptPayload(self: PayloadBlockBuild, _source: any, _payload: any): boolean
	return self.payload == nil
end

function PayloadBlockBuild.handlePayload(self: PayloadBlockBuild, source: any, payload: any)
	local size = self.block.size
	if UnitPayload.instanceOf(payload) then
		local unit = payload.unit
		local clampPos = f32(f32(size * Vars.tilesize * f32(0.7)) + f32(unit.hitSize / 2))
		self.payVector:set(unit.x, unit.y):sub(self):clamp(-clampPos, -clampPos, clampPos, clampPos)
	else
		local half = size * Vars.tilesize / 2
		self.payVector:set(source):sub(self):clamp(-half, -half, half, half)
	end

	self.payload = payload
	self.payRotation = payload:rotation()

	self:updatePayload()
end

function PayloadBlockBuild.getPayload(self: PayloadBlockBuild): any?
	return self.payload
end

function PayloadBlockBuild.pickedUp(self: PayloadBlockBuild)
	self.carried = true
end

function PayloadBlockBuild.drawTeamTop(self: PayloadBlockBuild)
	self.carried = false
end

function PayloadBlockBuild.takePayload(self: PayloadBlockBuild): any?
	local t = self.payload
	self.payload = nil
	return t
end

function PayloadBlockBuild.onRemoved(self: PayloadBlockBuild)
	Building.onRemoved(self)
	if self.payload ~= nil and not self.carried then
		self.payload:dump()
	end
end

function PayloadBlockBuild.updateTile(self: PayloadBlockBuild)
	if self.payload ~= nil then
		self.payload:update(nil, self)
		if self.payload:isDead() then
			self.payload = nil
		end
	end
end

function PayloadBlockBuild.onDestroyed(self: PayloadBlockBuild)
	if self.payload ~= nil then
		self.payload:destroyed()
	end
	Building.onDestroyed(self)
end

function PayloadBlockBuild.blends(self: PayloadBlockBuild, direction: number): boolean
	return PayloadBlock.blends(self, direction)
end

-- updatePayload(), which puts the payload where this building holds it, and Building's
-- updatePayload(unitHolder, buildingHolder), which updates this building while it is a payload itself: a holder says
-- which, since the caller always passes one.
function PayloadBlockBuild.updatePayload(self: PayloadBlockBuild, unitHolder: any?, buildingHolder: any?)
	if unitHolder ~= nil or buildingHolder ~= nil then
		Building.updatePayload(self, unitHolder, buildingHolder)
		return
	end
	if self.payload ~= nil then
		self.payload:set(f32(self.x + self.payVector.x), f32(self.y + self.payVector.y), self.payRotation)
	end
end

-- Moves the payload to the middle. rotate is true by default. Returns true if the payload is in position.
function PayloadBlockBuild.moveInPayload(self: PayloadBlockBuild, rotate: boolean?): boolean
	if self.payload == nil then
		return false
	end

	self:updatePayload()

	local block = self.block
	if rotate ~= false then
		self.payRotation = Angles.moveToward(
			self.payRotation,
			if block.rotate then self:rotdeg() else 90,
			f32(block.payloadRotateSpeed * self:delta())
		)
	end
	self.payVector:approach(Vec2.ZERO, f32(block.payloadSpeed * self:delta()))

	return self:hasArrived()
end

function PayloadBlockBuild.moveOutPayload(self: PayloadBlockBuild)
	if self.payload == nil then
		return
	end

	self:updatePayload()

	local block = self.block
	local half = block.size * Vars.tilesize / 2
	local dest = Tmp.v1:trns(self:rotdeg(), half)

	self.payRotation = Angles.moveToward(self.payRotation, self:rotdeg(), f32(block.payloadRotateSpeed * self:delta()))
	self.payVector:approach(dest, f32(block.payloadSpeed * self:delta()))

	local front = self:front()
	local canDump = front == nil or not front.tile:solid()
	local canMove = front ~= nil and (front.block.outputsPayload or front.block.acceptsPayload)

	if canDump and not canMove then
		PayloadBlock.pushOutput(self.payload, f32(1 - f32(self.payVector:dst(dest) / half)))
	end

	if self.payVector:within(dest, f32(0.001)) then
		self.payVector:clamp(-half, -half, half, half)

		if canMove then
			if self:movePayload(self.payload) then
				self.payload = nil
			end
		elseif canDump then
			self:dumpPayload()
		end
	end
end

-- dumpPayload(), which drops the held payload in front, and Building's dumpPayload(todump), which hands one to a
-- neighbour: told apart by the argument.
function PayloadBlockBuild.dumpPayload(self: PayloadBlockBuild, todump: any?): boolean
	if todump ~= nil then
		return Building.dumpPayload(self, todump)
	end

	--translate payload forward slightly
	local payload = self.payload
	local tx = Angles.trnsx(payload:rotation(), f32(0.1))
	local ty = Angles.trnsy(payload:rotation(), f32(0.1))
	payload:set(f32(payload:x() + tx), f32(payload:y() + ty), payload:rotation())

	if payload:dump() then
		self.payload = nil
	else
		payload:set(f32(payload:x() - tx), f32(payload:y() - ty), payload:rotation())
	end
	return false
end

function PayloadBlockBuild.hasArrived(self: PayloadBlockBuild): boolean
	return self.payVector:isZero(f32(0.01))
end

function PayloadBlockBuild.drawPayload(self: PayloadBlockBuild)
	if self.payload ~= nil then
		self:updatePayload()

		Draw.z(Layer.blockOver)
		self.payload:draw()
	end
end

function PayloadBlockBuild.senseContent(self: PayloadBlockBuild, content: any): number
	local payload = self.payload
	if UnitPayload.instanceOf(payload) and payload.unit.type == content then
		return 1
	end
	if BuildPayload.instanceOf(payload) and payload.build.block == content then
		return 1
	end
	return Building.senseContent(self, content)
end

function PayloadBlockBuild.write(self: PayloadBlockBuild, write: any)
	Building.write(self, write)

	write:f(self.payVector.x)
	write:f(self.payVector.y)
	write:f(self.payRotation)
	Payload.write(self.payload, write)
end

function PayloadBlockBuild.read(self: PayloadBlockBuild, read: any, revision: number)
	Building.read(self, read, revision)

	local x = read:f()
	self.payVector:set(x, read:f())
	self.payRotation = read:f()
	self.payload = Payload.read(read)
end

-- Whether x is a PayloadBlock: its class, or a superclass of its class, is PayloadBlock.
function PayloadBlock.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == PayloadBlock then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return PayloadBlock
