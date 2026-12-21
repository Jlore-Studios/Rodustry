--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/draw/DrawPistons.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: partial: the data, icons and the plan's missing-icon return; the rest needs rendering and the atlas.

-- Piston regions pumping in and out around the block, one per side. DrawBlock's header covers what
-- is partial: with no icon region (every region is nil here, so none is found) the plan draws
-- nothing, as Java's doesn't.
local DrawBlock = require("./DrawBlock")

local DrawPistons = setmetatable({}, DrawBlock)
DrawPistons.__index = DrawPistons

export type DrawPistons = any

local function notPorted(what: string): never
	error(`DrawPistons: not yet ported ({what})`, 3)
end

function DrawPistons.construct(self: DrawPistons)
	DrawBlock.construct(self)
	self.sinMag = 4
	self.sinScl = 6
	self.sinOffset = 50
	self.sideOffset = 0
	self.lenOffset = -1
	self.horiOffset = 0
	self.angleOffset = 0
	self.x = 0
	self.y = 0
	self.sides = 4
	self.suffix = "-piston"
	self.region1 = nil
	self.region2 = nil
	self.regiont = nil
	self.iconRegion = nil
end

function DrawPistons.new(): DrawPistons
	local self = setmetatable({}, DrawPistons)
	DrawPistons.construct(self)
	return self
end

function DrawPistons.drawPlanBlock(self: DrawPistons, _block: any, _plan: any, _list: any)
	if self.iconRegion ~= nil then
		return notPorted("rendering")
	end
end

function DrawPistons.draw(_self: DrawPistons, _build: any)
	return notPorted("rendering")
end

function DrawPistons.load(_self: DrawPistons, _block: any)
	return notPorted("Core.atlas")
end

function DrawPistons.icons(self: DrawPistons, _block: any): { any }
	return { self.iconRegion }
end

-- Whether x is a DrawPistons: its class, or a superclass of its class, is DrawPistons.
function DrawPistons.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == DrawPistons then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return DrawPistons
