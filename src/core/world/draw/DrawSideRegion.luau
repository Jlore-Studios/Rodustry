--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/draw/DrawSideRegion.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: partial: the data and icons; draw, the plan and load need rendering and the atlas.

-- A top region that swaps its sprite by the building's rotation. DrawBlock's header covers what is
-- partial.
local DrawBlock = require("./DrawBlock")

local DrawSideRegion = setmetatable({}, DrawBlock)
DrawSideRegion.__index = DrawSideRegion

export type DrawSideRegion = any

local function notPorted(what: string): never
	error(`DrawSideRegion: not yet ported ({what})`, 3)
end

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

function DrawSideRegion.draw(_self: DrawSideRegion, _build: any)
	return notPorted("rendering")
end

function DrawSideRegion.drawPlanBlock(_self: DrawSideRegion, _block: any, _plan: any, _list: any)
	return notPorted("rendering")
end

function DrawSideRegion.load(_self: DrawSideRegion, _block: any)
	return notPorted("Core.atlas")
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
