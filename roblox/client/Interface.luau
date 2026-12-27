--!strict
-- Rodustry: original file (GPL-3.0).
-- Loads what the game's interface is made of, as upstream's ClientLauncher does before anything else: the settings, the
-- texts in the player's language, the atlas, the fonts and the styles. Core.app is there first (HostApplication).
--
--   Interface.files()         the server's files that it and the rest of the start read
--   Interface.prepare()       the settings, the texts and the atlas, and Core.assets for the Launcher, which loads the rest
--
--   Interface.load()          all of it, with nothing in Vars.ui's scene and no game: for a scene alone (DemoScreen)
--   Interface.resize(w, h)    the window's new size
--   Interface.update()        acts and draws the scene: what Screen.frame shows
local LocalizationService = game:GetService("LocalizationService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Faces = require("./Faces")
local Longer = require("./Longer")

local GameFiles = require(ReplicatedStorage:WaitForChild("RodustryShared"):WaitForChild("GameFiles")) :: any

local rodustry = ReplicatedStorage:WaitForChild("Rodustry")
local core, view = rodustry:WaitForChild("core"), rodustry:WaitForChild("view")
local arc, ui = core:WaitForChild("arc"), core:WaitForChild("ui")
local AssetManager = require(arc:WaitForChild("assets"):WaitForChild("AssetManager")) :: any
local Core = require(arc:WaitForChild("Core")) :: any
local Fonts = require(ui:WaitForChild("Fonts")) :: any
local GestureDetector = require(arc:WaitForChild("input"):WaitForChild("GestureDetector")) :: any
local HostFonts = require(view:WaitForChild("HostFonts")) :: any
local Iconc = require(core:WaitForChild("gen"):WaitForChild("Iconc")) :: any
local LanguageDialog = require(ui:WaitForChild("dialogs"):WaitForChild("LanguageDialog")) :: any
local Locale = require(core:WaitForChild("java"):WaitForChild("Locale")) :: any
local Log = require(arc:WaitForChild("util"):WaitForChild("Log")) :: any
local MenuFragment = require(ui:WaitForChild("fragments"):WaitForChild("MenuFragment")) :: any
local OwnName = require(view:WaitForChild("OwnName")) :: any
local Scl = require(arc:WaitForChild("scene"):WaitForChild("ui"):WaitForChild("layout"):WaitForChild("Scl")) :: any
local Sprites = require(view:WaitForChild("Sprites")) :: any
local Time = require(arc:WaitForChild("util"):WaitForChild("Time")) :: any
local UI = require(core:WaitForChild("core"):WaitForChild("UI")) :: any
local Vars = require(core:WaitForChild("Vars")) :: any

-- A pixel here is a point of the phone's, which has two or three of its own to one, and it's those that upstream counts. Its
-- 20 for a finger that hasn't moved yet are 10 points on a phone with two.
local TAP_SCALE = 0.5

local Interface = {}

-- The player's language, which the setting "default" means: Roblox's "pt-br" is Java's pt_BR.
local function locale(): any
	local parts = string.split(LocalizationService.RobloxLocaleId, "-")
	return Locale.new(parts[1], if parts[2] ~= nil then string.upper(parts[2]) else nil)
end

-- What the start reads of the server's files whatever the player does, to be asked for at once (Files.ahead). One after another each
-- would wait for a way to the server and back.
function Interface.files(): { string }
	local parts = string.split(LocalizationService.RobloxLocaleId, "-")
	local out = {
		GameFiles.LIST,
		"locales",
		"sprites/error.png",
		"sprites/block_colors.png",
		"bundles/global.properties",
		"bundles/bundle.properties",
		`bundles/bundle_{parts[1]}.properties`,
	}
	if parts[2] ~= nil then
		table.insert(out, `bundles/bundle_{parts[1]}_{string.upper(parts[2])}.properties`)
	end
	return out
end

-- The settings and the texts. A place that was built without upstream's files has names for texts, "@back".
local function loadSettings()
	Locale.setDefault(locale())
	local list = Core.files:internal("locales")
	if not list:exists() then
		Vars.loadLocales = false
		Vars.loadSettings()
		Log.warn("This place has no texts: run tools/files before it's built.")
		return
	end
	Vars.locales = {}
	for _, code in string.split(list:readString(), "\n") do
		if code ~= "" then
			table.insert(Vars.locales, Locale.new(table.unpack(string.split(code, "_"))))
		end
	end
	table.sort(Vars.locales, function(a, b): boolean
		return string.lower(LanguageDialog.getDisplayName(a)) < string.lower(LanguageDialog.getDisplayName(b))
	end)
	table.insert(Vars.locales, Locale.new("router"))
	Vars.loadSettings()
end

-- What isn't the player's to choose here: their name is Roblox's, and a client can't reach the web, so it lists none of the
-- community's servers. What the join dialog explains by itself on a first visit, IP addresses, a place has none of.
local function settle()
	Core.settings:put("name", Players.LocalPlayer.DisplayName)
	Core.settings:put("communityservers", false)
	Core.settings:put("joininfo", true)
end

-- What comes before the fonts, and all that asks the server for a file. Core.assets is empty. name: the image of the game's name
-- (OwnName.SPRITE, one of Assets), if the place has it.
function Interface.prepare(name: any?)
	-- A frame's length in ticks, as upstream's client has it, or a late one's in a server's game.
	Time.setDeltaProvider(function(): number
		return math.clamp(
			Core.graphics:getDeltaTime() * 60,
			0.0001,
			math.max(Vars.maxDeltaClient, Longer.longest() * 60)
		)
	end)
	UI.loadColors()
	Vars.mobile = Core.app:isMobile()
	loadSettings()
	OwnName.texts(Core.bundle)
	if Vars.mobile then
		-- The setting is a part of this: 100% is what fits a phone.
		Scl.setProduct(Scl.getProduct() * Core.graphics:phoneScale())
		GestureDetector.tapScale = TAP_SCALE
	end
	settle()
	Core.atlas = Sprites.atlas()
	MenuFragment.nameplate = if name ~= nil then OwnName.region(Core.atlas, name.width, name.height) else nil
	MenuFragment.by = OwnName.BY
	Core.assets = AssetManager.new()
	Fonts.generator = HostFonts.generator(Faces.all(Iconc.codeToName))
end

function Interface.load()
	Interface.prepare()
	Fonts.loadDefaultFont()
	Fonts.loadFonts()
	-- There is no thread to load in, so it all happens at once.
	Core.assets:finishLoading()
	Fonts.mergeFontAtlas(Core.atlas)
	Vars.ui = UI.new()
	Vars.ui:loadSync()
end

function Interface.update()
	Vars.ui:update()
end

function Interface.resize(width: number, height: number)
	Vars.ui:resize(width, height)
end

return Interface
