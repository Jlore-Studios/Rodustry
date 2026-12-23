--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/draw/DrawShape.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: partial: the data; draw needs rendering.

-- One filled polygon turning with total progress. DrawBlock's header covers what is partial.
local DrawBlock = require("./DrawBlock")
local Pal = require("../../graphics/Pal")

local DrawShape = setmetatable({}, DrawBlock)
DrawShape.__index = DrawShape

export type DrawShape = any

local function notPorted(what: string): never
	error(`DrawShape: not yet ported ({what})`, 3)
end

function DrawShape.construct(self: DrawShape)
	DrawBlock.construct(self)
	self.color = Pal.accent:cpy()
	self.sides = 4
	self.radius = 2
	self.timeScl = 1
	self.layer = -1
	self.x = 0
	self.y = 0
	self.useWarmupRadius = false
end

function DrawShape.new(): DrawShape
	local self = setmetatable({}, DrawShape)
	DrawShape.construct(self)
	return self
end

function DrawShape.draw(_self: DrawShape, _build: any)
	return notPorted("rendering")
end

-- Whether x is a DrawShape: its class, or a superclass of its class, is DrawShape.
function DrawShape.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == DrawShape then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return DrawShape
