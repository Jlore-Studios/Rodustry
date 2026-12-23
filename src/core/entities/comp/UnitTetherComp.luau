--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/comp/UnitTetherComp.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the comp as a mixin.

-- A unit that lives only as long as the unit that made it.
local Call = require("../../gen/Call")
local Groups = require("../../gen/Groups")
local UnitComp = require("./UnitComp")

local UnitTetherComp = {}

export type Fields = {
	--spawner unit cannot be read directly for technical reasons.
	spawner: any,
	spawnerUnitId: number,
}

UnitTetherComp.fields = {
	spawnerUnitId = -1,
}

UnitTetherComp.component = {
	name = "UnitTetherComp",
	depends = { UnitComp } :: { any },
	nulls = { "spawner" },
}

function UnitTetherComp.afterRead(entity: any)
	if entity.spawnerUnitId ~= -1 then
		entity.spawner = Groups.unit:getByID(entity.spawnerUnitId)
	end
	entity.spawnerUnitId = -1
end

UnitTetherComp.afterSync = UnitTetherComp.afterRead

function UnitTetherComp.update(entity: any)
	local spawner = entity.spawner
	if spawner == nil or not spawner:isValid() or spawner.team ~= entity.team then
		Call.unitDespawn(entity)
	else
		entity.spawnerUnitId = spawner.id
	end
end

return UnitTetherComp
