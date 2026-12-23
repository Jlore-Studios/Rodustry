--!strict
-- Rodustry: original file (GPL-3.0).
-- Loads what the game's interface is made of, as upstream's ClientLauncher does before anything else: the atlas, the
-- fonts, the styles and an empty scene. Core.app is there first (HostApplication).
--
--   Interface.load()          Vars.ui, with nothing in its scene
--   Interface.resize(w, h)    the window's new size
--   Interface.update()        acts and draws the scene: what Screen.frame shows
--
-- Upstream's launcher then loads the content and starts every module. That needs UI.init, whose fragments and dialogs
-- aren't all ported yet.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Faces = require("./Faces")

local rodustry = ReplicatedStorage:WaitForChild("Rodustry")
local core, view = rodustry:WaitForChild("core"), rodustry:WaitForChild("view")
local arc, ui = core:WaitForChild("arc"), core:WaitForChild("ui")
local AssetManager = require(arc:WaitForChild("assets"):WaitForChild("AssetManager")) :: any
local Core = require(arc:WaitForChild("Core")) :: any
local Fonts = require(ui:WaitForChild("Fonts")) :: any
local HostFonts = require(view:WaitForChild("HostFonts")) :: any
local Iconc = require(core:WaitForChild("gen"):WaitForChild("Iconc")) :: any
local Sprites = require(view:WaitForChild("Sprites")) :: any
local Time = require(arc:WaitForChild("util"):WaitForChild("Time")) :: any
local UI = require(core:WaitForChild("core"):WaitForChild("UI")) :: any
local Vars = require(core:WaitForChild("Vars")) :: any

local Interface = {}

function Interface.load()
	-- A frame's length in ticks, as upstream's client has it.
	Time.setDeltaProvider(function(): number
		return math.clamp(Core.graphics:getDeltaTime() * 60, 0.0001, Vars.maxDeltaClient)
	end)
	UI.loadColors()
	Vars.mobile = Core.app:isMobile()
	Vars.android = Core.app:isAndroid()
	Core.atlas = Sprites.atlas()
	Core.assets = AssetManager.new()
	Fonts.generator = HostFonts.generator(Faces.all(Iconc.codeToName))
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
