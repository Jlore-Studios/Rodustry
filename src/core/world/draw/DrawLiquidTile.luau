--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/draw/DrawLiquidTile.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: the constructors are one, told apart by their arguments.

-- The held liquid as a tiled sheet over the block, padded on each side. load needs no atlas: a side
-- still at its -1 takes padding. draw hands the frame call to LiquidBlock, whose tiled frames error
-- until rendering lands (DrawBlock's header), with the amounts read first as Java reads them.
local DrawBlock = require("./DrawBlock")
local Num = require("../../java/Num")

local f32 = Num.f32

local DrawLiquidTile = setmetatable({}, DrawBlock)
DrawLiquidTile.__index = DrawLiquidTile

export type DrawLiquidTile = any

function DrawLiquidTile.construct(self: DrawLiquidTile, drawLiquid: any?, padding: number?)
	DrawBlock.construct(self)
	self.drawLiquid = nil
	self.padding = 0
	self.padLeft = -1
	self.padRight = -1
	self.padTop = -1
	self.padBottom = -1
	self.alpha = 1

	if drawLiquid ~= nil then
		self.drawLiquid = drawLiquid
	end
	if padding ~= nil then
		self.padding = f32(padding)
	end
end

function DrawLiquidTile.new(drawLiquid: any?, padding: number?): DrawLiquidTile
	local self = setmetatable({}, DrawLiquidTile)
	DrawLiquidTile.construct(self, drawLiquid, padding)
	return self
end

function DrawLiquidTile.draw(self: DrawLiquidTile, build: any)
	local drawn = if self.drawLiquid ~= nil then self.drawLiquid else build.liquids:current()
	local LiquidBlock = (require :: any)("../blocks/liquid/LiquidBlock")
	LiquidBlock.drawTiledFrames(
		build.block.size,
		build.x,
		build.y,
		self.padLeft,
		self.padRight,
		self.padTop,
		self.padBottom,
		drawn,
		f32(f32(build.liquids:get(drawn) / build.block.liquidCapacity) * self.alpha)
	)
end

function DrawLiquidTile.load(self: DrawLiquidTile, _block: any)
	if self.padLeft < 0 then
		self.padLeft = self.padding
	end
	if self.padRight < 0 then
		self.padRight = self.padding
	end
	if self.padTop < 0 then
		self.padTop = self.padding
	end
	if self.padBottom < 0 then
		self.padBottom = self.padding
	end
end

-- Whether x is a DrawLiquidTile: its class, or a superclass of its class, is DrawLiquidTile.
function DrawLiquidTile.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == DrawLiquidTile then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return DrawLiquidTile
