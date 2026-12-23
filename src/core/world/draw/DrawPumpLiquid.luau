--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/draw/DrawPumpLiquid.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: none.

-- A pump's pumped liquid over its region.
local Building = require("../../entities/Building")
local Core = require("../../arc/Core")
local DrawBlock = require("./DrawBlock")
local Drawf = require("../../graphics/Drawf")
local lazy = require("../../java/lazy")

-- Pump needs this folder, so it loads on the first draw (CLAUDE.md, rule 3).
local Pump = lazy(function(): any
	return (require :: any)("../blocks/production/Pump")
end)

local DrawPumpLiquid = setmetatable({}, DrawBlock)
DrawPumpLiquid.__index = DrawPumpLiquid

export type DrawPumpLiquid = any

function DrawPumpLiquid.construct(self: DrawPumpLiquid)
	DrawBlock.construct(self)
	self.liquid = nil
end

function DrawPumpLiquid.new(): DrawPumpLiquid
	local self = setmetatable({}, DrawPumpLiquid)
	DrawPumpLiquid.construct(self)
	return self
end

function DrawPumpLiquid.draw(self: DrawPumpLiquid, build: any)
	local pump = build
	if not Building.instanceOf(pump, Pump().PumpBuild) or pump.liquidDrop == nil then
		return
	end
	Drawf.liquid(
		self.liquid,
		build.x,
		build.y,
		build.liquids:get(pump.liquidDrop) / build.block.liquidCapacity,
		pump.liquidDrop.color
	)
end

function DrawPumpLiquid.load(self: DrawPumpLiquid, block: any)
	self.liquid = Core.atlas:find(block.name .. "-liquid")
end

-- Whether x is a DrawPumpLiquid: its class, or a superclass of its class, is DrawPumpLiquid.
function DrawPumpLiquid.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == DrawPumpLiquid then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return DrawPumpLiquid
