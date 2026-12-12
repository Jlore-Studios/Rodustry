--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/meta/BuildVisibility.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-11. Changes: partial: coreZoneOnly, the launch pads and Rules' next fields need ports to come.

-- Whether a block can be built now: each shared instance holds a condition, which visible() reads.
--
-- The private field visible shares its name with the method visible(), which a Luau table can't: the field is
-- visibleField.
--
-- Partial (port/status.json), each missing path erroring "not yet ported": coreZoneOnly asks the block indexer
-- (Vars.indexer), legacyLaunchPadOnly and notLegacyLaunchPadOnly ask the campaign's planet (GameState.getPlanet),
-- and sandboxOnly, worldProcessorOnly, lightingOnly and notLegacyLaunchPadOnly ask Rules' next fields
-- (infiniteResources, allowEditWorldProcessors, lighting).
local Vars = require("../../Vars")

local BuildVisibility = {}
BuildVisibility.__index = BuildVisibility

export type BuildVisibility = typeof(setmetatable({} :: { visibleField: () -> boolean }, BuildVisibility))

local function notPorted(what: string): never
	error(`BuildVisibility: not yet ported ({what})`, 3)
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

-- A Rules field the port doesn't have yet (Rules is partial): Java always has it.
local function ruleField(name: string): any
	local found = state().rules[name]
	if found == nil then
		return notPorted("Rules." .. name)
	end
	return found
end

-- The campaign's planet: GameState.getPlanet, which needs Planet.
local function planet(): any
	return notPorted("GameState.getPlanet")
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
	return notPorted("BlockIndexer")
end)
BuildVisibility.worldProcessorOnly = BuildVisibility.new(function()
	return state().rules.editor or ruleField("allowEditWorldProcessors")
end)
BuildVisibility.sandboxOnly = BuildVisibility.new(function()
	return state() == nil or ruleField("infiniteResources")
end)
BuildVisibility.campaignOnly = BuildVisibility.new(function()
	return state() == nil or state():isCampaign() or not state():isGame()
end)
BuildVisibility.legacyLaunchPadOnly = BuildVisibility.new(function()
	local Blocks = (require :: any)("../../content/Blocks")
	return (state() == nil or state():isCampaign() and planet().campaignRules.legacyLaunchPads)
		and Blocks.advancedLaunchPad ~= nil
		and Blocks.advancedLaunchPad:isUnlocked()
end)
BuildVisibility.notLegacyLaunchPadOnly = BuildVisibility.new(function()
	return state() == nil
		or not state():isGame()
		or ruleField("infiniteResources")
		or state():isCampaign() and not planet().campaignRules.legacyLaunchPads
end)
BuildVisibility.lightingOnly = BuildVisibility.new(function()
	return state() == nil
		or ruleField("lighting")
		or state():isCampaign()
		or not state():isGame()
		or ruleField("infiniteResources")
end)
BuildVisibility.fogOnly = BuildVisibility.new(function()
	return state() == nil or state().rules.fog or state().rules.editor or not state():isGame()
end)

return BuildVisibility
