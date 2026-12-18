--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/type/CellLiquid.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: partial: data and react; no puddle spread or drawing.

-- Liquid that draws cells in its puddle.
--
-- Partial (port/status.json), each missing path erroring "not yet ported": update past its two early-outs (the
-- spread itself walks tiles and deposits puddles, so it waits for Puddles and the Puddle entity), and drawPuddle
-- (rendering, as on Liquid).
local Color = require("../arc/graphics/Color")
local Liquid = require("./Liquid")
local Num = require("../java/Num")

local f32 = Num.f32

local CellLiquid = setmetatable({}, Liquid)
CellLiquid.__index = CellLiquid

export type CellLiquid = any

local function notPorted(what: string): never
	error(`CellLiquid: not yet ported ({what})`, 3)
end

-- Vars needs the content loader, which needs this class (ContentData's MODULES), so it is required on first use.
local function vars(): any
	return (require :: any)("../Vars")
end

-- CellLiquid(name, color), and CellLiquid(name), whose color is black, as on Liquid.
function CellLiquid.construct(self: CellLiquid, name: string, color: any?)
	Liquid.construct(self, name, color)
	self.colorFrom = Color.white:cpy()
	self.colorTo = Color.white:cpy()
	self.cells = 6
	self.spreadTarget = nil
	self.maxSpread = f32(0.75)
	self.spreadConversion = f32(1.2)
	self.spreadDamage = f32(0.11)
	self.removeScaling = f32(0.25)
end

function CellLiquid.new(name: string, color: any?): CellLiquid
	local self = setmetatable({}, CellLiquid)
	CellLiquid.construct(self, name, color)
	return self
end

function CellLiquid.update(self: CellLiquid, _puddle: any)
	if not vars().state.rules.fire then
		return
	end

	if self.spreadTarget ~= nil then
		-- The spread: it converts the target liquid in nearby buildings and puddles into this one and damages
		-- what it sits on (Puddles, the header).
		notPorted("Puddles")
	end
end

function CellLiquid.react(self: CellLiquid, other: any, amount: number, _tile: any, _x: number, _y: number): number
	if other == self.spreadTarget then
		return amount
	end
	return 0
end

function CellLiquid.drawPuddle(_self: CellLiquid, _puddle: any)
	notPorted("rendering")
end

function CellLiquid.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == CellLiquid then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return CellLiquid
