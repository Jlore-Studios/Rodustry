--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/comp/TeamComp.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-12. Changes: partial: the team field and its readers; inFogTo waits for fogControl.

-- An entity's team (docs/ENTITY_COMPONENTS.md): the team field, defaulting to derelict as upstream's does, with its
-- readers. inFogTo() reads Vars.fogControl, which isn't ported yet, and errors past its same-team term.
local PosComp = require("./PosComp")
local Team = require("../../game/Team")
local lazy = require("../../java/lazy")

-- Vars, on first use: requiring it at load would run before the game state exists.
local vars = lazy(function(): any
	return (require :: any)("../../Vars")
end)

local TeamComp = {}

export type Fields = {
	team: Team.Team,
}

TeamComp.fields = {
	team = Team.derelict,
} :: Fields

TeamComp.component = {
	name = "TeamComp",
	depends = { PosComp } :: { any },
}

local function notPorted(what: string): never
	error(`TeamComp: not yet ported ({what})`, 3)
end

function TeamComp.cheating(entity: any): boolean
	return entity.team:rules().cheat
end

-- Whether the center of this entity is visible to the viewing team.
function TeamComp.inFogTo(entity: any, viewer: any): boolean
	if entity.team == viewer then
		return false
	end
	local fogControl = vars().fogControl
	if fogControl == nil then
		return notPorted("fogControl")
	end
	return not fogControl:isVisible(viewer, entity.x, entity.y)
end

function TeamComp.core(entity: any): any
	return entity.team:core()
end

function TeamComp.closestCore(entity: any): any
	return vars().state.teams:closestCore(entity.x, entity.y, entity.team)
end

function TeamComp.closestEnemyCore(entity: any): any
	return vars().state.teams:closestEnemyCore(entity.x, entity.y, entity.team)
end

return TeamComp
