--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/ctype/UnlockableContent.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-11. Changes: unlocked() is isUnlocked, as the field has the name; what is saved needs a host's Core.settings.

-- Content that the tech tree can unlock and the core database shows.
--
-- What differs without a host:
--   - Settings: with no Core.settings, which a host makes, unlock, quietUnlock and clearUnlock error where they would
--     save what is unlocked, and unlocked starts false, as in Java.
--   - Emoji: Fonts' maps hold nothing until a host loads them (Fonts.loadContentIcons, or loadContentIconsHeadless for a
--     server), so before that emoji() is "", hasEmoji() false and emojiChar() 0, as Java's empty maps answer.
local Core = require("../arc/Core")
local Events = require("../arc/Events")
local EventType = require("../game/EventType")
local Fonts = require("../ui/Fonts")
local MappableContent = require("./MappableContent")
local ObjectSet = require("../arc/struct/ObjectSet")
local Seq = require("../arc/struct/Seq")
local Stats = require("../world/meta/Stats")
local TextureAtlas = require("../arc/graphics/g2d/TextureAtlas")
local Vars = require("../Vars")

local UnlockableContent = setmetatable({}, MappableContent)
UnlockableContent.__index = UnlockableContent

export type UnlockableContent = any

local function notPorted(what: string): never
	error(`UnlockableContent: not yet ported ({what})`, 3)
end

function UnlockableContent.construct(self: UnlockableContent, name: string)
	MappableContent.construct(self, name)
	self.stats = Stats.new()
	-- Localized, formal name. Never nil. Set to internal name if not found in bundle.
	local key = `{self:getContentType().name}.{self.name}`
	local bundle: any = Core.bundle
	self.localizedName = bundle:get(key .. ".name", self.name)
	-- Localized description & details. May be nil.
	self.description = bundle:getOrNull(key .. ".description")
	self.details = bundle:getOrNull(key .. ".details")
	self.credit = bundle:getOrNull(key .. ".credit")
	-- Whether this content is always unlocked in the tech tree.
	self.alwaysUnlocked = false
	-- Whether to show the description in the research dialog preview.
	self.inlineDescription = true
	-- Whether details are hidden in custom games if this hasn't been unlocked in campaign mode.
	self.hideDetails = true
	-- Whether this is hidden from the Core Database.
	self.hideDatabase = false
	-- If false, all icon generation is disabled for this content; createIcons is not called.
	self.generateIcons = true
	-- How big the content appears in certain selection menus
	self.selectionSize = 24
	-- Override for the full icon. Useful for mod content with duplicate icons. Overrides any other full icon.
	self.fullOverride = ""
	-- If true, this content will appear in all database tabs.
	self.allDatabaseTabs = false
	-- Planets that this content is made for. If empty, a planet is decided based on item requirements. Currently,
	-- this is only meaningful for blocks.
	self.shownPlanets = ObjectSet.new()
	-- Content - usually a planet - that dictates which database tab(s) this content will appear in. If nothing is
	-- defined, it will use the values in shownPlanets. If shownPlanets is also empty, it will use Serpulo as the
	-- "default" tab.
	self.databaseTabs = ObjectSet.new()
	-- Content category: the primary category of content classification in core database ("block", "liquid", "unit").
	-- Uses getContentType().name as a fallback when the value is nil or empty.
	self.databaseCategory = nil
	-- Category tags: the secondary category in the core database ("turret", "wall"). Uses "default" as a fallback
	-- when the value is nil or empty. When using "default", no extra tag label is displayed.
	self.databaseTag = nil
	-- The tech tree node for this content, if applicable. Nil if not part of a tech tree.
	self.techNode = nil
	-- Tech nodes for all trees that this content is part of.
	self.techNodes = Seq.new()
	-- Unlock state. Loaded from settings. Do not modify outside the constructor.
	self.unlocked = Core.settings ~= nil and Core.settings:getBool(name .. "-unlocked", false)
end

function UnlockableContent.postInit(self: UnlockableContent)
	MappableContent.postInit(self)
	if self.databaseCategory == nil or self.databaseCategory == "" then
		self.databaseCategory = self:getContentType().name
	end
	if self.databaseTag == nil or self.databaseTag == "" then
		self.databaseTag = "default"
	end
	self.databaseTabs:addAll(self.shownPlanets)
end

function UnlockableContent.isBanned(_self: UnlockableContent): boolean
	return false
end

local planetsModule: any = nil

function UnlockableContent.isOnPlanet(self: UnlockableContent, planet: any): boolean
	-- Planets is required here, on use: its holder loads through ContentData, which loads this class's kin.
	if planetsModule == nil then
		planetsModule = (require :: any)("../content/Planets")
	end
	local Planets = planetsModule
	return planet == nil or planet == Planets.sun or self.shownPlanets:isEmpty() or self.shownPlanets:contains(planet)
end

function UnlockableContent.loadIcon(self: UnlockableContent)
	local atlas = Core.atlas
	local typed = `{self:getContentType().name}-{self.name}`
	self.fullIcon = atlas:find(
		self.fullOverride or "",
		atlas:find(
			typed .. "-full",
			atlas:find(self.name .. "-full", atlas:find(self.name, atlas:find(typed, atlas:find(self.name .. "1"))))
		)
	)

	self.uiIcon = atlas:find(typed .. "-ui", self.fullIcon)
end

function UnlockableContent.getLogicId(self: UnlockableContent): number
	return Vars.logicVars:lookupLogicId(self)
end

function UnlockableContent.emoji(self: UnlockableContent): string
	return Fonts.getUnicodeStr(self.name)
end

function UnlockableContent.emojiChar(self: UnlockableContent): number
	return Fonts.getUnicode(self.name)
end

function UnlockableContent.hasEmoji(self: UnlockableContent): boolean
	return Fonts.hasUnicodeStr(self.name)
end

function UnlockableContent.displayDescription(self: UnlockableContent): string
	local mod = self.minfo.mod
	return if mod == nil or self:isPatchContent()
		then self.description
		else `{self.description}\n{Core.bundle:format("mod.display", { mod.meta.displayName })}`
end

function UnlockableContent.afterPatch(self: UnlockableContent)
	MappableContent.afterPatch(self)
	-- reset stats
	self.stats = Stats.new()
end

function UnlockableContent.checkStats(self: UnlockableContent)
	self:computeStats()
end

-- Initializes stats on demand. Called every time the block stats are shown.
function UnlockableContent.setStats(_self: UnlockableContent) end

function UnlockableContent.computeStats(self: UnlockableContent): any
	self.stats = Stats.new()
	self:setStats()
	return self.stats
end

-- Display any extra info after details.
function UnlockableContent.displayExtra(_self: UnlockableContent, _table: any) end

-- Generate any special icons for this content. Called synchronously. No regions are loaded at this point; grab pixmaps
-- from the packer.
function UnlockableContent.createIcons(_self: UnlockableContent, _packer: any) end

-- Java's two: makeOutline(page, packer, region, makeNew, outlineColor, outlineRadius, padding?), of a PageType, puts the
-- region with an outline in its own place, or beside it as "-outline". makeOutline(packer, region, name, outlineColor,
-- outlineRadius?) puts it under a name, with a radius of 4 without one.
function UnlockableContent.makeOutline(
	_self: UnlockableContent,
	a: any,
	b: any,
	c: any,
	d: any,
	outlineColor: any?,
	outlineRadius: number?,
	padding: number?
)
	local Drawf: any = (require :: any)("../graphics/Drawf")
	local MultiPacker: any = (require :: any)("../graphics/MultiPacker")
	local Pixmaps: any = (require :: any)("../arc/graphics/Pixmaps")
	local page, packer, region, name, color, radius = a, b, c, nil, outlineColor, outlineRadius
	if a.packers ~= nil then
		page, packer, region, name, color, radius = MultiPacker.PageType.main, a, b, c, d, (outlineColor or 4) :: any
		if not region:found() then
			return
		end
	else
		if region == nil or not TextureAtlas.AtlasRegion.instanceOf(region) or not region:found() then
			return
		end
		name = region.name
		if d then
			name ..= "-outline"
			if packer:has(name) then
				return
			end
		end
	end
	if packer:registerOutlined(name) then
		local result = Pixmaps.outline(packer:get(region), color, radius, padding or 0)
		Drawf.checkBleed(result)
		packer:add(page, name, result)
		result:dispose()
	end
end

-- Items needed to research this content.
function UnlockableContent.researchRequirements(_self: UnlockableContent): { any }
	return {}
end

-- Iterates through any implicit dependencies of this content. For blocks, this would be the items required to build
-- it.
function UnlockableContent.getDependencies(_self: UnlockableContent, _cons: (any) -> ()) end

-- Called when this content is unlocked. Use this to unlock other related content.
function UnlockableContent.onUnlock(_self: UnlockableContent) end

-- Whether this content is always hidden in the content database dialog.
function UnlockableContent.isHidden(_self: UnlockableContent): boolean
	return false
end

-- Whether to show a notification toast when this is unlocked.
function UnlockableContent.showUnlock(_self: UnlockableContent): boolean
	return true
end

function UnlockableContent.logicVisible(self: UnlockableContent): boolean
	return not self:isHidden()
end

-- Saves whether this is unlocked. Without Core.settings, which a host makes, it errors.
local function save(self: UnlockableContent, unlocked: boolean)
	if Core.settings == nil then
		notPorted("settings")
	end
	self.unlocked = unlocked
	Core.settings:put(self.name .. "-unlocked", unlocked)
end

-- Makes this piece of content unlocked; if it already unlocked, nothing happens.
function UnlockableContent.unlock(self: UnlockableContent)
	if not self.unlocked and not self.alwaysUnlocked then
		save(self, true)

		self:onUnlock()
		Events.fire(EventType.UnlockEvent.new(self))
	end
end

-- Unlocks this content, but does not fire any events.
function UnlockableContent.quietUnlock(self: UnlockableContent)
	if not self:isUnlocked() then
		save(self, true)
	end
end

-- Whether the player is in someone else's game: what the host has researched counts there. There may be no network yet.
local function isClient(): boolean
	local net: any = Vars.net
	return net ~= nil and net:client()
end

function UnlockableContent.unlockedNowHost(self: UnlockableContent): boolean
	return not Vars.state:isCampaign() or self:unlockedHost()
end

-- In multiplayer, whether this is unlocked for the host player, otherwise, whether it is unlocked for the local
-- player (same as unlocked()).
function UnlockableContent.unlockedHost(self: UnlockableContent): boolean
	return self.alwaysUnlocked or (if isClient() then Vars.state.rules.researched:contains(self) else self.unlocked)
end

-- Whether this content is unlocked, or the player is in a custom (non-campaign) game.
function UnlockableContent.unlockedNow(self: UnlockableContent): boolean
	return self:isUnlocked() or not Vars.state:isCampaign()
end

-- Java's unlocked(), renamed since the unlocked field shares its name.
function UnlockableContent.isUnlocked(self: UnlockableContent): boolean
	return self.unlocked or self.alwaysUnlocked or (isClient() and Vars.state.rules.researched:contains(self))
end

-- Locks this content again.
function UnlockableContent.clearUnlock(self: UnlockableContent)
	if self.unlocked then
		save(self, false)
	end
end

function UnlockableContent.locked(self: UnlockableContent): boolean
	return not self:isUnlocked()
end

return UnlockableContent
