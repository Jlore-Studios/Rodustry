--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/draw/DrawLiquidRegion.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: partial: the data; load errors at the atlas past its hasLiquids check.

-- The held liquid showing through one region, by amount. DrawBlock's header covers what is partial: the
-- hasLiquids guard in load is live (its fault message in the port's words), the atlas find after it is not.
local DrawBlock = require("./DrawBlock")

local DrawLiquidRegion = setmetatable({}, DrawBlock)
DrawLiquidRegion.__index = DrawLiquidRegion

export type DrawLiquidRegion = any

local function notPorted(what: string): never
	error(`DrawLiquidRegion: not yet ported ({what})`, 3)
end

function DrawLiquidRegion.construct(self: DrawLiquidRegion, drawLiquid: any?)
	DrawBlock.construct(self)
	self.drawLiquid = nil
	self.liquid = nil
	self.suffix = "-liquid"
	self.alpha = 1

	-- The one-argument constructor, whose liquid may itself be nil: new's second value says which ran.
	if drawLiquid ~= nil then
		self.drawLiquid = drawLiquid
	end
end

function DrawLiquidRegion.new(drawLiquid: any?): DrawLiquidRegion
	local self = setmetatable({}, DrawLiquidRegion)
	DrawLiquidRegion.construct(self, drawLiquid)
	return self
end

function DrawLiquidRegion.draw(self: DrawLiquidRegion, build: any)
	local _drawn = if self.drawLiquid ~= nil then self.drawLiquid else build.liquids:current()
	return notPorted("rendering")
end

function DrawLiquidRegion.load(_self: DrawLiquidRegion, block: any)
	if not block.hasLiquids then
		error(`RuntimeException: Block '{block}' has a DrawLiquidRegion, but hasLiquids is false!`, 2)
	end
	return notPorted("Core.atlas")
end

-- Whether x is a DrawLiquidRegion: its class, or a superclass of its class, is DrawLiquidRegion.
function DrawLiquidRegion.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == DrawLiquidRegion then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return DrawLiquidRegion
