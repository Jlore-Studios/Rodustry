--!strict
-- Rodustry: original file (GPL-3.0).
-- A campaign as the game's content has it: what is unlocked and paid for, each planet's rules and statistics, and each
-- sector's info. Upstream keeps all of it in Core.settings, reads it from there once, as the content is made, and writes
-- it back as it changes. A server that plays one campaign after another, and a player who goes to a campaign on a server and
-- comes back to their own, have the content read it again.
local CampaignRules: any = require("../core/game/CampaignRules")
local ContentType = require("../core/ctype/ContentType")
local Core: any = require("../core/arc/Core")
local TechTree: any = require("../core/content/TechTree")
local Vars: any = require("../core/Vars")

local CampaignContent = {}

-- The keys that hold a campaign: UnlockableContent's, TechNode's, Sector's, Planet's, Universe's and Saves'.
local EXACT = { utimei = true, turn = true, ["last-sector-save"] = true, ["launch-resources-seq"] = true }
local KEYS = {
	"%-unlocked$",
	"^req%-",
	"%-s%-%d+%-info$",
	"%-campaign%-rules$",
	"%-campaign%-stats$",
	"%-last%-sector$",
	"^save%-sector%-",
}

-- Whether a setting is a part of a campaign.
function CampaignContent.isKey(key: string): boolean
	if EXACT[key] then
		return true
	end
	for _, pattern in KEYS do
		if string.find(key, pattern) ~= nil then
			return true
		end
	end
	return false
end

-- Whether it is a sector's info.
function CampaignContent.isInfo(key: string): boolean
	return string.find(key, "%-s%-%d+%-info$") ~= nil
end

-- Calls run with all content that can be unlocked.
function CampaignContent.unlockable(run: (content: any) -> ())
	for _, kind in ContentType.all do
		for _, content in Vars.content:getBy(kind) do
			if content.clearUnlock ~= nil then
				run(content)
			end
		end
	end
end

local function unlockedKey(content: any): string
	return content.name .. "-unlocked"
end
CampaignContent.unlockedKey = unlockedKey

local function rulesKey(planet: any): string
	return planet.name .. "-campaign-rules"
end

local function statsKey(planet: any): string
	return planet.name .. "-campaign-stats"
end

-- Planet.getLastSector()'s, which it reads each time.
local function lastKey(planet: any): string
	return planet.name .. "-last-sector"
end

local function infoKey(sector: any): string
	return `{sector.planet.name}-s-{sector.id}-info`
end
CampaignContent.infoKey = infoKey

local function requirementKey(node: any, item: any): string
	return `req-{node.content.name}-{item.name}`
end

-- A planet's rules before anyone has changed them.
function CampaignContent.newRules(planet: any): any
	local rules = CampaignRules.new()
	planet:applyDefaultRules(rules)
	return rules
end

-- A planet's rules as Core.settings has them.
function CampaignContent.rulesOf(planet: any): any
	return Core.settings:getJson(rulesKey(planet), CampaignRules, function(): any
		return CampaignContent.newRules(planet)
	end)
end

-- The settings of a campaign's that its owner's screens show: those of the content that `allowed` lets through, of these
-- planets and of the tech trees' nodes that inTree says are theirs.
function CampaignContent.keys(
	planets: { any },
	allowed: (content: any) -> boolean,
	inTree: (node: any) -> boolean
): { string }
	local out: { string }, seen: { [string]: boolean } = {}, {}
	local function add(key: string)
		if not seen[key] then
			seen[key] = true
			table.insert(out, key)
		end
	end
	CampaignContent.unlockable(function(content: any)
		if allowed(content) then
			add(unlockedKey(content))
		end
	end)
	for _, node in TechTree.all do
		if inTree(node) then
			for _, stack in node.requirements do
				add(requirementKey(node, stack.item))
			end
		end
	end
	for _, planet in planets do
		add(rulesKey(planet))
		add(statsKey(planet))
		add(lastKey(planet))
		for _, sector in planet.sectors do
			add(infoKey(sector))
		end
	end
	return out
end

-- Has the content read Core.settings again: what is unlocked, of what `allowed` lets through, what is paid for, the
-- planets' rules and statistics, and each sector's info. With changed, only what those settings are of.
function CampaignContent.read(allowed: (content: any) -> boolean, changed: { [string]: boolean }?)
	local function due(key: string): boolean
		return changed == nil or changed[key] == true
	end
	CampaignContent.unlockable(function(content: any)
		local key = unlockedKey(content)
		if due(key) then
			content.unlocked = Core.settings:getBool(key, false) and allowed(content)
		end
	end)
	for _, node in TechTree.all do
		for _, stack in node.requirements do
			if due(requirementKey(node, stack.item)) then
				node:setupRequirements(node.requirements)
				break
			end
		end
	end
	for _, planet in Vars.content:planets() do
		if due(rulesKey(planet)) then
			planet.campaignRules = CampaignContent.newRules(planet)
			planet:loadRules()
		end
		if due(statsKey(planet)) then
			planet:loadStats()
		end
		local any = false
		for _, sector in planet.sectors do
			if due(infoKey(sector)) then
				sector:loadInfo()
				any = true
			end
		end
		if any and planet.generator ~= nil then
			planet:updateBaseCoverage()
		end
	end
end

return table.freeze(CampaignContent)
