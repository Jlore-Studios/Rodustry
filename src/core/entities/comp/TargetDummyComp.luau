--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/comp/TargetDummyComp.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the comp as a mixin.

-- The unit a target dummy block puts up: damage goes to the block's count, not its health.
local Building = require("../Building")
local Call = require("../../gen/Call")
local HealthComp = require("./HealthComp")
local UnitComp = require("./UnitComp")

local TargetDummyComp = {}

TargetDummyComp.fields = {}

TargetDummyComp.component = {
	name = "TargetDummyComp",
	depends = { UnitComp, HealthComp } :: { any },
	nulls = { "building" },
	replace = { rawDamage = true, canLand = true },
}

function TargetDummyComp.update(entity: any)
	local building = entity.building
	if building == nil or (not building:isPayload() and not building:isValid()) then
		Call.unitDespawn(entity) --Don't despawn even if the building is on another team
	end
end

function TargetDummyComp.rawDamage(entity: any, amount: number)
	local TargetDummy = (require :: any)("../../world/blocks/defense/TargetDummy")
	if TargetDummy.TargetDummyBuild == nil then
		error("TargetDummyComp: not yet ported (TargetDummyBuild)", 2)
	end
	local building = entity.building
	if building ~= nil and Building.instanceOf(building, TargetDummy.TargetDummyBuild) then
		building:dummyHit(amount)
	end
end

function TargetDummyComp.canLand(_entity: any): boolean
	--dummies should always respect the boost config even when the landing area is obstructed (usually by other dummies)
	return true
end

return TargetDummyComp
