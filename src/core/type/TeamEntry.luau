--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/type/TeamEntry.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: TeamEntry(Team) is newTeam.

-- This class is only for displaying team lore in the content database.
local ContentType = require("../ctype/ContentType")
local Team = require("../game/Team")
local UnlockableContent = require("../ctype/UnlockableContent")

local TeamEntry = setmetatable({}, UnlockableContent)
TeamEntry.__index = TeamEntry

export type TeamEntry = any

function TeamEntry.new(name: string, team: Team.Team): TeamEntry
	local self = setmetatable({}, TeamEntry) :: any
	UnlockableContent.construct(self, name)
	self.team = team
	return self
end

function TeamEntry.newTeam(team: Team.Team): TeamEntry
	return TeamEntry.new(team.name, team)
end

function TeamEntry.displayExtra(self: TeamEntry, t: any)
	t:add(`@team.{self.name}.log`):pad(6):padTop(20):width(400):wrap():fillX()
end

function TeamEntry.getContentType(_self: TeamEntry): ContentType.ContentType
	return ContentType.team
end

return TeamEntry
