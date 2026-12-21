--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/draw/DrawMulti.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: the three constructors are one, told apart by their argument.

-- Combined several DrawBlocks into one: every hook runs each drawer in order and icons gathers all of
-- theirs. DrawBlock's header covers what is partial in the family. The varargs constructor takes its
-- drawers as one array; a Seq argument is copied out with toArray, as Java's Seq constructor does.
local DrawBlock = require("./DrawBlock")
local Seq = require("../../arc/struct/Seq")

local DrawMulti = setmetatable({}, DrawBlock)
DrawMulti.__index = DrawMulti

export type DrawMulti = any

function DrawMulti.construct(self: DrawMulti, drawers: any?)
	DrawBlock.construct(self)
	self.drawers = {}
	if drawers ~= nil then
		self.drawers = if Seq.instanceOf(drawers) then drawers:toArray() else drawers
	end
end

function DrawMulti.new(drawers: any?): DrawMulti
	local self = setmetatable({}, DrawMulti)
	DrawMulti.construct(self, drawers)
	return self
end

function DrawMulti.getRegionsToOutline(self: DrawMulti, block: any, out: any)
	for _, draw in self.drawers do
		draw:getRegionsToOutline(block, out)
	end
end

function DrawMulti.draw(self: DrawMulti, build: any)
	for _, draw in self.drawers do
		draw:draw(build)
	end
end

function DrawMulti.drawPlanBlock(self: DrawMulti, block: any, plan: any, list: any)
	for _, draw in self.drawers do
		draw:drawPlanBlock(block, plan, list)
	end
end

function DrawMulti.drawLight(self: DrawMulti, build: any)
	for _, draw in self.drawers do
		draw:drawLight(build)
	end
end

function DrawMulti.load(self: DrawMulti, block: any)
	for _, draw in self.drawers do
		draw:load(block)
	end
end

function DrawMulti.icons(self: DrawMulti, block: any): { any }
	local result = Seq.new()
	for _, draw in self.drawers do
		result:addAll(draw:icons(block))
	end
	return result:toArray()
end

-- Whether x is a DrawMulti: its class, or a superclass of its class, is DrawMulti.
function DrawMulti.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == DrawMulti then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return DrawMulti
