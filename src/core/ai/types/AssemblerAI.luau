--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/ai/types/AssemblerAI.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: translated to Luau.

-- A unit a unit assembler has called in to be built with: it flies to its place and faces the way it's told.
local AIController = require("../../entities/units/AIController")
local Angles = require("../../arc/math/Angles")
local Vec2 = require("../../arc/math/geom/Vec2")

local AssemblerAI = setmetatable({}, AIController)
AssemblerAI.__index = AssemblerAI

function AssemblerAI.construct(self: any)
	AIController.construct(self)
	self.targetPos = Vec2.new()
	self.targetAngle = 0
end

function AssemblerAI.new(): any
	local self = setmetatable({}, AssemblerAI)
	AssemblerAI.construct(self)
	return self
end

function AssemblerAI.instanceOf(x: any): boolean
	return AIController.isA(x, AssemblerAI)
end

function AssemblerAI.updateMovement(self: any)
	if not self.targetPos:isZero() then
		self:moveTo(self.targetPos, 1, 3)
	end

	if self.unit:within(self.targetPos, 5) then
		self.unit:lookAt(self.targetAngle)
	end
end

function AssemblerAI.inPosition(self: any): boolean
	return self.unit:within(self.targetPos, 10) and Angles.within(self.unit.rotation, self.targetAngle, 15)
end

return AssemblerAI
