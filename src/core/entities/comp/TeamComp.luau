--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/comp/TeamComp.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-12. Changes: partial: the team field and its readers; Teams and fogControl wait for M4.

-- An entity's team (docs/ENTITY_COMPONENTS.md): the team field, defaulting to derelict as upstream's does, with its
-- readers. cheating() reads Team.rules() and core() reads Team.data(), so both error until ItemModule and Teams are
-- ported; inFogTo() reads fogControl and closestCore()/closestEnemyCore() read state.teams, which wait for M4.
local Team = require("../../game/Team")

local TeamComp = {}

export type Fields = {
	team: Team.Team,
}

TeamComp.fields = {
	team = Team.derelict,
} :: Fields

local function notPorted(what: string): never
	error(`TeamComp: not yet ported ({what})`, 3)
end

function TeamComp.cheating(entity: any): boolean
	return entity.team:rules().cheat
end

function TeamComp.inFogTo(_entity: any, _viewer: any): boolean
	return notPorted("fogControl")
end

function TeamComp.core(entity: any): any
	return entity.team:core()
end

function TeamComp.closestCore(_entity: any): any
	return notPorted("Teams")
end

function TeamComp.closestEnemyCore(_entity: any): any
	return notPorted("Teams")
end

return TeamComp
