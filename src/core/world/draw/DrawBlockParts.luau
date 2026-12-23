--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/draw/DrawBlockParts.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: none past the language's.

-- A block drawn from DrawParts off its warmup and progress, with a preview region for plans and icons.
local Core = require("../../arc/Core")
local Draw = require("../../arc/graphics/g2d/Draw")
local DrawBlock = require("./DrawBlock")
local DrawPart = require("../../entities/part/DrawPart")
local Num = require("../../java/Num")
local Seq = require("../../arc/struct/Seq")

local f32 = Num.f32

local found = DrawBlock.found

local DrawBlockParts = setmetatable({}, DrawBlock)
DrawBlockParts.__index = DrawBlockParts

export type DrawBlockParts = any

function DrawBlockParts.construct(self: DrawBlockParts)
	DrawBlock.construct(self)
	self.parts = Seq.new()
	self.preview = nil
end

function DrawBlockParts.new(): DrawBlockParts
	local self = setmetatable({}, DrawBlockParts)
	DrawBlockParts.construct(self)
	return self
end

function DrawBlockParts.getRegionsToOutline(self: DrawBlockParts, _block: any, out: any)
	for _, part in self.parts do
		part:getOutlines(out)
	end
end

function DrawBlockParts.drawPlanBlock(self: DrawBlockParts, block: any, plan: any, _list: any)
	if found(self.preview) then
		Draw.rect(self.preview, plan:drawx(), plan:drawy(), if block.rotate then plan.rotation * 90 - 90 else 0)
	end
end

function DrawBlockParts.draw(self: DrawBlockParts, build: any)
	if self.parts.size > 0 then
		local progress = build:progress()
		local params = DrawPart.params:set(
			build:warmup(),
			f32(1 - progress),
			f32(1 - progress),
			0,
			0,
			0,
			build.x,
			build.y,
			build:rotdeg()
		)
		for _, part in self.parts do
			part:draw(params)
		end
	end
end

function DrawBlockParts.load(self: DrawBlockParts, block: any)
	self.preview = Core.atlas:find(block.name .. "-preview")
	for _, part in self.parts do
		part:load(block.name)
	end
end

function DrawBlockParts.icons(self: DrawBlockParts, block: any): { any }
	return if self.preview ~= nil then { self.preview } else DrawBlock.icons(self, block)
end

-- Whether x is a DrawBlockParts: its class, or a superclass of its class, is DrawBlockParts.
function DrawBlockParts.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == DrawBlockParts then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return DrawBlockParts
