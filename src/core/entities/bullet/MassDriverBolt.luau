--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/bullet/MassDriverBolt.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: none but the language.

-- The bolt a mass driver shoots: it carries its payload to the linked driver.
local Angles = require("../../arc/math/Angles")
local Color = require("../../arc/graphics/Color")
local Damage = require("../Damage")
local Fx = require("../../content/Fx")
local Mathf = require("../../arc/math/Mathf")
local Num = require("../../java/Num")
local Vars = require("../../Vars")
local BasicBulletType = require("./BasicBulletType")

local f32 = Num.f32

-- MassDriver's DriverBulletData, on first use: MassDriver requires the blocks, which require the bullets.
local driverBulletDataClass: any = nil
local function isDriverData(data: any): boolean
	if driverBulletDataClass == nil then
		driverBulletDataClass = (require :: any)("../../world/blocks/distribution/MassDriver").DriverBulletData
	end
	return type(data) == "table" and getmetatable(data) == driverBulletDataClass
end

local MassDriverBolt = setmetatable({}, BasicBulletType)
MassDriverBolt.__index = MassDriverBolt

export type MassDriverBolt = any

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

function MassDriverBolt.update(self: MassDriverBolt, b: any)
	BasicBulletType.update(self, b)

	--data MUST be an instance of DriverBulletData
	local data = b.data
	if not isDriverData(data) then
		self:hit(b)
		return
	end

	local hitDst = 7

	--if the target is dead, just keep flying until the bullet explodes
	if data.to.dead then
		return
	end

	local baseDst = data.from:dst(data.to)
	local dst1 = b:dst(data.from)
	local dst2 = b:dst(data.to)

	local intersect = false

	--bullet has gone past the destination point: but did it intersect it?
	if dst1 > baseDst then
		local angleTo = b:angleTo(data.to)
		local baseAngle = data.to:angleTo(data.from)

		--if angles are nearby, then yes, it did
		if Angles.near(angleTo, baseAngle, 2) then
			intersect = true
			--snap bullet position back; this is used for low-FPS situations
			b:set(f32(data.to.x + Angles.trnsx(baseAngle, hitDst)), f32(data.to.y + Angles.trnsy(baseAngle, hitDst)))
		end
	end

	--if on course and it's in range of the target
	if math.abs(f32(f32(dst1 + dst2) - baseDst)) < 4 and dst2 <= hitDst then
		intersect = true
	end --else, bullet has gone off course, does not get received.

	if intersect then
		data.to:handlePayload(b, data)
	end
end

function MassDriverBolt.despawned(self: MassDriverBolt, b: any)
	BasicBulletType.despawned(self, b)

	local data = b.data
	if not isDriverData(data) then
		return
	end

	for i = 0, #data.items - 1 do
		local amountDropped = Mathf.randomInt(0, data.items[i + 1])
		if amountDropped > 0 then
			local angle = f32(b:rotation() + Mathf.range(100))
			Fx.dropItem:at(b.x, b.y, angle, Color.white, Vars.content:item(i))
		end
	end
end

function MassDriverBolt.hit(self: MassDriverBolt, b: any, hitx: number?, hity: number?, createFrags: boolean?)
	BasicBulletType.hit(self, b, hitx, hity, createFrags)
	self:despawned(b)

	local data = b.data
	if isDriverData(data) then
		local explosiveness = 0
		local flammability = 0
		local power = 0

		for i = 0, #data.items - 1 do
			local item, amount = Vars.content:item(i), data.items[i + 1]
			explosiveness = f32(explosiveness + f32(item.explosiveness * amount))
			flammability = f32(flammability + f32(item.flammability * amount))
			power = f32(power + f32(f32(item.charge * Mathf.pow(amount, f32(1.1))) * 25))
		end

		Damage.dynamicExplosion(
			b.x,
			b.y,
			f32(flammability / 10),
			f32(explosiveness / 10),
			power,
			1,
			Vars.state.rules.damageExplosions
		)
	end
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
