--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/mod/ModListing.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: partial: getMatchingRelease waits for ModsDialog.

-- Mod listing as a data class.
--
-- Not yet ported: ModsDialog, whose rules for a version getMatchingRelease follows (the ui lane).
local Class = require("../java/Class")

local ModListing = {}
ModListing.__index = ModListing

local ModRelease = {}
ModRelease.__index = ModRelease
ModListing.ModRelease = ModRelease

type ReleaseFields = {
	-- Github release ID ($API/releases/$ID)
	id: string,
	-- Actual mod version string in release's mod.json
	version: string,
}
export type ModRelease = typeof(setmetatable({} :: ReleaseFields, ModRelease))

type Fields = {
	repo: string?,
	name: string?,
	internalName: string?,
	author: string?,
	lastUpdated: string?,
	description: string?,
	minGameVersion: string?,
	version: string?,
	iconHash: string,
	hasScripts: boolean,
	hasJava: boolean,
	iosCompatible: boolean,
	legacyCompatible: boolean,
	hasIcon: boolean,
	-- game build -> release ID + mod version
	releases: any?,
	tags: { string },
	stars: number,
}
export type ModListing = typeof(setmetatable({} :: Fields, ModListing))

function ModRelease.new(): ModRelease
	return setmetatable({ id = "", version = "" }, ModRelease)
end

function ModRelease.toString(self: ModRelease): string
	return `ModRelease\{id='{self.id}', version='{self.version}'}`
end

ModRelease.__tostring = ModRelease.toString

function ModListing.new(): ModListing
	return setmetatable(
		{
			repo = nil,
			name = nil,
			internalName = nil,
			author = nil,
			lastUpdated = nil,
			description = nil,
			minGameVersion = nil,
			version = nil,
			iconHash = "",
			hasScripts = false,
			hasJava = false,
			iosCompatible = false,
			legacyCompatible = false,
			hasIcon = false,
			releases = nil,
			tags = {},
			stars = 0,
		} :: Fields,
		ModListing
	)
end

-- A string in Java's concatenation.
local function text(s: string?): string
	return s or "null"
end

function ModListing.toString(self: ModListing): string
	return "ModListing{"
		.. `repo='{text(self.repo)}'`
		.. `, name='{text(self.name)}'`
		.. `, internalName='{text(self.internalName)}'`
		.. `, author='{text(self.author)}'`
		.. `, lastUpdated='{text(self.lastUpdated)}'`
		.. `, description='{text(self.description)}'`
		.. `, minGameVersion='{text(self.minGameVersion)}'`
		.. `, hasScripts={self.hasScripts}`
		.. `, hasJava={self.hasJava}`
		.. `, stars={self.stars}`
		.. "}"
end

ModListing.__tostring = ModListing.toString

-- The specific release that matches the current game version, or nil if no specific match is found (i.e. /latest should
-- be used).
function ModListing.getMatchingRelease(self: ModListing): ModRelease?
	if self.releases == nil then
		return nil
	end
	local ModsDialog = Class.moduleOf("mindustry.ui.dialogs.ModsDialog")
	if ModsDialog == nil then
		error("ModListing: not yet ported (ModsDialog)", 2)
	end
	for _, entry in self.releases do
		if ModsDialog.matchesGameVersion(ModsDialog.parseVersion(entry.key)) then
			return entry.value
		end
	end
	return nil
end

return ModListing
