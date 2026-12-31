--!strict
-- Rodustry: original file (GPL-3.0).
-- The whole client under Lune, for the specs of the Roblox layer: runs its entry script (roblox/client/init.client) with a
-- player's window (players.luau), and does what a player does.

local Arrivals = require("../../src/view/Arrivals") :: any
local CrowdUnits = require("../../src/view/CrowdUnits")
local Horizon = require("../../src/view/Horizon") :: any
local assert = require("../assert")
local Base64Coder = require("../../src/core/arc/util/serialization/Base64Coder")
local BlockRenderer = require("../../src/core/graphics/BlockRenderer") :: any
local FloorRenderer = require("../../src/core/graphics/FloorRenderer") :: any
local Load = require("../../src/view/Load") :: any
local LoadRenderer = require("../../src/core/graphics/LoadRenderer") :: any
local Logic = require("../../src/core/core/Logic") :: any
local Control = require("../../src/core/core/Control") :: any
local Core = require("../../src/core/arc/Core") :: any
local Draw = require("../../src/core/arc/graphics/g2d/Draw") :: any
local Effect = require("../../src/core/entities/Effect") :: any
local Fonts = require("../../src/core/ui/Fonts") :: any
local GestureDetector = require("../../src/core/arc/input/GestureDetector") :: any
local DrawList = require("../../src/view/DrawList") :: any
local Links = require("../../src/core/ui/Links") :: any
local Log = require("../../src/core/arc/util/Log") :: any
local MenuFragment = require("../../src/core/ui/fragments/MenuFragment") :: any
local MapObjectives = require("../../src/core/game/MapObjectives") :: any
local OverlayRenderer = require("../../src/core/graphics/OverlayRenderer") :: any
local SoundControl = require("../../src/core/audio/SoundControl") :: any
local Teams = require("../../src/core/game/Teams") :: any
local SettingsMenuDialog = require("../../src/core/ui/dialogs/SettingsMenuDialog") :: any
local NetClient = require("../../src/core/core/NetClient") :: any
local PerfCounter = require("../../src/core/core/PerfCounter") :: any
local players = require("./players")
local roblox: any = require("@lune/roblox")
local Soloud = require("../../src/core/arc/audio/Soloud") :: any
local PlanetDialog = require("../../src/core/ui/dialogs/PlanetDialog") :: any
local PlanetRenderer = require("../../src/core/graphics/g3d/PlanetRenderer") :: any
local ResearchDialog = require("../../src/core/ui/dialogs/ResearchDialog") :: any
local Rules = require("../../src/core/game/Rules") :: any
local Schematics = require("../../src/core/game/Schematics") :: any
local sounds = require("./sounds")
local Scl = require("../../src/core/arc/scene/ui/layout/Scl") :: any
local Spread = require("../../src/core/graphics/Spread")
local SunMesh = require("../../src/core/graphics/g3d/SunMesh") :: any
local Threads = require("../../src/core/arc/util/Threads")
local Tooltips = (require("../../src/core/arc/scene/ui/Tooltip") :: any).Tooltips
local UI = require("../../src/core/core/UI") :: any
local UnitSteps = require("../../src/view/UnitSteps") :: any
local Vars = require("../../src/core/Vars") :: any
local Version = require("../../src/core/core/Version") :: any
local guis = require("./guis")

local clients = {}

function clients.signal(): any
	local self: any = {}
	function self.Connect(_self: any, fn: any): any
		self.fire = fn
		return { Disconnect = function() end }
	end
	return self
end

-- A real Folder stands in for the workspace, behind a table that has its camera and BulkMoveTo.
function clients.scenery(player: players.Player, moved: (count: number) -> ()): any
	local world = player.world
	local folder = roblox.Instance.new("Folder")
	player.camera = { ViewportSize = roblox.Vector2.new(1280, 720) }
	world.workspace.CurrentCamera = player.camera
	world.workspace.BulkMoveTo = function(_self: any, parts: { any }, frames: { any })
		moved(#parts)
		for i, part in parts do
			part.CFrame = frames[i]
		end
	end
	for _, name in { "PartBackend", "FloorBaker", "WorldView" } do
		local module = world.load(`roblox/client/render/{name}`)
		local new = module.new
		module.new = function(assets: any, _parent: any, ...: any): any
			return new(assets, folder, ...)
		end
	end
	local rig = world.load("roblox/client/render/CameraRig")
	local take = rig.new
	rig.new = function(camera: any, _parent: any): any
		return take(camera, folder)
	end
	local speakers = world.load("roblox/client/audio/Speakers")
	local speak = speakers.new
	speakers.new = function(): any
		return speak(folder)
	end
	return folder
end

-- Runs the client's entry script. Returns what fires a frame, and which of Roblox's own parts it hid.
function clients.entry(player: players.Player): (any, { [string]: boolean })
	local world, rendered = player.world, clients.signal()
	local hidden: { [string]: boolean } = {}
	world.services.StarterGui.SetCoreGuiEnabled = function(_self: any, part: any, on: boolean)
		hidden[part.Name] = not on
	end
	world.services.Players.LocalPlayer.WaitForChild = function(_self: any, name: string): any
		assert.equal(name, "PlayerGui")
		return player.parent
	end
	local window = {}
	world.services.TextChatService = {
		window = window,
		FindFirstChildOfClass = function(_self: any, class: string): any
			assert.equal(class, "ChatWindowConfiguration")
			return window
		end,
	}
	world.services.RunService = { RenderStepped = rendered }
	-- How much of a frame a slice holds goes by the machine's speed. A spec that is about slices says so (player.budget).
	world.load("roblox/client/Pace").BUDGET = (player :: any).budget or math.huge
	world.load("roblox/client/init.client")
	return rendered, hidden
end

-- What the server has for a client, but for most of the texts. The picture is one clear pixel.
local FILES = {
	locales = "en",
	["bundles/bundle.properties"] = [[
play = Play
menu = Menu
settings = Settings
editor = Editor
campaign = Campaign
credits = Credits
joingame = Join Game
servers.local = Local Servers
save.map = Map: {0}
unknown = Unknown
mode.survival.name = Survival
ok = OK
]],
	["bundles/global.properties"] = "",
	contributors = "",
	["sprites/error.png"] = buffer.tostring(
		Base64Coder.decode(
			"iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg=="
		)
	),
}

-- What the place's owner uploaded: a sound for a button.
clients.CLICK = "rbxassetid://1"

-- The objects of the interface's sprites that are seen, and that no other sprite's is in.
function clients.interface(player: players.Player): { any }
	local out: { any } = {}
	local function gather(parent: any)
		for _, object in parent:GetChildren() do
			if not object.Visible then
				continue
			elseif object.Name == "Layer" then
				gather(object)
			else
				table.insert(out, object)
			end
		end
	end
	gather(guis.of(player.parent))
	return out
end

export type Shown = {
	-- The sounds that play (sounds.luau).
	heard: any,
	player: players.Player,
	hidden: { [string]: boolean },
	logged: { string },
	-- Runs frames, a 60th of a second long if nothing is said. One that fails is an error, but where the test has set fails.
	frame: (count: number, seconds: number?) -> (),
	fails: boolean?,
	-- Runs frames until the game is loaded.
	load: () -> (),
	objects: () -> number,
	-- Whether a line on the screen has a text, without its spaces.
	reads: (text: string) -> boolean,
	click: (text: string) -> (),
}

-- A test of the whole client, which puts back what a launch changes outside Core and Vars. ready: what the player has
-- before their client starts.
function clients.playing(phone: boolean, test: (shown: Shown) -> (), ready: ((player: players.Player) -> ())?): () -> ()
	return function()
		local player = players.setup()
		player.files = FILES
		player.world.replicated.RodustryImages = { value = "icon-font/play 13 89 50 @40 60\ndiscord-banner 14 89 50\n" }
		-- As tools/sounds writes it.
		player.world.replicated.RodustrySounds = { value = "sounds/ui/uiButton 1 0 0.5\n" }
		if phone then
			player.uis.TouchEnabled, player.uis.MouseEnabled, player.uis.KeyboardEnabled = true, false, false
		end
		if ready ~= nil then
			ready(player)
		end
		clients.scenery(player, function() end)
		local heard = sounds.use(player.world, player.lengths or { [clients.CLICK] = 0.5 })
		if (player :: any).first ~= nil then
			-- What is there before the client is (roblox/first).
			(player :: any).first(heard)
		end
		local links = Links.links
		local logger, nanos, engine = Log.logger, PerfCounter.nanos, table.clone(Soloud)
		local version, bytes = table.clone(Version), NetClient.randomBytes
		local desktop, mobile = Control.DesktopInput, Control.MobileInput
		local content, earshot = Vars.content, Horizon.EARSHOT
		local scale, product = Draw.sclField, Scl.getProduct()
		local shown: any = { player = player, logged = {}, heard = heard }
		Log.logger = function(_level: any, text: string)
			table.insert(shown.logged, text)
		end
		-- Its own loggers print, and write a file.
		Vars.loadedLogger, Vars.loadedFileLogger, Vars.clientLoaded = true, true, false
		Vars.headless = false
		local ok, thrown = xpcall(function()
			local rendered
			rendered, shown.hidden = clients.entry(player)
			function shown.frame(count: number, seconds: number?)
				for _ = 1, count do
					local warned = #player.world.warnings
					player.seconds += seconds or 1 / 60
					rendered.fire(seconds or 1 / 60)
					for i = warned + 1, #player.world.warnings do
						local text = player.world.warnings[i]
						if not shown.fails and string.find(text, "a frame failed", 1, true) ~= nil then
							error(text, 0)
						end
					end
				end
			end
			function shown.load()
				local frames = 0
				repeat
					shown.frame(1)
					frames += 1
				until Vars.clientLoaded or frames > 1000
				assert.equal(Vars.clientLoaded, true)
			end
			local function letters(): { { x: number, y: number, text: string } }
				local out = {}
				for _, object in clients.interface(player) do
					if object.ClassName == "TextLabel" then
						-- A text that is one object has its letters beside each other, without the spaces.
						local at, wide, count = object.Position, object.Size.X.Offset, utf8.len(object.Text) or 1
						local n = 0
						for _, code in utf8.codes(object.Text) do
							if code ~= 32 or count == 1 then
								table.insert(
									out,
									{ x = at.X.Offset + wide * n / count, y = at.Y.Offset, text = utf8.char(code) }
								)
							end
							n += 1
						end
					end
				end
				table.sort(out, function(a, b)
					return if a.y ~= b.y then a.y < b.y else a.x < b.x
				end)
				return out
			end
			-- Where a line's text begins.
			local function find(text: string): any
				local all = letters()
				for i, first in all do
					local read, n = "", i
					while all[n] ~= nil and all[n].y == first.y and #read < #text do
						read ..= all[n].text
						n += 1
					end
					if read == text then
						return first
					end
				end
				return nil
			end
			function shown.reads(text: string): boolean
				return find(text) ~= nil
			end
			function shown.objects(): number
				return #clients.interface(player)
			end
			function shown.click(text: string)
				local at = find(text)
				-- Places are from the bottom left of the screen, down.
				player.mouse = roblox.Vector2.new(at.x + 5, Core.graphics:getHeight() + at.y + 5)
				shown.frame(1)
				player.uis.InputBegan:fire(players.event("MouseButton1"), false)
				shown.frame(2)
				player.uis.InputEnded:fire(players.event("MouseButton1"), false)
				shown.frame(30)
			end
			test(shown)
		end, debug.traceback)
		Log.logger, PerfCounter.nanos = logger, nanos
		for name, method in engine do
			Soloud[name] = method
		end
		for name, value in version do
			Version[name] = value
		end
		Threads.setRest(nil)
		Threads.setSlice(nil)
		Threads.setBeside(nil)
		FloorRenderer.jumps, FloorRenderer.stays = false, false
		BlockRenderer.joins, BlockRenderer.later, OverlayRenderer.apart = false, false, nil
		Teams.LOOKS, Teams.COUNT, UnitSteps.RANKS = 0, 10, 0
		SettingsMenuDialog.once, MenuFragment.black, ResearchDialog.rests = false, nil, false
		PlanetRenderer.marks, PlanetDialog.stands = false, 0
		UI.later, SunMesh.later, LoadRenderer.stripes, LoadRenderer.tail, Spread.run = false, false, false, false, nil
		Logic.updateUnits, Logic.updateBuildings, Logic.updateTeamStats, Effect.spares = nil, nil, nil, nil
		Logic.updateGraphs, Logic.updateBullets, Logic.updateEffects, Logic.updateAll = nil, nil, nil, nil
		DrawList.sees, Schematics.room, MapObjectives.drawText = nil, nil, nil
		table.clear(Rules.nowhere)
		NetClient.hears = nil
		SoundControl.always = nil
		Arrivals.MOST, CrowdUnits.FROM = nil, nil
		-- A backdrop's.
		Load.least, Horizon.EARSHOT = 0, earshot
		if Vars.content ~= nil then
			for _, block in Vars.content:blocks() do
				block.drawTeamOverlay = true
			end
		end
		NetClient.randomBytes, Links.links, UI.printed = bytes, links, nil
		Control.DesktopInput, Control.MobileInput = desktop, mobile
		-- what a sprite's pixel is in the world, which the atlas tells the game as it loads
		Draw.sclField = scale
		-- how large a phone's interface is
		Scl.setProduct(product)
		GestureDetector.tapScale = 1
		-- What modules keep of the last game's: all of a client hangs on any of these, up to 90 MB.
		Fonts.clearIcons()
		Tooltips.forgetInstance()
		-- Modules keep tables by block and by floor, and a content's picture may be on a page of this client's fonts.
		if Vars.content ~= nil and Vars.content ~= content then
			for _, all in Vars.content:getContentMap() do
				for _, one in all do
					one.uiIcon, one.fullIcon = nil, nil
				end
			end
		end
		if not ok then
			error(thrown, 0)
		end
	end
end

return clients
