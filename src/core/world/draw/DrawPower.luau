--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/draw/DrawPower.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: partial: the data and icons; draw and load need rendering and the atlas.

-- The battery light: a region shaded from the empty color to the full one by stored power (or a fade over
-- two regions when mixcol is off). DrawBlock's header covers what is partial. A region the atlas never
-- filled is nil and counts as not found, so drawPlan's early-out and icons' empty side are live.
local Color = require("../../arc/graphics/Color")
local DrawBlock = require("./DrawBlock")

local DrawPower = setmetatable({}, DrawBlock)
DrawPower.__index = DrawPower

export type DrawPower = any

local function notPorted(what: string): never
	error(`DrawPower: not yet ported ({what})`, 3)
end

function DrawPower.construct(self: DrawPower, suffix: string?)
	DrawBlock.construct(self)
	self.emptyRegion = nil
	self.fullRegion = nil
	self.suffix = "-power"

	self.drawPlan = true
	-- If false, fades between emptyRegion and fullRegion instead of mixcol between empty and full colors.
	self.mixcol = true
	self.emptyLightColor = Color.valueOf("f8c266")
	self.fullLightColor = Color.valueOf("fb9567")

	-- Any number <= 0 disables layer changes.
	self.layer = -1

	if suffix ~= nil then
		self.suffix = suffix
	end
end

function DrawPower.new(suffix: string?): DrawPower
	local self = setmetatable({}, DrawPower)
	DrawPower.construct(self, suffix)
	return self
end

function DrawPower.draw(_self: DrawPower, _build: any)
	return notPorted("rendering")
end

function DrawPower.drawPlanBlock(self: DrawPower, _block: any, _plan: any, _list: any)
	-- Java also returns unless emptyRegion.found(); an unfilled region is nil here, never found.
	if not self.drawPlan or self.mixcol or self.emptyRegion == nil then
		return
	end
	return notPorted("rendering")
end

function DrawPower.icons(self: DrawPower, _block: any): { any }
	if not self.mixcol and self.emptyRegion ~= nil then
		return { self.emptyRegion }
	end
	return {}
end

function DrawPower.load(_self: DrawPower, _block: any)
	return notPorted("Core.atlas")
end

-- Whether x is a DrawPower: its class, or a superclass of its class, is DrawPower.
function DrawPower.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == DrawPower then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return DrawPower
