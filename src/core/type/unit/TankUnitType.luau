--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/type/unit/TankUnitType.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-12. Changes: data.
local Env = require("../../world/meta/Env")
local Num = require("../../java/Num")
local ErekirUnitType = require("./ErekirUnitType")

local f32 = Num.f32

local TankUnitType = setmetatable({}, ErekirUnitType)
TankUnitType.__index = TankUnitType

export type TankUnitType = any

function TankUnitType.construct(self: TankUnitType, name: string)
	ErekirUnitType.construct(self, name)

	self.squareShape = true
	self.omniMovement = false
	self.rotateMoveFirst = true
	self.rotateSpeed = f32(1.3)
	self.envDisabled = Env.none
	self.speed = f32(0.8)
end

function TankUnitType.new(name: string): TankUnitType
	local self = setmetatable({}, TankUnitType)
	TankUnitType.construct(self, name)
	return self
end

function TankUnitType.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == TankUnitType then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return TankUnitType
