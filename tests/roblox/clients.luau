--!strict
-- Rodustry: original file (GPL-3.0).
-- The whole client under Lune, for the specs of the Roblox layer: runs its entry script (roblox/client/init.client) with a
-- player's window (players.luau), and does what a player does.

local assert = require("../assert")
local Base64Coder = require("../../src/core/arc/util/serialization/Base64Coder")
local Control = require("../../src/core/core/Control") :: any
local Core = require("../../src/core/arc/Core") :: any
local Log = require("../../src/core/arc/util/Log") :: any
local NetClient = require("../../src/core/core/NetClient") :: any
local PerfCounter = require("../../src/core/core/PerfCounter") :: any
local players = require("./players")
local roblox: any = require("@lune/roblox")
local Soloud = require("../../src/core/arc/audio/Soloud") :: any
local Vars = require("../../src/core/Vars") :: any
local Version = require("../../src/core/core/Version") :: any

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
	world.workspace.CurrentCamera = { ViewportSize = roblox.Vector2.new(1280, 720) }
	world.workspace.BulkMoveTo = function(_self: any, parts: { any }, frames: { any })
		moved(#parts)
		for i, part in parts do
			part.CFrame = frames[i]
		end
	end
	for _, name in { "PartBackend", "FloorBaker" } do
		local module = world.load(`roblox/client/render/{name}`)
		local new = module.new
		module.new = function(assets: any, _parent: any, ...: any): any
			return new(assets, folder, ...)
		end
	end
	return folder
end

-- Runs the client's entry script. Returns what fires a frame, and which of Roblox's own parts it hid.
function clients.entry(player: players.Player): (any, { [string]: boolean })
	local world, rendered = player.world, clients.signal()
	local hidden: { [string]: boolean } = {}
	world.services.StarterGui = {
		SetCoreGuiEnabled = function(_self: any, part: any, on: boolean)
			hidden[part.Name] = not on
		end,
	}
	world.services.Players.LocalPlayer.WaitForChild = function(_self: any, name: string): any
		assert.equal(name, "PlayerGui")
		return player.parent
	end
	world.services.RunService = { RenderStepped = rendered }
	world.load("roblox/client/init.client")
	return rendered, hidden
end

-- What the server has for a client, but for most of the texts. The picture is one clear pixel.
local FILES = {
	locales = "en",
	["bundles/bundle.properties"] = [[
play = Play
settings = Settings
editor = Editor
campaign = Campaign
joingame = Join Game
servers.local = Local Servers
save.map = Map: {0}
unknown = Unknown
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

export type Shown = {
	player: players.Player,
	hidden: { [string]: boolean },
	logged: { string },
	frame: (count: number) -> (),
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
		player.world.replicated.RodustryImages = { value = "discord-banner 13 89 50 @40 60\n" }
		if phone then
			player.uis.TouchEnabled, player.uis.MouseEnabled, player.uis.KeyboardEnabled = true, false, false
		end
		if ready ~= nil then
			ready(player)
		end
		clients.scenery(player, function() end)
		local logger, nanos, sounds = Log.logger, PerfCounter.nanos, table.clone(Soloud)
		local version, bytes = table.clone(Version), NetClient.randomBytes
		local desktop, mobile = Control.DesktopInput, Control.MobileInput
		local shown: any = { player = player, logged = {} }
		Log.logger = function(_level: any, text: string)
			table.insert(shown.logged, text)
		end
		-- Its own loggers print, and write a file.
		Vars.loadedLogger, Vars.loadedFileLogger, Vars.clientLoaded = true, true, false
		Vars.headless = false
		local ok, thrown = xpcall(function()
			local rendered
			rendered, shown.hidden = clients.entry(player)
			function shown.frame(count: number)
				for _ = 1, count do
					rendered.fire(1 / 60)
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
				for _, object in player.parent:FindFirstChild("Rodustry"):GetChildren() do
					if object.Visible and object.ClassName == "TextLabel" then
						local at = object.Position
						table.insert(out, { x = at.X.Offset, y = at.Y.Offset, text = object.Text })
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
				local count = 0
				for _, object in player.parent:FindFirstChild("Rodustry"):GetChildren() do
					count += if object.Visible then 1 else 0
				end
				return count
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
		for name, sound in sounds do
			Soloud[name] = sound
		end
		for name, value in version do
			Version[name] = value
		end
		NetClient.randomBytes = bytes
		Control.DesktopInput, Control.MobileInput = desktop, mobile
		if not ok then
			error(thrown, 0)
		end
	end
end

return clients
