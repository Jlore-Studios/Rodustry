--!strict
-- Rodustry: original file (GPL-3.0).
-- The demo place's client entry (demo.project.json): the game, from its loading screen to its main menu and into the
-- server's world, on Roblox's camera, screen, keyboard and mouse.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")
local TextChatService = game:GetService("TextChatService")

-- What each step of this start takes, for whoever asks (roblox/shared/Marks).
local Marks = require(ReplicatedStorage:WaitForChild("RodustryShared"):WaitForChild("Marks")) :: any
Marks.listen()
for _, gui in Players.LocalPlayer:WaitForChild("PlayerGui"):GetChildren() do
	-- When the script that comes before all of the place began (roblox/first).
	local began = gui:GetAttribute("RodustryBegan")
	if type(began) == "number" then
		Marks.since(began, "the first script, before the place is there")
	end
end
Marks.say("the client's first line")

-- Behind a menu of the place's own, what else is on the screen is the place's to say, and nothing is loaded before the place says
-- where to look. The rest of what this needs takes seconds.
local Backdrop = require("@self/Backdrop")
local behind = Backdrop.isOn(script)
local sheet: Frame? = nil
if behind then
	sheet = Backdrop.cover(Players.LocalPlayer:WaitForChild("PlayerGui"), script)
	Backdrop.awaits(Players.LocalPlayer)
end

-- All that the lines below require, and the game after them, frame by frame. Behind a place's own menu, which somebody uses meanwhile, with
-- less of each frame. Until the game is up (Launcher) something loads.
local Ahead = require("@self/Ahead")
local Asking = require("@self/Asking")
local Breaks = require("@self/Breaks")
local Modules = require("@self/Modules")
if behind then
	Breaks.LOADING, Breaks.COVERED = 0.008, 0
end
if ReplicatedStorage:GetAttribute("RodustryRests") == "before" then
	-- To compare: each frame of the start has as much of it as before Breaks.COVERED.
	Breaks.asBefore()
end
Breaks.begin()
-- Until the loading screen has its first picture (Launcher) there is nothing that moves.
Breaks.loads(true, not behind)
local asking = Asking.begin()
Marks.say("asked for the kept files and the texts")
Ahead.load(Modules, Breaks.rest)
Marks.say("the modules")
-- Launcher asks for the Java class of some tables, and the first such question would look through all of them at once.
local Class = require(
	ReplicatedStorage:WaitForChild("Rodustry"):WaitForChild("core"):WaitForChild("java"):WaitForChild("Class")
) :: any
Class.scan(Breaks.rest)
Marks.say("the classes' names")

local Arriving = require("@self/Arriving")
local Assets = require("@self/render/Assets")
local WorldView = require("@self/render/WorldView")
local Behind = require("@self/Behind")
local ChatNames = require("@self/ChatNames")
local Detail = require("@self/Detail")
local Ease = require("@self/Ease")
local FrameReport = require("@self/FrameReport")
local Friends = require("@self/Friends")
local PlayerStats = require("@self/PlayerStats")
local HostApplication = require("@self/host/HostApplication")
local HostFiles = require("@self/host/HostFiles")
local HostNet = require("@self/host/HostNet")
local Interface = require("@self/Interface")
local Kept = require("@self/Kept")
local Later = require("@self/Later")
local Launcher = require("@self/Launcher")
local Link = require("@self/Link")
local Notices = require("@self/Notices")
local Pace = require("@self/Pace")
local Packs = require("@self/Packs")
local Place = require("@self/Place")
local Printed = require("@self/Printed")
local Returned = require("@self/Returned")
local Room = require("@self/Room")
local Rodustry = require(ReplicatedStorage:WaitForChild("Rodustry"):WaitForChild("api")) :: any
local Screen = require("@self/Screen")
local Slow = require("@self/Slow")
local SoundPack = require("@self/audio/SoundPack")
local Spreading = require("@self/Spreading")
local Stage = require("@self/Stage")
local TextSize = require("@self/TextSize")
local Toasts = require("@self/Toasts")
local Turns = require("@self/Turns")
local Waiting = require("@self/Waiting")
local WatchPad = require("@self/WatchPad")

local KeptFiles = require(ReplicatedStorage:WaitForChild("RodustryShared"):WaitForChild("KeptFiles")) :: any
local core = ReplicatedStorage:WaitForChild("Rodustry"):WaitForChild("core")
local BlockRenderer = require(core:WaitForChild("graphics"):WaitForChild("BlockRenderer")) :: any
local DesktopInput = require(core:WaitForChild("input"):WaitForChild("DesktopInput")) :: any
local EffectsDialog = require(core:WaitForChild("ui"):WaitForChild("dialogs"):WaitForChild("EffectsDialog")) :: any
local FloorRenderer = require(core:WaitForChild("graphics"):WaitForChild("FloorRenderer")) :: any
local MobileInput = require(core:WaitForChild("input"):WaitForChild("MobileInput")) :: any
local MinimapRenderer = require(core:WaitForChild("graphics"):WaitForChild("MinimapRenderer")) :: any
local Events = require(core:WaitForChild("arc"):WaitForChild("Events")) :: any
local SunMesh = require(core:WaitForChild("graphics"):WaitForChild("g3d"):WaitForChild("SunMesh")) :: any
local Weather = require(core:WaitForChild("type"):WaitForChild("Weather")) :: any
local EventType = require(core:WaitForChild("game"):WaitForChild("EventType")) :: any
local Effect = require(core:WaitForChild("entities"):WaitForChild("Effect")) :: any
local NameStyles =
	require(ReplicatedStorage:WaitForChild("Rodustry"):WaitForChild("net"):WaitForChild("NameStyles")) :: any
local Skins = require(ReplicatedStorage:WaitForChild("Rodustry"):WaitForChild("net"):WaitForChild("Skins")) :: any
local LightRenderer = require(core:WaitForChild("graphics"):WaitForChild("LightRenderer")) :: any
local PlayerListFragment =
	require(core:WaitForChild("ui"):WaitForChild("fragments"):WaitForChild("PlayerListFragment")) :: any
local PlanetRenderer = require(core:WaitForChild("graphics"):WaitForChild("g3d"):WaitForChild("PlanetRenderer")) :: any
local Planet = require(core:WaitForChild("type"):WaitForChild("Planet")) :: any
local Logic = require(core:WaitForChild("core"):WaitForChild("Logic")) :: any
local NetClient = require(core:WaitForChild("core"):WaitForChild("NetClient")) :: any
local LoadRenderer = require(core:WaitForChild("graphics"):WaitForChild("LoadRenderer")) :: any
local OverlayRenderer = require(core:WaitForChild("graphics"):WaitForChild("OverlayRenderer")) :: any
local PlanetDialog = require(core:WaitForChild("ui"):WaitForChild("dialogs"):WaitForChild("PlanetDialog")) :: any
local ResearchDialog = require(core:WaitForChild("ui"):WaitForChild("dialogs"):WaitForChild("ResearchDialog")) :: any
local SettingsMenuDialog =
	require(core:WaitForChild("ui"):WaitForChild("dialogs"):WaitForChild("SettingsMenuDialog")) :: any
local Renderer = require(core:WaitForChild("core"):WaitForChild("Renderer")) :: any
local Rules = require(core:WaitForChild("game"):WaitForChild("Rules")) :: any
local Schematics = require(core:WaitForChild("game"):WaitForChild("Schematics")) :: any
local SoundControl = require(core:WaitForChild("audio"):WaitForChild("SoundControl")) :: any
local Teams = require(core:WaitForChild("game"):WaitForChild("Teams")) :: any
local UI = require(core:WaitForChild("core"):WaitForChild("UI")) :: any
local Vars = require(core:WaitForChild("Vars")) :: any
local view = ReplicatedStorage:WaitForChild("Rodustry"):WaitForChild("view")
local Arrivals = require(view:WaitForChild("Arrivals")) :: any
local Asks = require(view:WaitForChild("Asks")) :: any
local CrowdUnits = require(view:WaitForChild("CrowdUnits")) :: any
local FarUnits = require(view:WaitForChild("FarUnits")) :: any
local Horizon = require(view:WaitForChild("Horizon")) :: any
local OwnName = require(view:WaitForChild("OwnName")) :: any
local LongFrames = require(view:WaitForChild("LongFrames")) :: any
local Pictures = require(view:WaitForChild("Pictures")) :: any
local PowerGraphs = require(view:WaitForChild("PowerGraphs")) :: any
local DrawList = require(view:WaitForChild("DrawList")) :: any
local Panes = require(view:WaitForChild("Panes")) :: any
local UnitSteps = require(view:WaitForChild("UnitSteps")) :: any
local Reach = require(view:WaitForChild("Reach")) :: any
local Load = require(view:WaitForChild("Load")) :: any
local Sparing = require(view:WaitForChild("Sparing")) :: any
local Wholes = require(view:WaitForChild("Wholes")) :: any

print(`Rodustry client, built on Mindustry {Rodustry.upstream.MINDUSTRY_TAG} by Anuke and contributors`)

if not behind then
	-- The game has its own list of players (Tab), and no characters, tools or emotes.
	for _, part in
		{
			Enum.CoreGuiType.PlayerList,
			Enum.CoreGuiType.Backpack,
			Enum.CoreGuiType.EmotesMenu,
			Enum.CoreGuiType.Health,
		}
	do
		StarterGui:SetCoreGuiEnabled(part, false)
	end
	-- Nor the stick and the jump button of a phone, which would lie over the game's own buttons.
	GuiService.TouchControlsEnabled = false
end

-- Players talk in Roblox's chat window, as its rules want: the game's own chat has the server's messages, and commands. It
-- stands at the left's middle, since the wave is told at the top and the game's chat at the bottom.
local window = TextChatService:FindFirstChildOfClass("ChatWindowConfiguration")
if window ~= nil and not behind then
	window.VerticalAlignment = Enum.VerticalAlignment.Center
end

local camera = workspace.CurrentCamera or workspace:WaitForChild("Camera") :: Camera
local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
local stage = Stage.new(camera, workspace)
-- The sprites' images, if tools/upload has put them on Roblox. Whether they are there is only known once all is.
if not game:IsLoaded() then
	Marks.away("roblox")
	game.Loaded:Wait()
	Marks.back()
end
Marks.say("all of the place has come")
local images = ReplicatedStorage:FindFirstChild("RodustryImages")
if images ~= nil then
	stage.assets:add(Assets.parse(require(images) :: any, Breaks.rest))
end
Marks.say("the list of images")

-- Nothing is asked of the server before: Roblox would warn of a wait without an end after five seconds, and a world can
-- take longer.
if behind then
	Waiting.quietly()
else
	Waiting.forServer(playerGui)
end
Marks.say("the server is found")
local packs = Packs.new(stage.assets)
local function getPacks()
	task.spawn(function()
		packs:follow(task.wait)
	end)
end
getPacks()
local files = asking.files()
-- The sounds, if tools/sounds has put them on Roblox. Without any, the game is silent.
local heard = ReplicatedStorage:FindFirstChild("RodustrySounds")
local sounds = SoundPack.new(if heard ~= nil then SoundPack.parse(require(heard) :: any) else nil)
Notices.heard = sounds:credits()
local kept, saving, keepsNone, most, listed = asking.kept()
Marks.say("the kept files are here")
local own = HostFiles.new(kept, sounds:files(files.resource, files.has))
Breaks.rest()
local app = HostApplication.new(playerGui, stage.assets, own)
-- What is drawn into buffers is there to read, as for a schematic's preview.
app.graphics.images = stage.images
-- A place can keep the schematics alone. A backdrop's settings, silence among them, aren't the player's.
if (saving or listed ~= nil) and not behind then
	app.keep = Kept.keep
end
if not saving and not keepsNone then
	Notices.notSaving()
end
if listed == false then
	Notices.noSchematics()
end
-- Without a limit of the place's there is none in the game's screens.
local room: Room.Room? = nil
if most ~= nil then
	room = Room.new(most :: any, {
		count = function(): number
			return own:count(KeptFiles.SCHEMATICS)
		end,
		more = function(adds: number): number | false | nil
			-- The server counts what has reached it.
			app:keepNow()
			return Kept.more(adds)
		end,
		spawn = task.spawn,
		post = function(run: () -> ())
			app:post(run)
		end,
		full = Notices.full,
	})
	Schematics.room = room
end
Breaks.rest()
Marks.say("the host, and the list of sounds")
local screen = Screen.new(stage.assets, playerGui, stage.images)
TextSize.follow(playerGui, workspace)
Breaks.rest()
Interface.prepare(stage.assets:get(OwnName.SPRITE))
Marks.say("the texts, the settings and the atlas")
local backdrop: Backdrop.Backdrop? = nil
BlockRenderer.joins, BlockRenderer.later = true, true
-- An indicator is four degrees wide where it stands. Stage has fewer while the client is late.
OverlayRenderer.apart = Stage.MARKS
-- A turret or two in a frame look for a target. In a server's game a list tells them without a tree of all units being made for it.
Teams.LOOKS = 10
-- A unit that comes, goes or changes sides is in the statistics at once. That one became a boss, or carries another, is some 0.4 s later.
Teams.COUNT = 25
-- Repair fields that can't mend all who are hurt choose by an order that is asked every half second.
UnitSteps.RANKS = 30
-- A world is there before all of its floor and of its small map are, and the game before the planets.
FloorRenderer.dynamic, MinimapRenderer.later, Planet.later, EffectsDialog.later = true, true, true, true
-- What lies on a planet is a few meshes that stay (render/Surface), so that turning the map only moves the camera.
PlanetRenderer.marks = true
SunMesh.later = true
-- The map editor and other dialogs that few players open are made as somebody does.
UI.later = true
-- And what its 270 sectors look like is looked at four times a second.
PlanetDialog.stands = 15
-- What is unlocked in a game that is played needs no tree of all there is until somebody looks at it.
ResearchDialog.rests = true
-- Its darkness and its fog, where a large part of them changes at once, come in as many frames as they need.
Spreading.install(function(): number
	return app.graphics:getFrameId()
end)
-- The camera can be put anywhere in it.
FloorRenderer.jumps, WorldView.jumps = true, true
-- Fewer take longer, and no value took more of the long frames away.
WorldView.comes = 400
-- A schematic of 300 blocks has 800 at once with the effects of being built, and a blast is not as many.
WorldView.bursts = 200
-- Walls, routers and what else only changes when something happens to it are an image a chunk.
WorldView.PLATES = true
-- And belts in a line are one part.
WorldView.LINES = true
-- A crowd that is too large for it has each unit as one sprite, and a little off (src/view/Rough).
Wholes.on = true
-- Units that nothing announced, in a view that stands still.
Arrivals.MOST = 32
SettingsMenuDialog.once = true
-- The loading screen's lattice: a hundred sprites in place of 17,500.
LoadRenderer.stripes = true
-- And the end of a list of a thousand lines.
LoadRenderer.tail = true
-- With so many units on the small map, those that lie on each other there are one dot. A dot is three pixels wide.
Panes.SPECKS = 60
-- While the client has much to do, what hardly changes in the interface may take up to half a second.
Ease.MOST = 2
-- Between two entities that draw, nothing is half done.
DrawList.sees = function(entity: any): boolean
	Breaks.slice()
	return Reach.sees(entity)
end
DrawList.rests = function()
	Breaks.slice()
end
Renderer.drawGroup = Pictures.group
Detail.reset()
-- While a client is late the same effect many times in one place is there once.
Sparing.reset()
Load.on = true
Weather.share = Sparing.weather
Effect.spares = function(effect: any, x: number, y: number): boolean
	return Detail.spares(effect) or Sparing.spares(effect, x, y) or (backdrop ~= nil and backdrop.resting)
end
Ease.reset()
Logic.updateUnits, Logic.updateBuildings, Logic.updateTeamStats =
	Turns.updateUnits, Turns.updateBuildings, Turns.updateTeamStats
Logic.updateBullets, Logic.updateEffects, Logic.updateAll = Turns.updateBullets, Turns.updateEffects, Turns.updateAll
Logic.updateGraphs = PowerGraphs.update
NetClient.hears = FarUnits.catch
CrowdUnits.FROM, CrowdUnits.GAP = 40, 20
DesktopInput.updateMovement = LongFrames.moves(DesktopInput.updateMovement)
MobileInput.updateMovement = LongFrames.moves(MobileInput.updateMovement)
Horizon.ask = function(places: { number })
	Vars.net:send({ call = Asks.INTENT, intent = { type = Asks.INTENT, places = places } }, true)
end
-- What a processor prints is only shown once Roblox's filter has seen it.
local printed = Printed.new(os.clock, task.spawn)
UI.printed = function(text: string): string
	return printed:get(text)
end

local provider: HostNet.HostNet
local link = Link.new(function(packet: buffer)
	provider:receive(packet)
end, {
	textRefused = Notices.refused,
	textWaits = Notices.waits,
	notKept = Notices.notKept,
	said = function(text: string)
		app:post(function()
			Notices.said(text)
		end)
	end,
	told = function(text: string)
		app:post(function()
			Toasts.show(text)
		end)
	end,
	mostSchematics = function(now: number | false | nil)
		if room ~= nil then
			room:set(now)
		end
	end,
	schematicsBack = function(back: any)
		app:post(function()
			Returned.schematics(own, back)
		end)
	end,
})
provider = HostNet.new(link :: any)
if sheet ~= nil then
	local picture = Backdrop.new(Players.LocalPlayer, link:said().views, sheet, link:said().music)
	picture:prepare()
	picture.stage = stage :: any
	-- It never flies over the world.
	FloorRenderer.stays, WorldView.stays = true, true
	app.over = function()
		picture:over()
	end
	picture.dims = function(ticks: number)
		Behind.dims = ticks
		app.pace.least = if ticks > 0 then Pace.SELDOM else 0
	end
	-- What the place says is so in the next frame.
	Players.LocalPlayer:GetAttributeChangedSignal(Backdrop.SEEN):Connect(function()
		app.pace.least = 0
	end)
	-- What nobody misses in a world that is only looked at.
	Slow.least, Load.least, Horizon.EARSHOT = Backdrop.DRAWN, Backdrop.LATE, 0
	backdrop = picture
end
-- The next track is chosen, and loads, 30 seconds before the end of the one that plays. At half of upstream's loudness they are as loud as the
-- menu's track, and a shot is heard over them.
-- What hums is asked by turns, and heard in cells of eight tiles.
SoundControl.AudioThread.CELL = 64
SoundControl.always = if link:said().music == "always"
	then {
		prepare = function(music: any): string
			return app.sounds:prepare(music.handle)
		end,
		ahead = 30,
		patience = 20 * 60,
		again = 5 * 60,
		level = 0.5,
	}
	else nil
local styles = NameStyles.read(link:said().nameStyles or "")
stage.nameStyles = styles
local skins = link:said().skins
if skins ~= nil then
	stage.skins = Skins.read(skins)
end
-- Before the game loads the player's schematics, which it reads without them.
for _, name in link:said().bannedBlocks or {} do
	Rules.nowhere[name] = true
end
LightRenderer.least = link:said().leastLight or 0
PlayerListFragment.nameOf = function(user: any): (() -> string)?
	return if stage.appearances ~= nil then stage.appearances:named(user) else nil
end
PlayerListFragment.titleOf = function(user: any): string?
	return if stage.appearances ~= nil then stage.appearances:titled(user) else nil
end
local friends = Friends.new(stage.assets)
PlayerListFragment.knownOf = function(user: any): any
	return friends:known(user)
end
PlayerListFragment.statsOf = PlayerStats.ofUser
if not behind then
	ChatNames.show(TextChatService, styles)
	WatchPad.listen()
end
Marks.say("the rest of the entry script")
app:addListener(
	Launcher.new(stage, screen, provider, Place.new(link:said(), provider), Later.new(files, own), backdrop)
)
app.recover = function()
	stage:recover()
	screen:recover()
end
stage.pace = app.pace
app.between = function(seconds: number, at: number)
	stage:between(seconds, at)
end
app.pace.eager = function(): boolean
	return Slow.busy(app.input:held())
end
app.input.hurry = function()
	app.pace:hurry()
end
app.input.sees = function(): any
	return stage:sees()
end
app.input.through = function(seen: any, event: () -> ())
	stage:through(seen, event)
end
app:init()
-- Another round may allow other planets, whose content has packs of its own, and bring content of its own.
Events.on(EventType.WorldLoadEvent, getPacks)
Events.run(EventType.Trigger.newGame, function()
	stage:begins()
end)
-- If the place wants to know how it runs.
FrameReport.follow(app, behind)
local arrives = true
RunService.RenderStepped:Connect(function(seconds: number)
	app:step(seconds, Vars.clientLoaded)
	if arrives then
		-- The game's own loading screen is drawn in its first frame.
		arrives = false
		Arriving.done(playerGui)
	end
end)
