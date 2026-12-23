--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/ui/dialogs/LanguageDialog.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: none.

-- Picks the language, which takes effect at the next start.
local BaseDialog = require("./BaseDialog")
local ButtonGroup = require("../../arc/scene/ui/ButtonGroup")
local Class = require("../../java/Class")
local Core = require("../../arc/Core")
local Locale = require("../../java/Locale")
local Log = require("../../arc/util/Log")
local ObjectMap = require("../../arc/struct/ObjectMap")
local ScrollPane = require("../../arc/scene/ui/ScrollPane")
local Styles = require("../Styles")
local Table = require("../../arc/scene/ui/layout/Table")
local TextButton = require("../../arc/scene/ui/TextButton")
local Vars = require("../../Vars")

local LanguageDialog: any = setmetatable({}, BaseDialog)
LanguageDialog.__index = LanguageDialog
LanguageDialog.__newindex = (BaseDialog :: any).__newindex

export type LanguageDialog = any

-- stylua: ignore
LanguageDialog.displayNames = ObjectMap.of(
	"ca", "Català",
	"id_ID", "Bahasa Indonesia",
	"da", "Dansk",
	"de", "Deutsch",
	"et", "Eesti",
	"en", "English",
	"es", "Español",
	"eu", "Euskara",
	"fil", "Filipino",
	"fr", "Français",
	"it", "Italiano",
	"lt", "Lietuvių",
	"hu", "Magyar",
	"nl", "Nederlands",
	"nl_BE", "Nederlands (België)",
	"pl", "Polski",
	"pt_BR", "Português (Brasil)",
	"pt_PT", "Português (Portugal)",
	"ro", "Română",
	"fi", "Suomi",
	"sv", "Svenska",
	"vi", "Tiếng Việt",
	"tk", "Türkmen dili",
	"tr", "Türkçe",
	"cs", "Čeština",
	"be", "Беларуская",
	"bg", "Български",
	"ru", "Русский",
	"sr", "Српски",
	"uk_UA", "Українська",
	"th", "ไทย",
	"zh_CN", "简体中文",
	"zh_TW", "正體中文",
	"ja", "日本語",
	"ko", "한국어",
	"router", "router"
)

local function setup(self: any)
	local langs = Table.new()
	langs:marginRight(24):marginLeft(24)
	local pane = ScrollPane.new(langs)
	pane:setScrollingDisabled(true, false)

	local group = ButtonGroup.new()

	for _, loc in Vars.locales do
		local button = TextButton.new(LanguageDialog.getDisplayName(loc), Styles.flatTogglet)
		button:clicked(function()
			if self:getLocale():equals(loc) then
				return
			end
			Core.settings:put("locale", loc:toString())
			Log.info("Setting locale: @", { loc:toString() })
			Vars.player.locale = loc:toString()
			Vars.ui:showInfo("@language.restart")
		end)
		langs
			:add(button)
			:group(group)
			:update(function(t: any)
				t:setChecked(loc:equals(self:getLocale()))
			end)
			:size(400, 50)
			:row()
	end

	self.cont:add(pane)
end

function LanguageDialog.construct(self: any)
	BaseDialog.construct(self, "@settings.language")
	self.lastLocale = nil
	self:addCloseButton()
	setup(self)
end

function LanguageDialog.new(): LanguageDialog
	local self = setmetatable({}, LanguageDialog)
	LanguageDialog.construct(self)
	return self
end

function LanguageDialog.getDisplayName(locale: Locale.Locale): string
	local str = string.gsub(locale:toString(), "in_ID", "id_ID")
	return LanguageDialog.displayNames:get(str, str)
end

function LanguageDialog.getLocale(self: LanguageDialog): Locale.Locale
	local loc = Core.settings:getString("locale")

	if loc == "default" then
		self:findClosestLocale()
	end

	if self.lastLocale == nil or self.lastLocale:toString() ~= loc then
		if string.find(loc, "_", 1, true) ~= nil then
			local split = string.split(loc, "_")
			self.lastLocale = Locale.new(split[1], split[2])
		else
			self.lastLocale = Locale.new(loc)
		end
	end

	return self.lastLocale
end

function LanguageDialog.findClosestLocale(_self: LanguageDialog)
	-- check exact locale
	for _, l in Vars.locales do
		if l:equals(Locale.getDefault()) then
			Core.settings:put("locale", l:toString())
			return
		end
	end

	-- find by language
	for _, l in Vars.locales do
		if l:getLanguage() == Locale.getDefault():getLanguage() then
			Core.settings:put("locale", l:toString())
			return
		end
	end

	Core.settings:put("locale", Locale.new("en"):toString())
end

Class.define(LanguageDialog, {
	name = "mindustry.ui.dialogs.LanguageDialog",
	kind = "class",
	super = "mindustry.ui.dialogs.BaseDialog",
	opaque = true,
})

return table.freeze(LanguageDialog) :: any
