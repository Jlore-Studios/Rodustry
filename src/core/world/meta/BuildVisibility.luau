--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/meta/BuildVisibility.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-11. Changes: the private field visible is visibleField.

-- Whether a block can be built now: each shared instance holds a condition, which visible() reads.
--
-- The private field visible shares its name with the method visible(), which a Luau table can't: the field is
-- visibleField.
--
-- Vars.initWorld() makes Vars.indexer: in a game without a world, coreZoneOnly errors.
local Vars = require("../../Vars")

local BuildVisibility = {}
BuildVisibility.__index = BuildVisibility

export type BuildVisibility = typeof(setmetatable({} :: { visibleField: () -> boolean }, BuildVisibility))

-- For a global of Vars that the host hasn't made.
local function missing(what: string): never
	error(`BuildVisibility: {what} isn't set`, 3)
end

function BuildVisibility.new(visible: () -> boolean): BuildVisibility
	return setmetatable({ visibleField = visible }, BuildVisibility)
end

function BuildVisibility.visible(self: BuildVisibility): boolean
	return self.visibleField()
end

-- Vars.state, which upstream's conditions read (and which they allow to be null).
local function state(): any
	return Vars.state
end

BuildVisibility.hidden = BuildVisibility.new(function()
	return false
end)
BuildVisibility.shown = BuildVisibility.new(function()
	return true
end)
BuildVisibility.debugOnly = BuildVisibility.new(function()
	return false
end)
BuildVisibility.editorOnly = BuildVisibility.new(function()
	return state().rules.editor
end)
BuildVisibility.coreZoneOnly = BuildVisibility.new(function()
	local indexer = Vars.indexer
	if indexer == nil then
		return missing("Vars.indexer")
	end
	local Blocks = (require :: any)("../../content/Blocks")
	return indexer:isBlockPresent(Blocks.coreZone) or not state():isGame()
end)
BuildVisibility.worldProcessorOnly = BuildVisibility.new(function()
	return state().rules.editor or state().rules.allowEditWorldProcessors
end)
BuildVisibility.sandboxOnly = BuildVisibility.new(function()
	return state() == nil or state().rules.infiniteResources
end)
BuildVisibility.campaignOnly = BuildVisibility.new(function()
	return state() == nil or state():isCampaign() or not state():isGame()
end)
BuildVisibility.legacyLaunchPadOnly = BuildVisibility.new(function()
	local Blocks = (require :: any)("../../content/Blocks")
	return (state() == nil or state():isCampaign() and state():getPlanet().campaignRules.legacyLaunchPads)
		and Blocks.advancedLaunchPad ~= nil
		and Blocks.advancedLaunchPad:isUnlocked()
end)
BuildVisibility.notLegacyLaunchPadOnly = BuildVisibility.new(function()
	return state() == nil
		or not state():isGame()
		or state().rules.infiniteResources
		or state():isCampaign() and not state():getPlanet().campaignRules.legacyLaunchPads
end)
BuildVisibility.lightingOnly = BuildVisibility.new(function()
	return state() == nil
		or state().rules.lighting
		or state():isCampaign()
		or not state():isGame()
		or state().rules.infiniteResources
end)
BuildVisibility.fogOnly = BuildVisibility.new(function()
	return state() == nil or state().rules.fog or state().rules.editor or not state():isGame()
end)

return BuildVisibility
