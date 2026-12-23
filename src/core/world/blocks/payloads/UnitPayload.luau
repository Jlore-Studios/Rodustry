--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/payloads/UnitPayload.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: partial: all but the warning's default icon.

-- A unit carried as a payload: the unit itself, out of the world, with this
-- payload's reads (its type, hit size, cost and build time) read off it.
--
-- The translation: showOverlay's two forms (a region, a drawable) are one
-- method, told apart as it runs: a drawable has getRegion, and upstream's
-- drawable form does nothing for a nil icon or on a headless server.
-- Payload's defaults it doesn't define are copied in below.
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - dump past its dead-type guard, until Units is there (bullets' lane).
--   - Drawing: draw and drawShadow past their dead-type guards. Icon regions
--     stay nil, as every block's do, so the overlay only ever sets its timer.
local Color = require("../../../arc/graphics/Color")
local Draw = require("../../../arc/graphics/g2d/Draw")
local Events = require("../../../arc/Events")
local EventType = require("../../../game/EventType")
local Interp = require("../../../arc/math/Interp")
local Layer = require("../../../graphics/Layer")
local Mathf = require("../../../arc/math/Mathf")
local Num = require("../../../java/Num")
local Payload = require("./Payload")
local Position = require("../../../arc/math/geom/Position")
local Time = require("../../../arc/util/Time")
local Tmp = require("../../../arc/util/Tmp")
local Vars = require("../../../Vars")
local World = require("../../../core/World")

local f32 = Num.f32

local UnitPayload = {}
UnitPayload.__index = UnitPayload

export type UnitPayload = any

UnitPayload.overlayDuration = 40

local function notPorted(what: string): never
	error(`UnitPayload: not yet ported ({what})`, 3)
end

-- Units is the bullets lane's, and not here yet.
local function units(): any
	return (require :: any)("../../../entities/Units")
end

function UnitPayload.new(unit: any): UnitPayload
	local self = setmetatable({}, UnitPayload)
	self.unit = unit
	self.overlayTime = 0
	self.overlayRegion = nil
	return self
end

-- Flashes a red overlay region: showOverlay(region) and showOverlay(drawable).
function UnitPayload.showOverlay(self: UnitPayload, icon: any)
	if type(icon) == "table" and icon.getRegion ~= nil then
		if Vars.headless then
			return
		end
		icon = icon:getRegion()
	elseif icon == nil then
		return
	end
	self.overlayRegion = icon
	self.overlayTime = 1
end

function UnitPayload.contentEquals(self: UnitPayload, other: any): boolean
	return UnitPayload.instanceOf(other) and other.unit.type == self.unit.type
end

function UnitPayload.update(self: UnitPayload, unitHolder: any?, buildingHolder: any?)
	self.unit.type:updatePayload(self.unit, unitHolder, buildingHolder)
end

function UnitPayload.content(self: UnitPayload): any
	return self.unit.type
end

function UnitPayload.requirements(self: UnitPayload): { any }
	return self.unit.type:getTotalRequirements()
end

function UnitPayload.buildTime(self: UnitPayload): number
	return self.unit.type:getBuildTime()
end

function UnitPayload.write(self: UnitPayload, write: any)
	write:b(Payload.payloadUnit)
	write:b(self.unit:classId())
	self.unit:write(write)
end

function UnitPayload.set(self: UnitPayload, x: number, y: number, rotation: number)
	self.unit:set(x, y)
	self.unit.rotation = rotation
end

function UnitPayload.x(self: UnitPayload): number
	return self.unit.x
end

function UnitPayload.y(self: UnitPayload): number
	return self.unit.y
end

function UnitPayload.rotation(self: UnitPayload): number
	return self.unit.rotation
end

function UnitPayload.size(self: UnitPayload): number
	return self.unit.hitSize
end

function UnitPayload.dump(self: UnitPayload): boolean
	local unit = self.unit
	--TODO should not happen
	if unit.type == nil then
		return true
	end

	local Units = units()
	if not Units.canCreate(unit.team, unit.type) then
		self.overlayTime = 1
		self.overlayRegion = nil
		return false
	end

	--check if unit can be dumped here
	local solid = unit:solidity()
	if solid ~= nil then
		Tmp.v1:trns(unit.rotation, 1)

		local tx, ty = World.toTile(f32(unit.x + Tmp.v1.x)), World.toTile(f32(unit.y + Tmp.v1.y))

		--cannot dump on solid blocks
		if solid(tx, ty) then
			return false
		end
	end

	--cannot dump when there's a lot of overlap going on
	if
		not unit.type.flying
		and Units.count(unit.x, unit.y, f32(unit:physicSize() * f32(1.05)), function(o: any): boolean
				return o:isGrounded() and o.type.allowLegStep == unit.type.allowLegStep
			end)
			> 0
	then
		return false
	end

	--no client dumping
	if Vars.net:client() then
		return true
	end

	--prevents stacking
	unit.vel:add(Mathf.range(f32(0.5)), Mathf.range(f32(0.5)))
	unit:add()
	unit:unloaded()
	Events.fire(EventType.UnitUnloadEvent.new(unit))
	Units.notifyUnitSpawn(unit)

	return true
end

function UnitPayload.drawShadow(self: UnitPayload, alpha: number)
	--TODO should not happen
	if self.unit.type == nil then
		return
	end

	self.unit.type:drawSoftShadow(self.unit, alpha)
end

function UnitPayload.draw(self: UnitPayload)
	--TODO should not happen
	local unit = self.unit
	if unit.type == nil then
		return
	end

	local e = unit.elevation
	unit.elevation = 0
	Draw.scl(1, 1)
	unit.type:draw(unit)
	unit.elevation = e

	--draw warning
	if self.overlayTime > 0 then
		local z = Draw.z()
		Draw.z(Layer.groundUnit + 1)
		local region = if self.overlayRegion == nil then notPorted("Icon") else self.overlayRegion
		Draw.color(Color.scarlet)
		Draw.alpha(f32(f32(0.8) * Interp.exp5Out(self.overlayTime)))

		local size = 8
		Draw.rect(region, unit.x, unit.y, size, size)

		Draw.reset()

		self.overlayTime = Num.max(f32(self.overlayTime - f32(Time.delta / self.overlayDuration)), 0)
		Draw.z(z)
	end
end

function UnitPayload.icon(self: UnitPayload): any
	return self.unit.type.fullIcon
end

-- Payload's defaults UnitPayload doesn't define.
UnitPayload.isDead = Payload.isDead
UnitPayload.fits = Payload.fits
UnitPayload.destroyed = Payload.destroyed
UnitPayload.getX = Payload.getX
UnitPayload.getY = Payload.getY
UnitPayload.remove = Payload.remove

-- Position's defaults: a Payload is one, at its x() and y().
UnitPayload.angleTo = Position.angleTo
UnitPayload.dst2 = Position.dst2
UnitPayload.dst = Position.dst
UnitPayload.within = Position.within

-- Whether x is a UnitPayload: its class, or a superclass of its class, is UnitPayload.
function UnitPayload.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == UnitPayload then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return UnitPayload
