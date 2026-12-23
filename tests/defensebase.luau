--!strict
-- Rodustry: original file (GPL-3.0).
-- What the defense lane's specs need of Building before the world lane's slice has it. Each stand-in is upstream's
-- method cut down to what those specs use, and only fills a gap: a method Building already has is left alone, so once
-- the real ones land this does nothing, and the file goes.
local Block: any = require("../src/core/world/Block")
local Building: any = require("../src/core/entities/Building")
local HealthComp: any = require("../src/core/entities/comp/HealthComp")
local LAccess: any = require("../src/core/logic/LAccess")
local Mathf: any = require("../src/core/arc/math/Mathf")
local Num = require("../src/core/java/Num")
local PosComp: any = require("../src/core/entities/comp/PosComp")
local Position: any = require("../src/core/arc/math/geom/Position")
local Time: any = require("../src/core/arc/util/Time")
local TimerComp: any = require("../src/core/entities/comp/TimerComp")

local f32 = Num.f32

local base = {}

-- The names this filled, so a spec can say what it still stands in for.
base.filled = {} :: { string }

local function fill(name: string, method: any)
	if Building[name] == nil then
		Building[name] = method
		table.insert(base.filled, name)
	end
end

local function nothing() end

for _, name in { "onProximityUpdate", "pickedUp", "onRemoved", "recache", "overwrote", "drawLight", "setProp" } do
	fill(name, nothing)
end
for _, name in { "heal", "damaged", "damage", "clampHealth", "healthf", "kill", "killed" } do
	fill(name, HealthComp[name])
end
for _, name in { "getX", "getY" } do
	fill(name, PosComp[name])
end
for _, name in { "within", "dst", "dst2" } do
	fill(name, Position[name])
end
fill("timer", TimerComp.timer)

fill("collision", function(self: any, bullet: any): boolean
	self:damageBullet(bullet, bullet.team, 0)
	return true
end)
fill("canConsume", function(self: any): boolean
	return self.potentialEfficiency > 0
end)
fill("isHealSuppressed", function(self: any): boolean
	return self.block.suppressable and Time.time <= self.healSuppressionTime
end)
fill("applyHealSuppression", function(self: any, amount: number)
	self.healSuppressionTime = Num.max(self.healSuppressionTime, f32(Time.time + amount))
end)
fill("recentlyHealed", function(self: any)
	self.lastHealTime = Time.time
end)
fill("checkSuppression", function(self: any): boolean
	if self:isHealSuppressed() then
		if Mathf.chanceDelta(0.03) then
			-- Where the particle goes, which nothing here reads.
			local half = f32(self.block.size * 8 / 2 - 1)
			Mathf.range(half)
			Mathf.range(half)
		end
		return true
	end
	return false
end)
fill("sense", function(self: any, sensor: any): number
	return if sensor == LAccess.health then self.health else 0 / 0
end)
fill("control", function(self: any, type_: any, p1: number)
	if type_ == LAccess.enabled then
		self.enabled = not Mathf.zero(f32(p1))
	end
end)
fill("configured", function(self: any, _builder: any, value: any)
	local key = if type(value) == "boolean" then Block.BOOLEAN else Block.INT_ARRAY
	self.block.configurations:get(key)(self, value)
end)

return base
