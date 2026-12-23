--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/payloads/PayloadDeconstructor.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the field progress is progressField.

-- Takes a payload apart for its requirements, at deconstructSpeed, up to
-- maxPayloadSize across: the items it recovers pile up (itemBuffer lets a
-- payload too rich for the remaining space come in anyway) and are dumped
-- dumpRate at a time.
local Angles = require("../../../arc/math/Angles")
local Bar = require("../../../ui/Bar")
local BuildPayload = require("./BuildPayload")
local Color = require("../../../arc/graphics/Color")
local Core = require("../../../arc/Core")
local Draw = require("../../../arc/graphics/g2d/Draw")
local Drawf = require("../../../graphics/Drawf")
local Fx = require("../../../content/Fx")
local Icon = require("../../../gen/Icon")
local Interp = require("../../../arc/math/Interp")
local LAccess = require("../../../logic/LAccess")
local Layer = require("../../../graphics/Layer")
local Lines = require("../../../arc/graphics/g2d/Lines")
local Mathf = require("../../../arc/math/Mathf")
local Num = require("../../../java/Num")
local Pal = require("../../../graphics/Pal")
local Payload = require("./Payload")
local PayloadBlock = require("./PayloadBlock")
local Puddles = require("../../../entities/Puddles")
local Rules = require("../../../game/Rules")
local Strings = require("../../../arc/util/Strings")
local Time = require("../../../arc/util/Time")
local UnitPayload = require("./UnitPayload")
local Vars = require("../../../Vars")

local f32 = Num.f32

local PayloadDeconstructor = setmetatable({}, PayloadBlock)
PayloadDeconstructor.__index = PayloadDeconstructor

export type PayloadDeconstructor = any

function PayloadDeconstructor.construct(self: PayloadDeconstructor, name: string)
	PayloadBlock.construct(self, name)
	self.maxPayloadSize = 4
	self.deconstructSpeed = f32(2.5)
	self.dumpRate = 4
	-- Any payload with build requirements equalling or exceeding this value is accepted regardless.
	self.itemBuffer = 0

	self.outputsPayload = false
	self.acceptsPayload = true
	self.update = true
	self.rotate = false
	self.solid = true
	self.size = 5
	self.payloadSpeed = 1
	--make sure to display large units.
	self.clipSize = 120
	self.hasItems = true
	self.hasPower = true
	self.itemCapacity = 100
end

function PayloadDeconstructor.new(name: string): PayloadDeconstructor
	local self = setmetatable({}, PayloadDeconstructor)
	PayloadDeconstructor.construct(self, name)
	return self
end

function PayloadDeconstructor.icons(self: PayloadDeconstructor): { any }
	return { self.region, self.topRegion }
end

function PayloadDeconstructor.setBars(self: PayloadDeconstructor)
	PayloadBlock.setBars(self)

	self:addBar("progress", function(e: any): any
		return Bar.new(function(): string
			return Core.bundle:format("bar.progress", { Strings.autoFixed(f32(e.progressField * 100), 0) })
		end, function(): any
			return Pal.ammo
		end, function(): number
			return e.progressField
		end)
	end)
end

-- PayloadDeconstructorBuild: holds a payload on its way in, and then deconstructing, the one it is taking apart. accum
-- is what each of its requirements has yielded so far, short of a whole item. Its progress field shares Building's
-- progress() name, so it is progressField.
local PayloadBlockBuild = PayloadBlock.PayloadBlockBuild
local PayloadDeconstructorBuild = setmetatable({}, PayloadBlockBuild)
PayloadDeconstructorBuild.__index = PayloadDeconstructorBuild
PayloadDeconstructor.PayloadDeconstructorBuild = PayloadDeconstructorBuild
PayloadDeconstructor.buildClass = PayloadDeconstructorBuild

PayloadDeconstructorBuild.overlayDuration = 40

export type PayloadDeconstructorBuild = any

function PayloadDeconstructorBuild.construct(self: PayloadDeconstructorBuild, block: any)
	PayloadBlockBuild.construct(self, block)
	self.deconstructing = nil
	self.accum = nil
	self.progressField = 0
	self.time = 0
	self.speedScl = 0
	self.overlayTime = 0
end

function PayloadDeconstructorBuild.draw(self: PayloadDeconstructorBuild)
	local block = self.block
	Draw.rect(block.region, self.x, self.y)

	--draw input
	for i = 0, 3 do
		if self:blends(i) then
			Draw.rect(block.inRegion, self.x, self.y, i * 90 - 180)
		end
	end

	Draw.z(Layer.blockOver)
	self:drawPayload()
	local deconstructing = self.deconstructing
	if deconstructing ~= nil then
		deconstructing:set(f32(self.x + self.payVector.x), f32(self.y + self.payVector.y), self.payRotation)

		Draw.z(Layer.blockOver)
		deconstructing:drawShadow(1 - self.progressField)

		--TODO looks really bad
		Draw.draw(Layer.blockOver, function()
			Drawf.construct(
				self.x,
				self.y,
				deconstructing:icon(),
				Pal.remove,
				if BuildPayload.instanceOf(deconstructing) then 0 else self.payRotation - 90,
				1 - self.progressField,
				1 - self.progressField,
				self.time
			)
			Draw.color(Pal.remove)
			Draw.alpha(1)

			local tilesize = Vars.tilesize
			Lines.lineAngleCenter(
				self.x + Mathf.sin(self.time, 20, tilesize / 2 * block.size - 3),
				self.y,
				90,
				block.size * tilesize - 6
			)

			Draw.reset()
		end)
	end

	--draw warning
	if self.overlayTime > 0 and self.deconstructing == nil then
		local z = Draw.z()
		Draw.z(Layer.flyingUnitLow + 2)
		local region = Icon.warning:getRegion()
		Draw.color(Color.scarlet)
		Draw.alpha(f32(f32(0.8) * Interp.exp5Out(self.overlayTime)))

		local size = 8
		Draw.rect(region, self.x, self.y, size, size)

		Draw.reset()

		self.overlayTime = Num.max(f32(self.overlayTime - f32(Time.delta / self.overlayDuration)), 0)
		Draw.z(z)
	end

	Draw.rect(block.topRegion, self.x, self.y)
end

function PayloadDeconstructorBuild.acceptUnitPayload(self: PayloadDeconstructorBuild, unit: any): boolean
	return self.payload == nil
		and self.deconstructing == nil
		and unit.type.allowedInPayloads
		and not unit.spawnedByCore
		and #unit.type:getTotalRequirements() > 0
		and f32(unit.hitSize / Vars.tilesize) <= self.block.maxPayloadSize
end

function PayloadDeconstructorBuild.handlePayload(self: PayloadDeconstructorBuild, source: any, payload: any)
	PayloadBlockBuild.handlePayload(self, source, payload)
	self.accum = nil
end

-- What a payload's requirements are multiplied by: a block's cost or a unit's.
local function costMultiplier(self: PayloadDeconstructorBuild, payload: any): number
	local rules = Vars.state.rules
	return if BuildPayload.instanceOf(payload) then rules.buildCostMultiplier else Rules.unitCost(rules, self.team)
end

function PayloadDeconstructorBuild.acceptPayload(self: PayloadDeconstructorBuild, source: any, payload: any): boolean
	local isFull = false

	--source equalling this building means it comes from a unit payenter
	if source ~= self then
		for _, req in payload:requirements() do
			local realAmount = f32(req.amount * costMultiplier(self, payload))
			if f32(self.items:get(req.item) + realAmount) >= self.block.itemCapacity then
				isFull = true
			end

			--if the payload's requirements are too large within the buffer, receive anyway.
			if realAmount >= self.block.itemBuffer then
				isFull = false
				break
			end
		end

		if isFull and self.deconstructing == nil then
			self.overlayTime = 2.5
		end
	end

	return not isFull
		and self.deconstructing == nil
		and self.payload == nil
		and PayloadBlockBuild.acceptPayload(self, source, payload)
		and #payload:requirements() > 0
		and payload:fits(self.block.maxPayloadSize)
end

function PayloadDeconstructorBuild.updateTile(self: PayloadDeconstructorBuild)
	PayloadBlockBuild.updateTile(self)
	local block = self.block
	local items = self.items
	local itemCapacity = block.itemCapacity
	if items:total() > 0 then
		for _ = 1, block.dumpRate do
			self:dumpAccumulate()
		end
	end

	if self.deconstructing == nil then
		self.progressField = 0
	end

	self.payRotation = Angles.moveToward(self.payRotation, 90, f32(block.payloadRotateSpeed * self:edelta()))

	local deconstructing = self.deconstructing
	if deconstructing ~= nil then
		local reqs = deconstructing:requirements()
		if self.accum == nil or #reqs ~= #self.accum then
			self.accum = table.create(#reqs, 0)
		end
		local accum = self.accum

		--check if there is enough space to get the items for deconstruction
		local canProgress = true
		for _, req in reqs do
			if items:get(req.item) >= itemCapacity then
				canProgress = false
				break
			end
		end

		--move progress forward if possible
		if canProgress then
			local shift = f32(f32(self:edelta() * block.deconstructSpeed) / deconstructing:buildTime())
			local realShift = Num.min(shift, f32(1 - self.progressField))

			--if began deconstruction...
			if self.progressField == 0 and shift > 0 and BuildPayload.instanceOf(deconstructing) then
				local build = deconstructing.build
				--dump liquid on floor (does not respect block configuration with respect to dumping liquids on floor)
				if build.liquids ~= nil and build.liquids:currentAmount() > 0 then
					local liquids = build.liquids
					local perCell = f32(f32(liquids:currentAmount() / (block.size * block.size)) * 2)
					self.tile:getLinkedTiles(function(other: any)
						Puddles.deposit(other, liquids:current(), perCell)
					end)
				end
			end

			self.progressField = f32(self.progressField + shift)
			self.time = f32(self.time + self:edelta())

			for i, req in reqs do
				accum[i] = f32(accum[i] + f32(f32(req.amount * costMultiplier(self, deconstructing)) * realShift))
			end
		end

		self.speedScl = Mathf.lerpDelta(self.speedScl, if canProgress then 1 else 0, f32(0.1))

		--transfer items from accumulation buffer into block inventory when they reach integers
		for i, req in reqs do
			local taken = math.min(Num.toInt(accum[i]), itemCapacity - items:get(req.item))
			if taken > 0 then
				items:add(req.item, taken)
				accum[i] = f32(accum[i] - taken)
			end
		end

		--finish deconstruction, prepare for next payload.
		if self.progressField >= 1 then
			canProgress = true
			--check for rounding errors
			for i, req in reqs do
				if Mathf.equal(accum[i], 1, f32(0.0001)) then
					if items:total() < itemCapacity then
						items:add(req.item, 1)
						accum[i] = 0
					else
						canProgress = false
						break
					end
				end
			end

			if canProgress then
				Fx.breakBlock:at(self.x, self.y, f32(deconstructing:size() / Vars.tilesize))

				self.deconstructing = nil
				self.accum = nil
			end
		end
	elseif self:moveInPayload(false) and self.payload ~= nil then
		self.accum = table.create(#self.payload:requirements(), 0)
		self.deconstructing = self.payload
		self.payload = nil
		self.progressField = 0
	end
end

function PayloadDeconstructorBuild.senseContent(self: PayloadDeconstructorBuild, content: any): number
	local deconstructing = self.deconstructing
	if UnitPayload.instanceOf(deconstructing) then
		return if deconstructing.unit.type == content then 1 else 0
	end
	if BuildPayload.instanceOf(deconstructing) then
		return if deconstructing.build.block == content then 1 else 0
	end
	return PayloadBlockBuild.senseContent(self, content)
end

function PayloadDeconstructorBuild.sense(self: PayloadDeconstructorBuild, sensor: any): number
	if sensor == LAccess.progress then
		return self.progressField
	end
	return PayloadBlockBuild.sense(self, sensor)
end

function PayloadDeconstructorBuild.shouldConsume(self: PayloadDeconstructorBuild): boolean
	return self.deconstructing ~= nil and self.enabled
end

function PayloadDeconstructorBuild.write(self: PayloadDeconstructorBuild, write: any)
	PayloadBlockBuild.write(self, write)

	write:f(self.progressField)
	if self.accum ~= nil then
		write:s(#self.accum)
		for _, v in self.accum do
			write:f(v)
		end
	else
		write:s(0)
	end
	Payload.write(self.deconstructing, write)
end

function PayloadDeconstructorBuild.read(self: PayloadDeconstructorBuild, read: any, revision: number)
	PayloadBlockBuild.read(self, read, revision)

	self.progressField = read:f()
	local accums = read:s()
	if accums > 0 then
		self.accum = table.create(accums, 0)
		for i = 1, accums do
			self.accum[i] = read:f()
		end
	end
	self.deconstructing = Payload.read(read)
end

-- Whether x is a PayloadDeconstructor: its class, or a superclass of its class, is PayloadDeconstructor.
function PayloadDeconstructor.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == PayloadDeconstructor then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return PayloadDeconstructor
