--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/draw/DrawRegion.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: the four constructors are one, and drawPlan(Block) is drawPlanBlock.

-- One named region of the block's sprite, turned by total progress and rotateSpeed. The constructor takes the suffix,
-- then the optional speed and spin flag.
local Core = require("../../arc/Core")
local Draw = require("../../arc/graphics/g2d/Draw")
local DrawBlock = require("./DrawBlock")
local Drawf = require("../../graphics/Drawf")
local Num = require("../../java/Num")

local f32 = Num.f32

local DrawRegion = setmetatable({}, DrawBlock)
DrawRegion.__index = DrawRegion

export type DrawRegion = any

function DrawRegion.construct(self: DrawRegion, suffix: string?, rotateSpeed: number?, spinSprite: boolean?)
	DrawBlock.construct(self)
	self.region = nil
	self.suffix = ""
	-- If set, overrides the region name.
	self.name = nil
	self.color = nil
	self.spinSprite = false
	self.drawPlan = true
	self.buildingRotate = false
	self.rotateSpeed = 0
	self.x = 0
	self.y = 0
	self.rotation = 0
	-- Any number <= 0 disables layer changes.
	self.layer = -1

	if suffix ~= nil then
		self.suffix = suffix
	end
	if rotateSpeed ~= nil then
		self.rotateSpeed = f32(rotateSpeed)
	end
	if spinSprite ~= nil then
		self.spinSprite = spinSprite
	end
end

function DrawRegion.new(suffix: string?, rotateSpeed: number?, spinSprite: boolean?): DrawRegion
	local self = setmetatable({}, DrawRegion)
	DrawRegion.construct(self, suffix, rotateSpeed, spinSprite)
	return self
end

function DrawRegion.draw(self: DrawRegion, build: any)
	local z = Draw.z()
	if self.layer > 0 then
		Draw.z(self.layer)
	end
	if self.color ~= nil then
		Draw.color(self.color)
	end
	if self.spinSprite then
		Drawf.spinSprite(
			self.region,
			build.x + self.x,
			build.y + self.y,
			f32(f32(build:totalProgress() * self.rotateSpeed) + self.rotation)
				+ (if self.buildingRotate then build:rotdeg() else 0)
		)
	else
		Draw.rect(
			self.region,
			build.x + self.x,
			build.y + self.y,
			f32(f32(build:totalProgress() * self.rotateSpeed) + self.rotation)
				+ (if self.buildingRotate then build:rotdeg() else 0)
		)
	end
	if self.color ~= nil then
		Draw.color()
	end
	Draw.z(z)
end

function DrawRegion.drawPlanBlock(self: DrawRegion, _block: any, plan: any, _list: any)
	if not self.drawPlan then
		return
	end
	-- Upstream's "buildingRotate ? plan.rotation * 90f : 0 + rotation": rotation is only the other branch's.
	if self.spinSprite then
		Drawf.spinSprite(
			self.region,
			plan:drawx() + self.x,
			plan:drawy() + self.y,
			if self.buildingRotate then plan.rotation * 90 else self.rotation
		)
	else
		Draw.rect(
			self.region,
			plan:drawx() + self.x,
			plan:drawy() + self.y,
			if self.buildingRotate then plan.rotation * 90 else self.rotation
		)
	end
end

function DrawRegion.icons(self: DrawRegion, _block: any): { any }
	return { self.region }
end

function DrawRegion.load(self: DrawRegion, block: any)
	self.region = Core.atlas:find(if self.name ~= nil then self.name else block.name .. self.suffix)
end

-- Whether x is a DrawRegion: its class, or a superclass of its class, is DrawRegion.
function DrawRegion.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == DrawRegion then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return DrawRegion
