--!strict
-- Rodustry: original file (GPL-3.0).
-- The demo place's two entry scripts, run under Lune (tests/roblox/host.luau): the server has its world, which a player
-- joins, and the client loads the game and opens its main menu, through the real renderer and interface. And a scene of
-- shapes on parts, without a game.

local Api = require("../../src/api")
local assert = require("../assert")
local ByteBuffer = require("../../src/core/java/ByteBuffer")
local Groups = require("../../src/core/gen/Groups") :: any
local Host = require("../../src/api/Host")
local keep = require("../keep")
local FileSystem = require("../../src/core/java/FileSystem") :: any
local PacketCodec = require("../../src/net/PacketCodec") :: any
local host = require("./host")
local place = require("./place")
local players = require("./players")
local roblox: any = require("@lune/roblox")
local Base64Coder = require("../../src/core/arc/util/serialization/Base64Coder")
local Control = require("../../src/core/core/Control") :: any
local Core = require("../../src/core/arc/Core") :: any
local InputHandler = require("../../src/core/input/InputHandler") :: any
local Log = require("../../src/core/arc/util/Log") :: any
local NetClient = require("../../src/core/core/NetClient") :: any
local NetworkIO = require("../../src/core/net/NetworkIO") :: any
local PerfCounter = require("../../src/core/core/PerfCounter") :: any
local Soloud = require("../../src/core/arc/audio/Soloud") :: any
local sounds = require("./sounds")
local Space = require("../../roblox/shared/Space")
local Team = require("../../src/core/game/Team") :: any
local Vars = require("../../src/core/Vars") :: any
local Version = require("../../src/core/core/Version") :: any

local function signal(): any
	local self: any = {}
	function self.Connect(_self: any, fn: any): any
		self.fire = fn
		return { Disconnect = function() end }
	end
	return self
end

-- A real Folder stands in for the workspace, behind a table that has its camera and BulkMoveTo.
local function scenery(player: players.Player, moved: (count: number) -> ()): any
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
local function entry(player: players.Player): (any, { [string]: boolean })
	local world, rendered = player.world, signal()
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
	["bundles/bundle.properties"] = "play = Play\nsettings = Settings\neditor = Editor",
	["bundles/global.properties"] = "",
	contributors = "",
	["sprites/error.png"] = buffer.tostring(
		Base64Coder.decode(
			"iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg=="
		)
	),
}

-- What the place's owner uploaded: a sound for a button.
local CLICK = "rbxassetid://1"

type Shown = {
	heard: any,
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

-- A test of the whole client, which puts back what a launch changes outside Core and Vars.
local function playing(phone: boolean, test: (shown: Shown) -> ()): () -> ()
	return function()
		local player = players.setup()
		player.files = FILES
		player.world.replicated.RodustryImages = { value = "discord-banner 13 89 50 @40 60\n" }
		if phone then
			player.uis.TouchEnabled, player.uis.MouseEnabled, player.uis.KeyboardEnabled = true, false, false
		end
		scenery(player, function() end)
		local heard = sounds.use(player.world, { [CLICK] = 0.5 })
		local SoundPack = player.world.load("roblox/client/audio/SoundPack")
		local pack = SoundPack.new
		SoundPack.new = function(): any
			return pack({ ["sounds/ui/uiButton"] = { sound = CLICK, seconds = 0.5 } })
		end
		local logger, nanos, engine = Log.logger, PerfCounter.nanos, table.clone(Soloud)
		local version, bytes = table.clone(Version), NetClient.randomBytes
		local desktop, mobile = Control.DesktopInput, Control.MobileInput
		local shown: any = { player = player, logged = {}, heard = heard }
		Log.logger = function(_level: any, text: string)
			table.insert(shown.logged, text)
		end
		-- Its own loggers print, and write a file.
		Vars.loadedLogger, Vars.loadedFileLogger, Vars.clientLoaded = true, true, false
		Vars.headless = false
		local ok, thrown = xpcall(function()
			local rendered
			rendered, shown.hidden = entry(player)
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
		for name, method in engine do
			Soloud[name] = method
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

local tests = {
	["a player joins the demo place's world, and its waves come"] = function()
		local it = place.new()
		local world = it.server
		local heartbeat = signal()
		world.services.RunService = { Heartbeat = heartbeat }
		world.services.ServerStorage = roblox.Instance.new("Folder")
		-- A data store that holds what it is given, and a clock that waits for the test.
		local data: { [string]: any } = {}
		world.services.DataStoreService = {
			GetDataStore = function(): any
				return {
					UpdateAsync = function(_store: any, key: string, change: (any) -> any): any
						data[key] = change(data[key]) or data[key]
						return data[key]
					end,
				}
			end,
		}
		local closing: () -> ()
		local threads: { thread } = {}
		world.game.JobId = "this server"
		world.game.BindToClose = function(_self: any, close: () -> ())
			closing = close
		end
		world.task = {
			wait = coroutine.yield,
			spawn = function(run: () -> ())
				local thread = coroutine.create(run)
				table.insert(threads, thread)
				assert.truthy(coroutine.resume(thread))
			end,
		}
		local keeping = host.signal()
		function world.makers.RemoteEvent(): any
			return { OnServerEvent = keeping }
		end
		local version = table.clone(Version)
		local ok, err = xpcall(function()
			world.load("roblox/server/init.server")
			-- The version that the client's launcher names.
			assert.equal({ Version.type, Version.build }, { "Rodustry", 160 } :: any)
			assert.equal(#threads, 1)
			-- Players are units, not characters.
			assert.equal(world.services.Players.CharacterAutoLoads, false)
			assert.equal(it.functions.RodustryFiles.OnServerInvoke({}, "locales"), nil)
			assert.truthy(it.functions.RodustryPrinted ~= nil)
			heartbeat.fire(3 / 60)
			assert.equal(Vars.state.updateId, 0)

			local ana = it.machine("ana")
			local about = NetworkIO.readServerData(0, nil, ByteBuffer.wrap(ana.link:about()))
			assert.equal(
				{ about.name, about.mapname, about.wave, about.playerLimit, about.version, about.versionType },
				{ "Rodustry", "Ridges", 1, 30, 160, "Rodustry" } :: any
			)
			ana.link:enter({})
			ana.link:send({ type = "connectConfirm" })
			assert.equal(PacketCodec.read(ana.packets[1], true).kind.name, "WorldStream")
			heartbeat.fire(3 / 60)
			assert.equal(Vars.state.updateId, 3)
			for _ = 1, 60 do
				heartbeat.fire(1 / 60)
			end
			assert.equal(Vars.state.updateId, 63)
			assert.truthy(#it.loose > 0)
			local player = Groups.player:index(0)
			assert.equal(player.unit.type.name, "alpha")
			assert.equal(player.team:core().items:get(Vars.content:item("copper")), 500)

			-- A text goes through the filter, and what isn't taken is told.
			ana.link:send({ type = "sendChatMessage", message = "/votekick a bad one" })
			assert.equal(#it.asked, 1)
			ana.link:send({ type = "sendChatMessage", message = "hello" })
			assert.equal(ana.events, { { "textRefused", "chat" } })

			-- The files they keep: loaded, changed, and saved in a while and as they leave.
			local KeptFiles = world.load("roblox/shared/KeptFiles")
			local get = it.functions.RodustryKept.OnServerInvoke
			local _, chunks, saving = get(ana.player, 1)
			assert.equal({ chunks, saving }, { 1, true } :: any)
			local function change(name: string, size: number)
				for _, chunk in KeptFiles.packChanges({ { name = name, bytes = buffer.create(size) } }) do
					keeping:fire(ana.player, chunk)
				end
			end
			change("settings.bin", 3)
			change("too large", 2990000)
			change("too much", 2000000)
			assert.equal(ana.events[2], { "notKept", "too much" })
			assert.truthy(coroutine.resume(threads[1]))
			assert.equal(coroutine.status(threads[1]), "suspended")
			local key = `player_{ana.player.UserId}`
			assert.equal(data[key].files, {})
			assert.equal(data[key].holder, "this server")

			-- The first wave comes out of the spawn, and finds a way to the core that isn't through rock.
			assert.equal(Vars.spawner:getSpawns().size, 1)
			Vars.state.wavetime = 1
			local core = player.team:core()
			local nearest = math.huge
			for _ = 1, 60 * 4 do
				for _ = 1, 15 do
					heartbeat.fire(1 / 60)
				end
				for _, unit in Groups.unit do
					if unit.team == Vars.state.rules.waveTeam then
						nearest = math.min(nearest, unit:dst(core))
					end
				end
				if nearest < 40 * 8 then
					break
				end
			end
			assert.truthy(nearest < 40 * 8, tostring(nearest))

			world.services.Players.PlayerRemoving:fire(ana.player)
			assert.equal(data[key].files["settings.bin"], "AAAA")
			assert.equal(data[key].holder, nil)
			closing()
			local tick = Vars.state.updateId
			heartbeat.fire(1 / 60)
			assert.equal(Vars.state.updateId, tick)
			assert.equal(#world.warnings, 0)
		end, debug.traceback)
		local current = Host.current()
		if current ~= nil then
			current:leave()
		end
		for name, value in version do
			Version[name] = value
		end
		if not ok then
			error(err, 0)
		end
	end,

	["the demo's map has what a player needs"] = function()
		local rounds = require("../../roblox/server/Rounds")
		local first, second = rounds(1), rounds(2)
		assert.equal({ first.seed, second.seed }, { 1, 2 })
		local world = Api.createWorld(first)
		local ok, err = xpcall(function()
			local ores: { [string]: number } = {}
			local core = Team.sharded:core().tile
			for _, tile in Vars.world.tiles do
				local ore = if tile:drop() ~= nil and tile:block().name == "air" then tile:drop().name else nil
				-- What is far is no use at the start.
				if ore ~= nil and math.abs(tile.x - core.x) + math.abs(tile.y - core.y) < 60 then
					ores[ore] = (ores[ore] or 0) + 1
				end
			end
			for _, name in { "copper", "lead", "sand", "coal", "scrap", "titanium" } do
				assert.truthy((ores[name] or 0) >= 20, `{name}: {ores[name]}`)
			end
			assert.equal(world:status().teams, { "sharded" })
		end, debug.traceback)
		world:close()
		if not ok then
			error(err, 0)
		end
	end,

	["a scene of shapes is on parts, and only what turns moves"] = function()
		local player = players.setup()
		local moved = 0
		local folder = scenery(player, function(count)
			moved = count
		end)
		local world = player.world
		local DemoScene = world.load("roblox/client/DemoScene")
		local stage = world.load("roblox/client/Stage").new(world.workspace.CurrentCamera, folder)
		local ticks = 0
		local function frame(seconds: number)
			ticks += seconds * 60
			stage:frame(0, 0, function()
				DemoScene.draw(ticks)
			end)
		end
		frame(0)
		local parts = folder:FindFirstChild("Sprites"):GetChildren()
		-- 81 tiles, two squares, an arrow and its shaft, and the two hexagons.
		assert.truthy(#parts > 85, tostring(#parts))
		assert.equal(moved, #parts)
		local floor, top = 0, -math.huge
		for _, part in parts do
			assert.truthy(part.CFrame.Y > 0, "on the screen")
			if math.abs(part.Size.X - 7.5 * Space.STUDS_PER_UNIT) < 1e-3 then
				floor += 1
			end
			top = math.max(top, part.CFrame.Y)
		end
		assert.equal(floor, 81)
		assert.near(world.workspace.CurrentCamera.CFrame.X, 0, 1e-6)
		-- A tick later the two squares have turned. Whatever they touch now may sit at another height.
		frame(1 / 60)
		assert.truthy(moved >= 2 and moved < 20, tostring(moved))
		assert.equal(#folder:FindFirstChild("Sprites"):GetChildren(), #parts)
		-- Still, nothing moves at all.
		moved = 0
		frame(0)
		assert.equal(moved, 0)
		assert.equal(#world.warnings, 0)
	end,

	["the client loads the game and opens its main menu"] = playing(false, function(shown: Shown)
		-- A frame shows how far the loading is, and then does some of it.
		-- Its panels wait for a font.
		repeat
			shown.frame(1)
		until Vars.clientLoaded or shown.reads("<<ready>>")
		assert.equal(Vars.clientLoaded, false)
		shown.load()
		assert.equal(Vars.launchIDFile:exists(), true)
		shown.frame(30)
		-- What says that the last start failed is gone.
		assert.equal(Vars.launchIDFile:exists(), false)
		assert.equal(Core.settings:getInt("lastBuild"), 160)

		assert.equal(shown.hidden.PlayerList, true)
		assert.equal(shown.hidden.Chat, nil)
		for _, text in { "Play", "Settings", "Rodustry", "Rodustrybuild160.8" } do
			assert.truthy(shown.reads(text), text)
		end
		assert.truthy(not shown.reads("<<ready>>"), "the loading screen is gone")
		assert.equal(Vars.state:isMenu(), true)
		-- The menu's world is behind it: only what is on the screen of its 100 by 50 tiles.
		local objects = shown.objects()
		assert.truthy(objects > 800 and objects < 6000, tostring(objects))

		-- What is on Roblox shows as its image.
		local assets = shown.player.world.load("roblox/client/render/Assets").parse("a b 7 3 4\nc 1 8 5 6 @-2 9\n")
		assert.equal(assets, {
			["a b"] = { image = "rbxassetid://7", width = 3, height = 4 },
			["c 1"] = { image = "rbxassetid://8", width = 5, height = 6, left = -2, top = 9 },
		})
		local banners = 0
		for _, object in shown.player.parent:FindFirstChild("Rodustry"):GetChildren() do
			if object.Visible and object.ClassName == "ImageLabel" then
				-- Lune has no value for an image that wasn't set.
				local ok, image = pcall(function()
					return object.Image
				end)
				banners += if ok and image == "rbxassetid://13" then 1 else 0
			end
		end
		assert.truthy(banners > 0)

		-- Every module runs.
		for _, name in { "logic", "control", "renderer", "ui", "netServer", "netClient", "mods", "schematics" } do
			assert.truthy(Vars[name] ~= nil, name)
		end
		assert.equal(getmetatable(Vars.control.input), require("../../src/core/input/DesktopInput"))

		-- The window's size is the scene's.
		shown.player.world.workspace.CurrentCamera.ViewportSize = roblox.Vector2.new(1000, 700)
		shown.frame(1)
		assert.equal(Core.scene:getWidth(), 1000)

		-- A click opens the editor's maps, and they close again.
		shown.click("Editor")
		shown.frame(5)
		assert.equal(Vars.ui.maps:isShown(), true)
		Vars.ui.maps:hide()
		shown.frame(60)
		assert.equal(Vars.ui.maps:isShown(), false)

		-- A click opens the settings, and sounds as the place's pack has it. The rest is silent.
		local first = #shown.heard.made
		shown.click("Settings")
		assert.truthy(#shown.heard.made > first)
		for _, sound in shown.heard.made do
			assert.equal(sound.SoundId, CLICK)
		end
		assert.equal(Vars.ui.settings:isShown(), true)
	end),

	["a phone has the menus, and a warning that it has no more"] = playing(true, function(shown: Shown)
		shown.load()
		shown.frame(30)
		assert.equal(Vars.mobile, true)
		assert.truthy(shown.reads("Settings"))
		assert.equal(getmetatable(Vars.control.input), InputHandler)
		local said = false
		for _, line in shown.logged do
			said = said or string.find(line, "MobileInput isn't ported", 1, true) ~= nil
		end
		assert.equal(said, true)
	end),

	["a place without upstream's files says how to get them"] = function()
		local player = players.setup()
		scenery(player, function() end)
		assert.errors(function()
			entry(player)
		end, "run tools/files before it's built")
	end,
}

return keep({ Core, Vars, FileSystem, Soloud }, tests)
