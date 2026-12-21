--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/draw/DrawBlockParts.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: partial: the data, outlines, icons and the empty draw; the plan and load need rendering and the atlas.

-- A block drawn from DrawParts off its warmup and progress, with a preview region for plans and
-- icons. DrawBlock's header covers what is partial: with no parts draw does nothing, and with parts
-- it fills DrawPart.params as Java's does, then each part's own draw errors on the renderer. A nil
-- preview is none found, so the plan draws nothing and icons fall back to DrawBlock's.
local DrawBlock = require("./DrawBlock")
local DrawPart = require("../../entities/part/DrawPart")
local Num = require("../../java/Num")
local Seq = require("../../arc/struct/Seq")

local f32 = Num.f32

local DrawBlockParts = setmetatable({}, DrawBlock)
DrawBlockParts.__index = DrawBlockParts

export type DrawBlockParts = any

local function notPorted(what: string): never
	error(`DrawBlockParts: not yet ported ({what})`, 3)
end

-- A part list as a plain array: a hand-made drawer's Seq, or the array a content build decoded.
local function partList(parts: any): { any }
	return if Seq.instanceOf(parts) then parts:toArray() else parts
end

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
	for _, part in partList(self.parts) do
		part:getOutlines(out)
	end
end

function DrawBlockParts.drawPlanBlock(self: DrawBlockParts, _block: any, _plan: any, _list: any)
	if self.preview ~= nil then
		return notPorted("rendering")
	end
end

function DrawBlockParts.draw(self: DrawBlockParts, build: any)
	local parts = partList(self.parts)
	if #parts > 0 then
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
		for _, part in parts do
			part:draw(params)
		end
	end
end

function DrawBlockParts.load(_self: DrawBlockParts, _block: any)
	return notPorted("Core.atlas")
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
