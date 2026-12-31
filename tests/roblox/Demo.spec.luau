--!strict
-- Rodustry: original file (GPL-3.0).
-- The demo place's two entry scripts, run under Lune (tests/roblox/host.luau): the server has its world, which a player
-- joins, and the client loads the game and opens its main menu, through the real renderer and interface. And a scene of
-- shapes on parts, without a game.

local Api = require("../../src/api")
local assert = require("../assert")
local ByteBuffer = require("../../src/core/java/ByteBuffer")
local Events = require("../../src/core/arc/Events") :: any
local EventType = require("../../src/core/game/EventType") :: any
local Groups = require("../../src/core/gen/Groups") :: any
local Host = require("../../src/api/Host")
local keep = require("../keep")
local NetworkIO = require("../../src/core/net/NetworkIO") :: any
local FileSystem = require("../../src/core/java/FileSystem") :: any
local clients = require("./clients")
local host = require("./host")
local place = require("./place")
local players = require("./players")
local roblox: any = require("@lune/roblox")
local CrowdUnits: any = require("../../src/view/CrowdUnits")
local Core = require("../../src/core/arc/Core") :: any
local Scl = require("../../src/core/arc/scene/ui/layout/Scl") :: any
local Soloud = require("../../src/core/arc/audio/Soloud") :: any
local Space = require("../../roblox/shared/Space")
local Team = require("../../src/core/game/Team") :: any
local Threads = require("../../src/core/arc/util/Threads") :: any
local Vars = require("../../src/core/Vars") :: any
local Version = require("../../src/core/core/Version") :: any

local tests = {
	["a player joins the demo place's world, and its waves come"] = function()
		local it = place.new()
		local world = it.server
		local heartbeat = clients.signal()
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
		local test = coroutine.running()
		world.task = {
			-- Nothing passes the time here but the test's thread, in which the place's script starts the server and waits for it.
			wait = function(): number
				if coroutine.running() ~= test then
					coroutine.yield()
				end
				return 0
			end,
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
			world.load("roblox/demo/server.server")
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
			assert.equal((ana.read(ana.packets[1]) :: any).kind.name, "WorldStream")
			heartbeat.fire(3 / 60)
			-- Late by 3 ticks, which are one update.
			assert.near(Vars.state.tick, 3, 1e-3)
			assert.equal(Vars.state.updateId, 1)
			for _ = 1, 60 do
				heartbeat.fire(1 / 60)
			end
			assert.near(Vars.state.tick, 63, 1e-3)
			assert.equal(Vars.state.updateId, 61)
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
		local folder = clients.scenery(player, function(count)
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

	["the client loads the game and opens its main menu"] = clients.playing(false, function(shown: clients.Shown)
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
		assert.equal(shown.player.world.services.GuiService.TouchControlsEnabled, false)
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
		-- There is no way to Discord.
		local banners = 0
		for _, object in clients.interface(shown.player) do
			if object.Visible and object.ClassName == "ImageLabel" then
				-- Lune has no value for an image that wasn't set.
				local ok, image = pcall(function()
					return object.Image
				end)
				banners += if ok and image == "rbxassetid://13" then 1 else 0
				assert.truthy(not ok or image ~= "rbxassetid://14")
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
			assert.equal(sound.SoundId, clients.CLICK)
		end
		assert.equal(Vars.ui.settings:isShown(), true)

		-- The About dialog has no links, and says where the source is, after another size of screen too.
		Vars.ui.settings:hide()
		Vars.ui.about:show()
		shown.frame(30)
		assert.truthy(shown.reads("License"))
		assert.equal(shown.reads("Credits"), false, "upstream's page of credits has an address")
		assert.truthy(shown.reads("Jlore-Studios/Rodustry."))
		Events.fire(EventType.ResizeEvent.new())
		shown.frame(2)
		assert.truthy(shown.reads("Jlore-Studios/Rodustry."))
		Vars.ui.about:hide()
		shown.frame(30)

		-- So does the campaign's.
		shown.click("Play")
		shown.click("Campaign")
		shown.frame(30)
		assert.equal(Vars.ui.planet:isShown(), true)

		-- Roblox's chat is where the players talk, below what the game has at the top left.
		local window = shown.player.world.services.TextChatService.window
		assert.equal(window.VerticalAlignment, (roblox.Enum :: any).VerticalAlignment.Center)
	end),

	["a language that a player chose is there on their next visit"] = function()
		local files: { [string]: buffer } = {}
		local function visit(play: (shown: clients.Shown) -> ())
			clients.playing(false, function(shown: clients.Shown)
				shown.load()
				shown.frame(30)
				play(shown)
			end, function(player: players.Player)
				local all = table.clone(player.files :: any)
				all.locales = "en\nde"
				all["bundles/bundle_de.properties"] = "settings = Einstellungen"
				player.files = all
				player.kept = files
			end)()
		end
		visit(function(shown: clients.Shown)
			assert.truthy(shown.reads("Settings"))
			Vars.ui.language:show()
			shown.frame(30)
			shown.click("Deutsch")
			-- Long enough for what changed to go to the server.
			shown.frame(1200)
			local world = shown.player.world
			local KeptFiles, Frames = world.load("roblox/shared/KeptFiles"), world.load("roblox/shared/Frames")
			local reader = Frames.Reader.new()
			for _, chunk in shown.player.changes do
				for _, packet in reader:read(chunk) do
					local change = KeptFiles.change(packet)
					files[change.name] = change.bytes
				end
			end
		end)
		visit(function(shown: clients.Shown)
			assert.truthy(shown.reads("Einstellungen"))
			assert.truthy(not shown.reads("Settings"))
			-- What the language lacks is English.
			assert.truthy(shown.reads("Editor"))
		end)
	end,

	["a line in the console says that nothing runs it"] = clients.playing(false, function(shown: clients.Shown)
		shown.load()
		local console = Vars.ui.consolefrag
		Core.settings:put("console", true)
		console.shownField = true
		console:toggle()
		shown.frame(5)
		console.chatfield:setText("1 + 1")
		console:toggle()
		shown.frame(5)
		assert.truthy(shown.reads(">1+1"))
		assert.truthy(shown.reads("Rodustrycan'trunJavaScript."))
	end),

	["the settings rest after each one that is made"] = clients.playing(false, function(shown: clients.Shown)
		shown.load()
		local rests = 0
		Threads.setRest(function()
			rests += 1
		end)
		local made: any = (require :: any)("../../src/core/ui/dialogs/SettingsMenuDialog").new()
		local count = 0
		for _, page in { made.game, made.graphics, made.sound, made.dev } do
			count += page:getSettings().size
		end
		assert.truthy(count > 40, tostring(count))
		assert.equal(rests, count)
	end),

	["a phone has the menus, and fingers play"] = clients.playing(true, function(shown: clients.Shown)
		shown.player.world.workspace.CurrentCamera.ViewportSize = roblox.Vector2.new(844, 374)
		shown.load()
		shown.frame(30)
		assert.equal(Vars.mobile, true)
		-- There are 360 points between the bars, and upstream's dialogs need 500 units at most.
		assert.near(Scl.scl(1), 2 / 3, 1e-6)
		assert.truthy((374 - 14) / Scl.scl(1) >= 500)
		assert.truthy(shown.reads("Settings"))
		assert.truthy(getmetatable(Vars.control.input) == require("../../src/core/input/MobileInput"))
		-- A unit that was passed over goes where it belongs before a snapshot has it go on from there.
		local NetClient: any, FarUnits: any =
			(require :: any)("../../src/core/core/NetClient"), (require :: any)("../../src/view/FarUnits")
		assert.truthy(NetClient.hears ~= nil and NetClient.hears == FarUnits.catch)
		assert.truthy((CrowdUnits.FROM or 0) >= 20, "a crowd is many")
	end),

	["a place without upstream's files says how to get them"] = function()
		-- The phone's scale went with it.
		assert.equal(Scl.getProduct(), 1)
		local player = players.setup()
		clients.scenery(player, function() end)
		assert.errors(function()
			clients.entry(player)
		end, "run tools/files before it's built")
	end,
}

return keep({ Core, Vars, FileSystem, Soloud }, tests)
