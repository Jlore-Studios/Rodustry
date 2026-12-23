--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/comp/ChildComp.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the comp as a mixin; floats rounded per step.

-- An entity that follows its parent: at the offset it had when it was added, turning with it when rotWithParent is
-- set. A parent that is Rotc turns by its rotation, and one that is a RotBlock (a building that turns freely) by its
-- buildRotation(); Java tests for the two interfaces, and here a component's name and the method tell them.
local Angles = require("../../arc/math/Angles")
local Num = require("../../java/Num")
local PosComp = require("./PosComp")
local RotComp = require("./RotComp")

local f32 = Num.f32

local ChildComp = {}

export type Fields = {
	parent: any?,
	rotWithParent: boolean,
	offsetX: number,
	offsetY: number,
	offsetPos: number,
	offsetRot: number,
}

ChildComp.fields = {
	rotWithParent = false,
	offsetX = 0,
	offsetY = 0,
	offsetPos = 0,
	offsetRot = 0,
}

ChildComp.component = {
	name = "ChildComp",
	depends = { PosComp, RotComp } :: { any },
	nulls = { "parent" },
}

-- The parent's rotation, or nil when it has none.
local function rotationOf(parent: any): number?
	if parent.components ~= nil and parent.components.RotComp then
		return parent.rotation
	elseif type(parent.buildRotation) == "function" then
		return parent:buildRotation()
	end
	return nil
end

function ChildComp.add(entity: any)
	local parent = entity.parent
	if parent ~= nil then
		entity.offsetX = f32(entity.x - parent:getX())
		entity.offsetY = f32(entity.y - parent:getY())
		if entity.rotWithParent then
			local rotation = rotationOf(parent)
			if rotation ~= nil then
				entity.offsetPos = -rotation
				entity.offsetRot = f32(entity.rotation - rotation)
			end
		end
	end
end

function ChildComp.update(entity: any)
	local parent = entity.parent
	if parent ~= nil then
		if entity.rotWithParent then
			local rotation = rotationOf(parent)
			if rotation ~= nil then
				local angle = f32(rotation + entity.offsetPos)
				entity.x = f32(parent:getX() + Angles.trnsx(angle, entity.offsetX, entity.offsetY))
				entity.y = f32(parent:getY() + Angles.trnsy(angle, entity.offsetX, entity.offsetY))
				entity.rotation = f32(rotation + entity.offsetRot)
			end
		else
			entity.x = f32(parent:getX() + entity.offsetX)
			entity.y = f32(parent:getY() + entity.offsetY)
		end
	end
end

return ChildComp
