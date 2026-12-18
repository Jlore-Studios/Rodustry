--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/defense/TargetDummy.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: partial: the data, the config registration and the dps bar's slot; no building, unit or drawing.

-- Tethers an invulnerable dummy unit and reports the damage per second it takes: a DPS meter for
-- testing turrets.
--
-- The translation:
--   - int[].class, the config key, is Block.INT_ARRAY (Block's header). The config is a Luau array:
--     Java's config[0] to config[4] are config[1] to config[5]. A config of any other length is
--     ignored, upstream's rule.
--   - The static maxDummySize is a module field, as statics are.
--   - unitType reads UnitTypes.dummy at construction, upstream's field initializer: a hand-made
--     dummy before a content build has none, as Door's effects read Fx the same way.
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - The building: TargetDummyBuild comes with the buildings and the units (M9). The config
--     handler only writes the building's fields (and asks it for dummyTeam), so it is live now;
--     the dps bar reads the building and errors until the UI lands, as every bar does, while
--     setBars still stores it and takes the health bar away.
--   - Rendering: drawDefaultPlanRegion and the tether and preview regions, which stay nil. icons
--     still hands back the preview region, upstream's one icon.
local Block = require("../../Block")
local Mathf = require("../../../arc/math/Mathf")
local Num = require("../../../java/Num")
local Team = require("../../../game/Team")
local UnitTypes = require("../../../content/UnitTypes")
local Vars = require("../../../Vars")

local f32 = Num.f32

local TargetDummy = setmetatable({}, Block)
TargetDummy.__index = TargetDummy

export type TargetDummy = any

TargetDummy.maxDummySize = 30

local function notPorted(what: string): never
	error(`TargetDummy: not yet ported ({what})`, 3)
end

function TargetDummy.construct(self: TargetDummy, name: string)
	Block.construct(self, name)
	self.dpsUpdateTime = self.timers
	self.timers += 1
	self.unitType = UnitTypes.dummy
	self.pullScale = f32(0.33)
	self.emptyStr = "---"
	self.tetherEnd = nil
	self.tether = nil
	self.previewRegion = nil

	self.update = true
	self.alwaysUpdateInUnits = true
	self.configurable = true
	self.logicConfigurable = true
	self.underBullets = true
	self.targetable = false
	self.allowedInPayloads = false
	self.canOverdrive = false
	self.saveConfig = true

	self:config(Block.INT_ARRAY, function(tile: any, config: { number })
		if #config ~= 5 then --invalid, must have 5 values exactly
			return
		end
		tile.unitTeam = tile.team
		if config[1] == 1 then
			tile.unitTeam = Team.get(tile:dummyTeam())
		end
		tile.boosting = config[2] == 1
		tile.unitArmor = Mathf.clampInt(config[3], 0, 100000)
		tile.resetTime = config[4]
		tile.dummySize =
			Mathf.clamp(Num.intBitsToFloat(config[5]), f32(0.1), f32(TargetDummy.maxDummySize * Vars.tilesize))
		if tile.dummySize ~= tile.dummySize or tile.dummySize == math.huge or tile.dummySize == -math.huge then
			tile.dummySize = 8
		end
	end)
end

function TargetDummy.new(name: string): TargetDummy
	local self = setmetatable({}, TargetDummy)
	TargetDummy.construct(self, name)
	return self
end

function TargetDummy.icons(self: TargetDummy): { any }
	return { self.previewRegion }
end

function TargetDummy.setBars(self: TargetDummy)
	Block.setBars(self)
	self:removeBar("health")

	self:addBar("dps", function(_entity: any): any
		return notPorted("UI")
	end)
end

function TargetDummy.drawDefaultPlanRegion(_self: TargetDummy, _plan: any, _list: any)
	notPorted("rendering")
end

-- Whether x is a TargetDummy: its class, or a superclass of its class, is TargetDummy.
function TargetDummy.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == TargetDummy then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return TargetDummy
