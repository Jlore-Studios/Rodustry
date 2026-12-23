--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/comp/SegmentComp.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the comp as a mixin.

-- One link of a chain of units: the head moves by itself, and each segment follows its parent.
local Angles = require("../../arc/math/Angles")
local EntityProcess = require("../EntityProcess")
local Groups = require("../../gen/Groups")
local HitboxComp = require("./HitboxComp")
local Mathf = require("../../arc/math/Mathf")
local Num = require("../../java/Num")
local PhysicsProcess = require("../../async/PhysicsProcess")
local PosComp = require("./PosComp")
local RotComp = require("./RotComp")
local Time = require("../../arc/util/Time")
local Tmp = require("../../arc/util/Tmp")
local UnitComp = require("./UnitComp")
local lazy = require("../../java/lazy")

local commandAI = lazy(function(): any
	return (require :: any)("../../ai/types/CommandAI")
end)

local f32 = Num.f32

local SegmentComp = {}

export type Fields = {
	parentSegment: any,
	childSegment: any,
	headSegment: any,
	segmentIndex: number,
	parentId: number,
}

SegmentComp.fields = {
	segmentIndex = 0,
	parentId = 0,
}

SegmentComp.component = {
	name = "SegmentComp",
	depends = { PosComp, RotComp, HitboxComp, UnitComp } :: { any },
	nulls = { "parentSegment", "childSegment", "headSegment" },
	replace = {
		ignoreSolids = true,
		playerControllable = true,
		shouldUpdateController = true,
		moving = true,
		collisionLayer = true,
		isCommandable = true,
	},
}

function SegmentComp.isHead(entity: any): boolean
	return entity.parentSegment == nil
end

function SegmentComp.addChild(entity: any, other: any)
	if other == entity then
		return
	end

	if entity.childSegment ~= nil then
		entity.childSegment.parentSegment = nil
	end

	if EntityProcess.is(other, "SegmentComp") then
		if other.parentSegment ~= nil then
			other.parentSegment.childSegment = nil
		end

		entity.childSegment = other
		other.parentSegment = entity
	end
end

function SegmentComp.ignoreSolids(entity: any): boolean
	return entity:isFlying() or entity.parentSegment ~= nil
end

--TODO make it phase through things.

function SegmentComp.update(entity: any)
	if entity.childSegment ~= nil and not entity.childSegment:isValid() then
		entity.childSegment = nil
	end

	if entity.parentSegment ~= nil and not entity.parentSegment:isValid() then
		entity.parentSegment = nil
	end

	if entity.parentSegment == nil then
		entity.segmentIndex = 0

		if entity.childSegment ~= nil then
			entity.headSegment = entity
			entity.childSegment:updateSegment(entity, entity, 1)
		end
	end
end

function SegmentComp.playerControllable(entity: any): boolean
	return entity.type.playerControllable and entity:isHead()
end

function SegmentComp.shouldUpdateController(entity: any): boolean
	return entity:isHead()
end

function SegmentComp.moving(entity: any): boolean
	if entity:isHead() then
		return not entity.vel:isZero(f32(0.01))
	else
		return f32(entity:deltaLen() / Time.delta) >= f32(0.01)
	end
end

function SegmentComp.collisionLayer(entity: any): number
	if entity.parentSegment ~= nil then
		return -1
	end
	local type = entity.type
	if type.allowLegStep and type.legPhysicsLayer then
		return PhysicsProcess.layerLegs
	end
	return if entity:isGrounded() then PhysicsProcess.layerGround else PhysicsProcess.layerFlying
end

function SegmentComp.isCommandable(entity: any): boolean
	local CommandAI = commandAI()
	return entity.parentSegment == nil and CommandAI.instanceOf(entity.controller)
end

function SegmentComp.afterSync(entity: any)
	entity:checkParent()
end

function SegmentComp.afterReadAll(entity: any)
	entity:checkParent()
end

function SegmentComp.beforeWrite(entity: any)
	entity.parentId = if entity.parentSegment == nil then -1 else entity.parentSegment.id
end

function SegmentComp.checkParent(entity: any)
	if entity.parentId ~= -1 then
		local parent = Groups.unit:getByID(entity.parentId)
		if parent ~= nil and EntityProcess.is(parent, "SegmentComp") then
			entity.parentSegment = parent
			parent.childSegment = entity
			return
		end
		entity.parentId = -1
	end
	--TODO should this unassign the parent's child too?
	entity.parentSegment = nil
end

function SegmentComp.updateSegment(entity: any, head: any, parent: any, index: number)
	local type = entity.type
	entity.rotation = Angles.clampRange(entity.rotation, parent.rotation, type.segmentRotationRange)
	entity.segmentIndex = index
	entity.headSegment = head

	local headDelta = head:deltaLen()

	--TODO should depend on the head's speed.
	if headDelta > f32(0.001) then
		local pace = Mathf.clamp(f32(f32(headDelta / type.speed) / Time.delta))
		entity.rotation = Mathf.slerpDelta(entity.rotation, parent.rotation, f32(type.baseRotateSpeed * pace))
	end

	local moveVec = Tmp.v1:trns(f32(entity.rotation + 180), type.segmentSpacing):add(parent):sub(entity.x, entity.y)
	local prefSpeed = f32(f32(type.speed * Time.delta) * 9999)
	entity:move(moveVec:limit(prefSpeed)) --TODO other segments are left behind

	if entity.childSegment ~= nil then
		entity.childSegment:updateSegment(head, entity, index + 1)
	end
end

return SegmentComp
