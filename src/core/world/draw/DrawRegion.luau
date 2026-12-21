--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/draw/DrawRegion.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: partial: the data and icons; draw and load need rendering and the atlas.

-- One named region of the block's sprite, turned by total progress and rotateSpeed. DrawBlock's header
-- covers what is partial: load errors on Core.atlas (region stays nil, as every region does) and draw on
-- rendering past drawPlan's own early-out, which is live. The four constructors are one: suffix, then the
-- optional speed and spin flag.
local DrawBlock = require("./DrawBlock")
local Num = require("../../java/Num")

local f32 = Num.f32

local DrawRegion = setmetatable({}, DrawBlock)
DrawRegion.__index = DrawRegion

export type DrawRegion = any

local function notPorted(what: string): never
	error(`DrawRegion: not yet ported ({what})`, 3)
end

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

function DrawRegion.draw(_self: DrawRegion, _build: any)
	return notPorted("rendering")
end

function DrawRegion.drawPlanBlock(self: DrawRegion, _block: any, _plan: any, _list: any)
	if not self.drawPlan then
		return
	end
	return notPorted("rendering")
end

function DrawRegion.icons(self: DrawRegion, _block: any): { any }
	return { self.region }
end

function DrawRegion.load(_self: DrawRegion, _block: any)
	return notPorted("Core.atlas")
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
