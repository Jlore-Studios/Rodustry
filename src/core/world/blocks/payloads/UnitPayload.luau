--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/payloads/UnitPayload.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: partial: the payload reads, its save bytes and the overlay flag; no dump or drawing.

-- A unit carried as a payload: the unit itself, out of the world, with this
-- payload's reads (its type, hit size, cost and build time) read off it.
--
-- The translation: showOverlay's two forms (a region, a drawable) are one
-- method, told apart as it runs: a drawable has getRegion, and upstream's
-- drawable form does nothing for a nil icon or on a headless server.
-- Payload's defaults it doesn't define are copied in below.
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - dump past its dead-type guard: Units, the world and the net client it
--     asks come with the units (M9).
--   - Drawing: draw and drawShadow past their dead-type guards. Icon regions
--     stay nil, as every block's do, so the overlay only ever sets its timer.
local Payload = require("./Payload")
local Position = require("../../../arc/math/geom/Position")
local Vars = require("../../../Vars")

local UnitPayload = {}
UnitPayload.__index = UnitPayload

export type UnitPayload = any

UnitPayload.overlayDuration = 40

local function notPorted(what: string): never
	error(`UnitPayload: not yet ported ({what})`, 3)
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
	--TODO should not happen
	if self.unit.type == nil then
		return true
	end

	return notPorted("Units")
end

function UnitPayload.drawShadow(self: UnitPayload, _alpha: number)
	--TODO should not happen
	if self.unit.type == nil then
		return
	end

	notPorted("rendering")
end

function UnitPayload.draw(self: UnitPayload)
	--TODO should not happen
	if self.unit.type == nil then
		return
	end

	notPorted("rendering")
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
