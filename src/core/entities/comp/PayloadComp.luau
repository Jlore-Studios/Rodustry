--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/comp/PayloadComp.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: partial: a payload dropped on a client asks no netClient.

-- A unit that carries units and buildings.
--
--   - canPickup and pickup take a unit or a building, and tell them apart as they run.
--   - Partial (port/status.json): what a client's netClient is told of a payload it drops is not yet ported.
local Build = require("../../world/Build")
local BuildPayload = require("../../world/blocks/payloads/BuildPayload")
local EntityGroup = require("../EntityGroup")
local EntityProcess = require("../EntityProcess")
local EventType = require("../../game/EventType")
local Events = require("../../arc/Events")
local Fx = require("../../content/Fx")
local HitboxComp = require("./HitboxComp")
local Mathf = require("../../arc/math/Mathf")
local Num = require("../../java/Num")
local PosComp = require("./PosComp")
local RotComp = require("./RotComp")
local Seq = require("../../arc/struct/Seq")
local Sounds = require("../../gen/Sounds")
local Tmp = require("../../arc/util/Tmp")
local UnitComp = require("./UnitComp")
local UnitPayload = require("../../world/blocks/payloads/UnitPayload")
local lazy = require("../../java/lazy")

local worldClass = lazy(function(): any
	return (require :: any)("../../core/World")
end)
local powerGraph = lazy(function(): any
	return (require :: any)("../../world/blocks/power/PowerGraph")
end)
local units = lazy(function(): any
	return (require :: any)("../Units")
end)

local f32 = Num.f32
-- Vars.tilesize
local tilesize = 8

local PayloadComp = {}

export type Fields = {
	payloads: Seq.Seq,
	payloadPower: any,
}

PayloadComp.fields = {}

PayloadComp.component = {
	name = "PayloadComp",
	depends = { PosComp, RotComp, HitboxComp, UnitComp } :: { any },
	fresh = {
		{
			name = "payloads",
			make = function(): any
				return Seq.new()
			end,
		},
	},
	nulls = { "payloadPower" },
}

local vars = lazy(function(): any
	return (require :: any)("../../Vars")
end)

local function toTile(coord: number): number
	return worldClass().toTile(coord)
end

-- clears the removed state of a client's unit so it can be synced
local function clearRemoved(unit: any)
	local Vars = vars()
	if Vars.net:client() then
		if Vars.netClient == nil then
			error("PayloadComp: not yet ported (Vars.netClient)", 2)
		end
		Vars.netClient:clearRemovedEntity(unit.id)
	end
end

function PayloadComp.update(entity: any)
	local payloads = entity.payloads
	if entity.payloadPower ~= nil then
		entity.payloadPower:clear()
	end

	--update power graph first, resolve everything
	for _, pay in payloads do
		if BuildPayload.instanceOf(pay) and pay.build.power ~= nil then
			if entity.payloadPower == nil then
				entity.payloadPower = powerGraph().new(false)
			end

			pay.build.power.graph = nil
			entity.payloadPower:add(pay.build)
		end
	end

	if entity.payloadPower ~= nil then
		entity.payloadPower:update()
	end

	for _, pay in payloads do
		pay:set(entity.x, entity.y, entity.rotation)
		pay:update(entity, nil)
	end
	--remove dead payloads after they explode
	payloads:removeAll(function(pay: any): boolean
		return pay:isDead()
	end)
end

function PayloadComp.remove(entity: any)
	for _, pay in entity.payloads do
		pay:remove()
	end
	entity.payloads:clear()
end

function PayloadComp.destroy(entity: any)
	if vars().state.rules.unitPayloadsExplode then
		entity.payloads:each(function(pay: any)
			pay:destroyed()
		end)
	end
end

function PayloadComp.payloadUsed(entity: any): number
	return entity.payloads:sumf(function(p: any): number
		return f32(p:size() * p:size())
	end)
end

function PayloadComp.canPickup(entity: any, other: any): boolean
	local type = entity.type
	local limit = f32(type.payloadCapacity + f32(0.001))
	if EntityProcess.is(other, "UnitComp") then
		return type.pickupUnits
			and f32(entity:payloadUsed() + f32(other.hitSize * other.hitSize)) <= limit
			and other.team == entity.team
			and other:isAI()
			and other.type.allowedInPayloads
	end
	local size = other.block.size
	return f32(entity:payloadUsed() + size * size * tilesize * tilesize) <= limit
		and other:canPickup()
		and other.team == entity.team
end

function PayloadComp.canPickupPayload(entity: any, pay: any): boolean
	local type = entity.type
	return f32(entity:payloadUsed() + f32(pay:size() * pay:size())) <= f32(type.payloadCapacity + f32(0.001))
		and (type.pickupUnits or not UnitPayload.instanceOf(pay))
end

function PayloadComp.hasPayload(entity: any): boolean
	return entity.payloads.size > 0
end

function PayloadComp.addPayload(entity: any, load: any)
	entity.payloads:add(load)
end

function PayloadComp.pickup(entity: any, other: any)
	if EntityProcess.is(other, "UnitComp") then
		if other:isAdded() then
			other.team:data():updateCount(other.type, 1)
		end

		other:remove()
		entity:addPayload(UnitPayload.new(other))
		Fx.unitPickup:at(other)
		clearRemoved(other)
		Sounds.payloadPickup:at(entity, Mathf.random(f32(0.9), f32(1.1)))
		Events.fire(EventType.PickupEvent.new(entity, other))
	else
		other:pickedUp()
		other.tile:remove()
		other:afterPickedUp()
		entity:addPayload(BuildPayload.new(other))
		Fx.unitPickup:at(other)
		Sounds.payloadPickup:at(entity)
		Events.fire((EventType.PickupEvent :: any).newBuilding(entity, other))
	end
end

function PayloadComp.dropLastPayload(entity: any): boolean
	if entity.payloads:isEmpty() then
		return false
	end

	local load = entity.payloads:peek()

	if entity:tryDropPayload(load) then
		entity.payloads:pop()
		return true
	end
	return false
end

-- Whether the building under the carrier takes the payload.
local function acceptor(entity: any, payload: any): any?
	local on = entity:tileOn()
	local build = if on ~= nil then on.build else nil
	if build ~= nil and build.team == entity.team and build:acceptPayload(build, payload) then
		return build
	end
	return nil
end

function PayloadComp.tryDropPayload(entity: any, payload: any): boolean
	if UnitPayload.instanceOf(payload) then
		clearRemoved(payload.unit)
	end

	--drop off payload on an acceptor if possible
	local build: any = acceptor(entity, payload)
	if build ~= nil then
		Fx.unitDrop:at(build)
		build:handlePayload(build, payload)
		entity:playPayloadDropSound(payload)
		return true
	end

	if BuildPayload.instanceOf(payload) then
		return entity:dropBlock(payload)
	elseif UnitPayload.instanceOf(payload) then
		return entity:dropUnit(payload)
	end
	return false
end

-- Whether a carried unit can stand at an offset (Tmp.v1's, which dropUnit sets) from the carrier.
local function canStand(entity: any, u: any): boolean
	if not u:canPass(toTile(f32(entity.x + Tmp.v1.x)), toTile(f32(entity.y + Tmp.v1.y))) then
		return false
	end
	local Units = units()
	return Units.count(entity.x, entity.y, u:physicSize(), function(o: any): boolean
		return o:isGrounded() and o.hitSize > 14
	end) <= 1
end

-- The tile a carried building's origin comes to.
local function buildSpot(entity: any, build: any): (number, number)
	local offset = build.block.offset
	return toTile(f32(entity.x - offset)), toTile(f32(entity.y - offset))
end

function PayloadComp.canDropPayload(entity: any): boolean
	if entity.payloads:isEmpty() then
		return false
	end

	local payload = entity.payloads:peek()

	if acceptor(entity, payload) ~= nil then
		return true
	end

	if BuildPayload.instanceOf(payload) then
		local build = payload.build
		local tx, ty = buildSpot(entity, build)
		return vars().world:tile(tx, ty) ~= nil
			and Build.validPlace(build.block, build.team, tx, ty, build.rotation, false)
	elseif UnitPayload.instanceOf(payload) then
		return canStand(entity, payload.unit)
	end
	return false
end

function PayloadComp.dropUnit(entity: any, payload: any): boolean
	local u = payload.unit

	--add random offset to prevent unit stacking
	Tmp.v1:rnd(Mathf.random(2))

	--can't drop ground units
	--allow stacking for small units for now - otherwise, unit transfer would get annoying
	if not canStand(entity, u) then
		return false
	end

	Fx.unitDrop:at(entity)

	--clients do not drop payloads
	if vars().net:client() then
		return true
	end

	u:set(f32(entity.x + Tmp.v1.x), f32(entity.y + Tmp.v1.y))
	u.rotation = entity.rotation
	--reset the ID to a new value to make sure it's synced
	u.id = EntityGroup.nextId()
	--decrement count to prevent double increment
	if not u:isAdded() then
		u.team:data():updateCount(u.type, -1)
	end
	u:add()
	u:unloaded()
	Events.fire(EventType.PayloadDropEvent.new(entity, u))
	entity:playPayloadDropSound(payload)

	return true
end

-- @return whether the tile has been successfully placed.
function PayloadComp.dropBlock(entity: any, payload: any): boolean
	local build = payload.build
	local tx, ty = buildSpot(entity, build)
	local on = vars().world:tile(tx, ty)
	if on ~= nil and Build.validPlace(build.block, build.team, tx, ty, build.rotation, false) then
		payload:place(on, build.rotation)
		Events.fire((EventType.PayloadDropEvent :: any).newBuilding(entity, build))

		local controller = entity:getControllerName()
		if controller ~= nil then
			payload.build.lastAccessed = controller
		end

		Fx.unitDrop:at(build)
		on:block().placeEffect:at(on:drawx(), on:drawy(), on:block().size)
		on:block().placeSound:at(build)
		return true
	end

	return false
end

function PayloadComp.playPayloadDropSound(entity: any, payload: any)
	local size = payload:size()
	local dropSound = if size <= 12
		then Sounds.payloadDrop1
		elseif size <= 20 then Sounds.payloadDrop2
		else Sounds.payloadDrop3
	dropSound:at(entity, Mathf.random(f32(0.9), f32(1.1)))
end

function PayloadComp.contentInfo(entity: any, table_: any, itemSize: number, width: number)
	table_:clear()
	table_:top():left()

	local pad = 0
	local items = entity.payloads.size
	if f32(f32(itemSize * items) + f32(pad * items)) > width then
		pad = f32(f32(width - f32(itemSize * items)) / items)
	end

	for _, p in entity.payloads do
		table_:image(p:icon()):size(itemSize):padRight(pad)
	end
end

return PayloadComp
