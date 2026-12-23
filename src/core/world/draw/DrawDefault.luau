--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/draw/DrawDefault.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: none past the language's.

-- The plain block sprite: the drawer GenericCrafter and PowerGenerator start with. The plan is the block's default
-- one.
local Draw = require("../../arc/graphics/g2d/Draw")
local DrawBlock = require("./DrawBlock")

local DrawDefault = setmetatable({}, DrawBlock)
DrawDefault.__index = DrawDefault

export type DrawDefault = any

function DrawDefault.construct(self: DrawDefault)
	DrawBlock.construct(self)
end

function DrawDefault.new(): DrawDefault
	local self = setmetatable({}, DrawDefault)
	DrawDefault.construct(self)
	return self
end

function DrawDefault.draw(_self: DrawDefault, build: any)
	Draw.rect(build.block.region, build.x, build.y, build:drawrot())
end

function DrawDefault.drawPlanBlock(_self: DrawDefault, block: any, plan: any, list: any)
	block:drawDefaultPlanRegion(plan, list)
end

function DrawDefault.icons(_self: DrawDefault, block: any): { any }
	return { block.region }
end

-- Whether x is a DrawDefault: its class, or a superclass of its class, is DrawDefault.
function DrawDefault.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == DrawDefault then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return DrawDefault
