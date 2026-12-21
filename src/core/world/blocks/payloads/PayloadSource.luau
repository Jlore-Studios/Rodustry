--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/payloads/PayloadSource.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: partial: the data, the live config and the producible read; no building or drawing.

-- Generic building that produces other buildings (upstream's summary): a
-- sandbox source that makes whichever block or unit it is configured with,
-- for free, and slides it out.
--
-- The translation: Block.class and UnitType.class, the config keys, are
-- those modules, and the handlers swap the building's configured payload
-- out and restart its scale as upstream's do. canProduce's two forms (a
-- Block, a UnitType) are one method, told apart as it runs; its Block form
-- ends at environmentBuildable, which errors until the planets' read
-- lands (Block's header).
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - The building: PayloadSourceBuild, upstream's inner class, comes with
--     the buildings, and with it the making. Rendering: drawPlanRegion.
local Block = require("../../Block")
local PayloadBlock = require("./PayloadBlock")
local Rules = require("../../../game/Rules")
local UnitType = require("../../../type/UnitType")
local Vars = require("../../../Vars")

local PayloadSource = setmetatable({}, PayloadBlock)
PayloadSource.__index = PayloadSource

export type PayloadSource = any

local function notPorted(what: string): never
	error(`PayloadSource: not yet ported ({what})`, 3)
end

function PayloadSource.construct(self: PayloadSource, name: string)
	PayloadBlock.construct(self, name)

	self.size = 3
	self.update = true
	self.outputsPayload = true
	self.hasPower = false
	self.rotate = true
	self.configurable = true
	self.selectionRows = 8
	self.selectionColumns = 8
	--make sure to display large units.
	self.clipSize = 120
	self.noUpdateDisabled = true
	self.clearOnDoubleTap = true
	self.regionRotated1 = 1
	self.acceptsUnitPayloads = false
	self.commandable = true

	self:config(Block, function(build: any, block: any)
		if self:canProduce(block) and build.configBlock ~= block then
			build.configBlock = block
			build.unit = nil
			build.payload = nil
			build.scl = 0
		end
	end)

	self:config(UnitType, function(build: any, unit: any)
		if self:canProduce(unit) and build.unit ~= unit then
			build.unit = unit
			build.configBlock = nil
			build.payload = nil
			build.scl = 0
		end
	end)

	self:configClear(function(build: any)
		build.configBlock = nil
		build.unit = nil
		build.payload = nil
		build.scl = 0
	end)
end

function PayloadSource.new(name: string): PayloadSource
	local self = setmetatable({}, PayloadSource)
	PayloadSource.construct(self, name)
	return self
end

function PayloadSource.getPlanConfigs(self: PayloadSource, options: any)
	options:addSeq(Vars.content:blocks():select(function(b: any): boolean
		return self:canProduce(b)
	end))
	options:addSeq(Vars.content:units():select(function(t: any): boolean
		return self:canProduce(t)
	end))
end

function PayloadSource.icons(self: PayloadSource): { any }
	return { self.region, self.outRegion, self.topRegion }
end

function PayloadSource.drawPlanRegion(_self: PayloadSource, _plan: any, _list: any)
	notPorted("rendering")
end

-- canProduce(block) and canProduce(unitType): what the source may make.
function PayloadSource.canProduce(self: PayloadSource, x: any): boolean
	if Block.instanceOf(x) then
		return not x.removed
			and x:isVisible()
			and x.size < self.size
			and x.allowedInPayloads
			and not Rules.isBanned(Vars.state.rules, x)
			and x:environmentBuildable()
	elseif UnitType.instanceOf(x) then
		return not x.removed and not x:isHidden() and not x:isBanned() and x:supportsEnv(Vars.state.rules.env)
	end
	error("ClassCastException: not a Block or a UnitType", 2)
end

-- Whether x is a PayloadSource: its class, or a superclass of its class, is PayloadSource.
function PayloadSource.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == PayloadSource then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return PayloadSource
