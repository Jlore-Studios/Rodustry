--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/abilities/ArmorPlateAbility.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: translated to Luau.

-- Draws an armor plate over the unit while it shoots, and raises its health multiplier as the plate warms up.
local Ability = require("./Ability")
local Core = require("../../arc/Core")
local Draw = require("../../arc/graphics/g2d/Draw")
local Mathf = require("../../arc/math/Mathf")
local Num = require("../../java/Num")
local Shaders = require("../../graphics/Shaders")
local Strings = require("../../arc/util/Strings")
local Time = require("../../arc/util/Time")

local f32 = Num.f32

local ArmorPlateAbility = setmetatable({}, Ability)
ArmorPlateAbility.__index = ArmorPlateAbility

export type ArmorPlateAbility = any

function ArmorPlateAbility.construct(self: ArmorPlateAbility)
	Ability.construct(self)
	self.plateRegion = nil
	self.shineRegion = nil
	self.plateSuffix = "-armor"
	self.shineSuffix = "-shine"
	-- Color of the shine. If nil, uses team color.
	self.color = nil
	self.shineSpeed = 1
	self.z = -1

	-- Whether to draw the plate region.
	self.drawPlate = true
	-- Whether to draw the shine over the plate region.
	self.drawShine = true

	self.healthMultiplier = f32(0.2)

	self.warmup = 0
end

function ArmorPlateAbility.new(): ArmorPlateAbility
	local self = setmetatable({}, ArmorPlateAbility)
	ArmorPlateAbility.construct(self)
	return self
end

function ArmorPlateAbility.addStats(self: ArmorPlateAbility, t: any)
	Ability.addStats(self, t)
	t:add(self:abilityStat("damagereduction", { Strings.autoFixed(f32(-self.healthMultiplier * 100), 1) }))
end

function ArmorPlateAbility.update(self: ArmorPlateAbility, unit: any)
	Ability.update(self, unit)

	self.warmup = Mathf.lerpDelta(self.warmup, if unit.isShooting then 1 else 0, f32(0.1))
	unit.healthMultiplier = f32(unit.healthMultiplier + f32(self.warmup * self.healthMultiplier))
end

function ArmorPlateAbility.draw(self: ArmorPlateAbility, unit: any)
	if not self.drawPlate and not self.drawShine then
		return
	end

	if self.warmup > f32(0.001) then
		if self.plateRegion == nil then
			self.plateRegion = Core.atlas:find(unit.type.name .. self.plateSuffix, unit.type.region)
			self.shineRegion = Core.atlas:find(unit.type.name .. self.shineSuffix, self.plateRegion)
		end

		local pz = Draw.z()
		if self.z > 0 then
			Draw.z(self.z)
		end

		if self.drawPlate then
			Draw.alpha(self.warmup)
			Draw.rect(self.plateRegion, unit.x, unit.y, f32(unit.rotation - 90))
			Draw.alpha(1)
		end

		if self.drawShine then
			Draw.draw(Draw.z(), function()
				local shader = Shaders.armor
				shader.region = self.shineRegion
				shader.progress = self.warmup
				shader.time = f32(f32(-Time.time / 20) * self.shineSpeed)

				Draw.color(if self.color == nil then unit.team.color else self.color)
				Draw.shader(shader)
				Draw.rect(self.shineRegion, unit.x, unit.y, f32(unit.rotation - 90))
				Draw.shader()

				Draw.reset()
			end)
		end

		Draw.z(pz)
	end
end

function ArmorPlateAbility.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == ArmorPlateAbility then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return ArmorPlateAbility
