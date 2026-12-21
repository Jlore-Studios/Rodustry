--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/draw/DrawWeave.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: partial: the data and icons; draw and load need rendering and the atlas.

-- The weave region with its sweeping accent line. DrawBlock's header covers what is partial.
local DrawBlock = require("./DrawBlock")

local DrawWeave = setmetatable({}, DrawBlock)
DrawWeave.__index = DrawWeave

export type DrawWeave = any

local function notPorted(what: string): never
	error(`DrawWeave: not yet ported ({what})`, 3)
end

function DrawWeave.construct(self: DrawWeave)
	DrawBlock.construct(self)
	self.weave = nil
	self.x = 0
	self.y = 0
end

function DrawWeave.new(): DrawWeave
	local self = setmetatable({}, DrawWeave)
	DrawWeave.construct(self)
	return self
end

function DrawWeave.draw(_self: DrawWeave, _build: any)
	return notPorted("rendering")
end

function DrawWeave.icons(self: DrawWeave, _block: any): { any }
	return { self.weave }
end

function DrawWeave.load(_self: DrawWeave, _block: any)
	return notPorted("Core.atlas")
end

-- Whether x is a DrawWeave: its class, or a superclass of its class, is DrawWeave.
function DrawWeave.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == DrawWeave then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return DrawWeave
