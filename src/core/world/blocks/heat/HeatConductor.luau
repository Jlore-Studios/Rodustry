--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/heat/HeatConductor.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: partial: the data and the heat bar slot; no building or drawer.

-- A block that carries heat from producers to consumers: its building takes in the heat
-- of what faces it (split over its other sides if splitHeat) and counts as heat itself.
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - The building: HeatConductorBuild, upstream's inner class (a HeatBlock and a
--     HeatConsumer), comes with the buildings, and with it the heat flow.
--   - The drawer: DrawDefault (world/draw) isn't ported, so drawer stays nil in a
--     hand-made conductor and load, icons and drawPlanRegion error. A content build's
--     dumped drawer replaces it, as PowerGenerator's does.
--   - UI: setBars' heat bar is stored under its name, its contents error, as every
--     bar's do.
local Block = require("../../Block")
local Num = require("../../../java/Num")

local f32 = Num.f32

local HeatConductor = setmetatable({}, Block)
HeatConductor.__index = HeatConductor

export type HeatConductor = any

local function notPorted(what: string): never
	error(`HeatConductor: not yet ported ({what})`, 3)
end

function HeatConductor.construct(self: HeatConductor, name: string)
	Block.construct(self, name)
	self.visualMaxHeat = f32(15)
	self.drawer = nil -- new DrawDefault() (world/draw isn't ported)
	self.splitHeat = false

	self.update = true
	self.solid = true
	self.rotate = true
	self.rotateDraw = false
	self.size = 3
	self.noUpdateDisabled = true
end

function HeatConductor.new(name: string): HeatConductor
	local self = setmetatable({}, HeatConductor)
	HeatConductor.construct(self, name)
	return self
end

function HeatConductor.setBars(self: HeatConductor)
	Block.setBars(self)

	self:addBar("heat", function(_entity: any): any
		return notPorted("UI")
	end)
end

function HeatConductor.load(_self: HeatConductor)
	notPorted("drawer")
end

function HeatConductor.drawPlanRegion(_self: HeatConductor, _plan: any, _list: any)
	notPorted("drawer")
end

function HeatConductor.icons(_self: HeatConductor): { any }
	return notPorted("drawer")
end

-- Whether x is a HeatConductor: its class, or a superclass of its class, is HeatConductor.
function HeatConductor.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == HeatConductor then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return HeatConductor
