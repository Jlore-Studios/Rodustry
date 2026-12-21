--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/draw/DrawDefault.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: partial: the hooks beside draw, which needs rendering.

-- The plain block sprite: the drawer GenericCrafter and PowerGenerator start with. DrawBlock's header
-- covers what is partial: draw errors on rendering, the plan delegates to the block, icons give its region.
local DrawBlock = require("./DrawBlock")

local DrawDefault = setmetatable({}, DrawBlock)
DrawDefault.__index = DrawDefault

export type DrawDefault = any

local function notPorted(what: string): never
	error(`DrawDefault: not yet ported ({what})`, 3)
end

function DrawDefault.construct(self: DrawDefault)
	DrawBlock.construct(self)
end

function DrawDefault.new(): DrawDefault
	local self = setmetatable({}, DrawDefault)
	DrawDefault.construct(self)
	return self
end

function DrawDefault.draw(_self: DrawDefault, _build: any)
	return notPorted("rendering")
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
