--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/liquid/LiquidBlock.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: drawTiledFrames' two overloads are one function.

-- A block that holds liquid and shows it between a bottom and a top region: upstream's
-- base for everything in this package that isn't a bridge.
local Block = require("../../Block")
local BlockGroup = require("../../meta/BlockGroup")
local Building: any = require("../../../entities/Building")
local Draw = require("../../../arc/graphics/g2d/Draw")
local Drawf = require("../../../graphics/Drawf")
local Env = require("../../meta/Env")
local Num = require("../../../java/Num")
local Tmp = require("../../../arc/util/Tmp")
local Vars = require("../../../Vars")

local f32 = Num.f32
local tilesize = Vars.tilesize

local LiquidBlock = setmetatable({}, Block)
LiquidBlock.__index = LiquidBlock

export type LiquidBlock = any

function LiquidBlock.construct(self: LiquidBlock, name: string)
	Block.construct(self, name)
	self.liquidRegion = nil
	self.topRegion = nil
	self.bottomRegion = nil

	self.update = true
	self.solid = true
	self.hasLiquids = true
	self.group = BlockGroup.liquids
	self.outputsLiquid = true
	self.envEnabled = Num.int32(bit32.bor(self.envEnabled, Env.space, Env.underwater))
end

function LiquidBlock.new(name: string): LiquidBlock
	local self = setmetatable({}, LiquidBlock)
	LiquidBlock.construct(self, name)
	return self
end

function LiquidBlock.icons(self: LiquidBlock): { any }
	return { self.bottomRegion, self.topRegion }
end

-- Upstream's two statics are one here: drawTiledFrames(size, x, y, padding, liquid, alpha) fills the four pads.
function LiquidBlock.drawTiledFrames(
	size: number,
	x: number,
	y: number,
	padLeft: number,
	padRight: any,
	padTop: any,
	padBottom: number?,
	liquid: any,
	alpha: number?
)
	if padBottom == nil then
		LiquidBlock.drawTiledFrames(size, x, y, padLeft, padLeft, padLeft, padLeft, padRight, padTop)
		return
	end
	local region = Vars.renderer.fluidFrames[if liquid.gas then 2 else 1][liquid:getAnimationFrame() + 1]
	local toDraw = Tmp.tr1

	local leftBounds = size / 2 * tilesize - padRight
	local bottomBounds = size / 2 * tilesize - padTop
	local color = Tmp.c1:set(liquid.color):aFloat(1)

	for sx = 0, size - 1 do
		for sy = 0, size - 1 do
			local relx, rely = sx - (size - 1) / 2, sy - (size - 1) / 2

			toDraw:set(region)

			-- truncate region if at border
			local rightBorder, topBorder = relx * tilesize + padLeft, rely * tilesize + padBottom
			local squishX = f32(rightBorder + tilesize / 2 - leftBounds)
			local squishY = f32(topBorder + tilesize / 2 - bottomBounds)
			local ox, oy = 0, 0

			if squishX >= 8 or squishY >= 8 then
				continue
			end

			-- cut out the parts that don't fit inside the padding
			if squishX > 0 then
				toDraw:setWidth(toDraw.width - squishX * 4)
				ox = -squishX / 2
			end

			if squishY > 0 then
				toDraw:setY(toDraw:getY() + squishY * 4)
				oy = -squishY / 2
			end

			Drawf.liquid(toDraw, x + rightBorder + ox, y + topBorder + oy, alpha :: number, color)
		end
	end
end

-- Java's LiquidBlock.LiquidBuild.
local LiquidBuild: any = setmetatable({}, Building)
LiquidBuild.__index = LiquidBuild
LiquidBlock.LiquidBuild = LiquidBuild
LiquidBlock.buildClass = LiquidBuild

function LiquidBuild.draw(self: any)
	local block, liquids = self.block, self.liquids
	local rotation = if block.rotate then self:rotdeg() else 0
	Draw.rect(block.bottomRegion, self.x, self.y, rotation)

	if liquids:currentAmount() > f32(0.001) then
		Drawf.liquid(
			block.liquidRegion,
			self.x,
			self.y,
			liquids:currentAmount() / block.liquidCapacity,
			liquids:current().color
		)
	end

	Draw.rect(block.topRegion, self.x, self.y, rotation)
end

-- Whether x is a LiquidBlock: its class, or a superclass of its class, is LiquidBlock.
function LiquidBlock.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == LiquidBlock then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return LiquidBlock
