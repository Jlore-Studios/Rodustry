--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/draw/DrawSideRegion.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: none past the language's.

-- A top region that swaps its sprite by the building's rotation.
local Core = require("../../arc/Core")
local Draw = require("../../arc/graphics/g2d/Draw")
local DrawBlock = require("./DrawBlock")

local DrawSideRegion = setmetatable({}, DrawBlock)
DrawSideRegion.__index = DrawSideRegion

export type DrawSideRegion = any

function DrawSideRegion.construct(self: DrawSideRegion)
	DrawBlock.construct(self)
	self.top1 = nil
	self.top2 = nil
end

function DrawSideRegion.new(): DrawSideRegion
	local self = setmetatable({}, DrawSideRegion)
	DrawSideRegion.construct(self)
	return self
end

function DrawSideRegion.draw(self: DrawSideRegion, build: any)
	Draw.rect(if build.rotation > 1 then self.top2 else self.top1, build.x, build.y, build:rotdeg())
end

function DrawSideRegion.drawPlanBlock(self: DrawSideRegion, _block: any, plan: any, _list: any)
	Draw.rect(if plan.rotation > 1 then self.top2 else self.top1, plan:drawx(), plan:drawy(), plan.rotation * 90)
end

function DrawSideRegion.load(self: DrawSideRegion, block: any)
	self.top1 = Core.atlas:find(block.name .. "-top1")
	self.top2 = Core.atlas:find(block.name .. "-top2")
end

function DrawSideRegion.icons(self: DrawSideRegion, _block: any): { any }
	return { self.top1 }
end

-- Whether x is a DrawSideRegion: its class, or a superclass of its class, is DrawSideRegion.
function DrawSideRegion.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == DrawSideRegion then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return DrawSideRegion
