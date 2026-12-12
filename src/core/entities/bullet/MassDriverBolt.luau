--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/bullet/MassDriverBolt.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-12. Changes: partial: data; no entities or the driver data.

-- The bolt a mass driver shoots: it carries its payload to the linked driver.
--
-- Partial (port/status.json), each missing path erroring "not yet ported (entities (M9))": update, despawned and
-- hit, which read the bolt entity's DriverBulletData and the world.
local Fx = require("../../content/Fx")
local BasicBulletType = require("./BasicBulletType")

local MassDriverBolt = setmetatable({}, BasicBulletType)
MassDriverBolt.__index = MassDriverBolt

export type MassDriverBolt = any

local function notPorted(what: string): never
	error(`MassDriverBolt: not yet ported ({what})`, 3)
end

function MassDriverBolt.construct(self: MassDriverBolt)
	BasicBulletType.construct(self, 1, 75, nil)
	self.collidesTiles = false
	self.lifetime = 1
	self.width = 11
	self.height = 13
	self.shrinkY = 0
	self.sprite = "shell"
	self.despawnEffect = Fx.smeltsmoke
	self.hitEffect = Fx.hitBulletBig
end

function MassDriverBolt.new(): MassDriverBolt
	local self = setmetatable({}, MassDriverBolt)
	MassDriverBolt.construct(self)
	return self
end

function MassDriverBolt.update(_self: MassDriverBolt, _b: any)
	notPorted("entities (M9)")
end

function MassDriverBolt.despawned(_self: MassDriverBolt, _b: any)
	notPorted("entities (M9)")
end

function MassDriverBolt.hit(_self: MassDriverBolt, _b: any, _x: number, _y: number, _createFrags: boolean?)
	notPorted("entities (M9)")
end

function MassDriverBolt.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == MassDriverBolt then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return MassDriverBolt
