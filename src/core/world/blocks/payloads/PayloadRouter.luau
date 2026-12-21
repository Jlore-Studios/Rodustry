--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/payloads/PayloadRouter.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: partial: the data, the live config and the sortable read; no building or drawing.

-- A payload conveyor that sorts: the block or unit type it is configured
-- with goes straight on (or, with invert, everything else does), and the
-- rest are turned aside.
--
-- The translation: Block.class and UnitType.class, the config keys, are
-- those modules, and the handlers write the building's sorted as upstream's
-- do. canSort's two forms (a Block, a UnitType) are one method, told apart
-- as it runs; its Block form ends at environmentBuildable, which errors
-- until the planets' read lands (Block's header).
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - The building: PayloadRouterBuild, upstream's inner class, comes with
--     the buildings, and with it the turning. Rendering: drawPlanRegion.
local Block = require("../../Block")
local PayloadConveyor = require("./PayloadConveyor")
local Rules = require("../../../game/Rules")
local UnitType = require("../../../type/UnitType")
local Vars = require("../../../Vars")

local PayloadRouter = setmetatable({}, PayloadConveyor)
PayloadRouter.__index = PayloadRouter

export type PayloadRouter = any

local function notPorted(what: string): never
	error(`PayloadRouter: not yet ported ({what})`, 3)
end

function PayloadRouter.construct(self: PayloadRouter, name: string)
	PayloadConveyor.construct(self, name)
	self.invert = false

	self.overRegion = nil

	self.outputsPayload = true
	self.outputFacing = false
	self.configurable = true
	self.clearOnDoubleTap = true

	self:config(Block, function(tile: any, item: any)
		tile.sorted = item
	end)
	self:config(UnitType, function(tile: any, item: any)
		tile.sorted = item
	end)
	self:configClear(function(tile: any)
		tile.sorted = nil
	end)
end

function PayloadRouter.new(name: string): PayloadRouter
	local self = setmetatable({}, PayloadRouter)
	PayloadRouter.construct(self, name)
	return self
end

function PayloadRouter.drawPlanRegion(_self: PayloadRouter, _plan: any, _list: any)
	notPorted("rendering")
end

function PayloadRouter.getPlanConfigs(self: PayloadRouter, options: any)
	options:addSeq(Vars.content:blocks():select(function(b: any): boolean
		return self:canSort(b)
	end))
	options:addSeq(Vars.content:units():select(function(t: any): boolean
		return self:canSort(t)
	end))
end

-- canSort(block) and canSort(unitType): what the sort config may name.
function PayloadRouter.canSort(self: PayloadRouter, x: any): boolean
	if Block.instanceOf(x) then
		local CoreBlock = (require :: any)("../storage/CoreBlock")
		return x:isVisible()
			and x.size <= self.size
			and not CoreBlock.instanceOf(x)
			and not Rules.isBanned(Vars.state.rules, x)
			and x:environmentBuildable()
	elseif UnitType.instanceOf(x) then
		return not x:isHidden() and not x:isBanned() and x:supportsEnv(Vars.state.rules.env)
	end
	error("ClassCastException: not a Block or a UnitType", 2)
end

-- Whether x is a PayloadRouter: its class, or a superclass of its class, is PayloadRouter.
function PayloadRouter.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == PayloadRouter then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return PayloadRouter
