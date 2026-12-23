--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/draw/DrawLiquidRegion.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: the two constructors are one.

-- The held liquid showing through one region, by amount.
local Core = require("../../arc/Core")
local DrawBlock = require("./DrawBlock")
local Drawf = require("../../graphics/Drawf")

local DrawLiquidRegion = setmetatable({}, DrawBlock)
DrawLiquidRegion.__index = DrawLiquidRegion

export type DrawLiquidRegion = any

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
	local drawn = if self.drawLiquid ~= nil then self.drawLiquid else build.liquids:current()
	Drawf.liquid(
		self.liquid,
		build.x,
		build.y,
		build.liquids:get(drawn) / build.block.liquidCapacity * self.alpha,
		drawn.color
	)
end

function DrawLiquidRegion.load(self: DrawLiquidRegion, block: any)
	if not block.hasLiquids then
		error(
			"RuntimeException: Block '"
				.. tostring(block.name)
				.. "' has a DrawLiquidRegion, but hasLiquids is false! Make sure it is true.",
			2
		)
	end
	self.liquid = Core.atlas:find(block.name .. self.suffix)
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
