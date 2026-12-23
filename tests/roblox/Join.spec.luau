--!strict
-- Rodustry: original file (GPL-3.0).
-- A player joins the server's world from the main menu: the whole client (clients.luau), given what the demo place's
-- server sent another machine (place.luau). Both are the port, which holds one game at a time, so the server plays first.

local assert = require("../assert")
local clients = require("./clients")
local Core = require("../../src/core/arc/Core") :: any
local FileChooser = require("../../src/core/ui/FileChooser") :: any
local FileSystem = require("../../src/core/java/FileSystem") :: any
local Frames = require("../../roblox/shared/Frames")
local Groups = require("../../src/core/gen/Groups") :: any
local Host = require("../../src/api/Host")
local keep = require("../keep")
local KeptFiles = require("../../roblox/shared/KeptFiles")
local PacketCodec = require("../../src/net/PacketCodec") :: any
local place = require("./place")
local rounds = require("../../roblox/server/Rounds")
local Team = require("../../src/core/game/Team") :: any
local UI = require("../../src/core/core/UI") :: any
local Vars = require("../../src/core/Vars") :: any
local Version = require("../../src/core/core/Version") :: any

type Fired = { remote: string, args: { any } }

-- What the server fires at a player who enters, in each of so many ticks, and what it says of itself then.
local function serve(ticks: number): ({ { Fired } }, any)
	local it = place.new()
	local server = it.server
	local fired: { Fired } = {}
	for _, name in { "Events", "Packets", "Snapshots" } do
		local remote = it.remotes[name]
		local fire = remote.FireClient
		remote.FireClient = function(self: any, player: any, ...: any)
			table.insert(fired, { remote = name, args = { ... } })
			fire(self, player, ...)
		end
	end
	local game: any
	local texts = server
		.load("roblox/server/Texts")
		.new(server.load("roblox/server/TextFilter").new(), it.clock, function() end)
	local link = server.load("roblox/server/Link").new(function(player: any, intent: buffer)
		game:take(player, intent)
	end, it.clock)
	game = server.load("roblox/server/Game").new({
		link = link,
		texts = texts,
		clock = it.clock,
		rounds = rounds,
		name = "Rodustry",
		most = 30,
	})
	local by: { { Fired } } = {}
	-- As its entry script does. The client names the same one.
	local version = table.clone(Version)
	Version.init(Version.RODUSTRY)
	local ok, err = xpcall(function()
		local ana = it.machine("ana", "Ana")
		ana.link:enter({ color = "ff8000" })
		by[1] = fired
		fired = {}
		ana.link:send({ type = "connectConfirm" })
		for i = 1, ticks do
			it.now += 1 / 60
			game:tick()
			by[i + 1] = fired
			fired = {}
		end
	end, debug.traceback)
	local tile = Team.sharded:core().tile
	local state = {
		width = Vars.world:width(),
		height = Vars.world:height(),
		x = tile.x,
		y = tile.y,
		about = it.remotes.About.Value,
	}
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
	return by, state
end

local tests = {}

tests["from the menu into the server's world, and out again"] = function()
	local by, state = serve(90)
	clients.playing(false, function(shown: clients.Shown)
		local player = shown.player
		-- What the server's first session heard, as if in another one.
		local function fire(all: { Fired }, session: number?)
			for _, one in all do
				if one.remote == "Events" then
					player.remotes.Events:fire(table.unpack(one.args))
				else
					player.remotes[one.remote]:fire(session or 1, one.args[2])
				end
			end
		end
		local function sent(kind: string): number
			local count = 0
			for _, intent in player.sent do
				count += if intent.type == kind then 1 else 0
			end
			return count
		end
		shown.load()
		shown.frame(30)
		assert.equal(Vars.player.name, "Ana")
		assert.equal(#player.sent, 0)

		shown.click("Play")
		shown.click("JoinGame")
		assert.equal(Vars.ui.join:isShown(), true)
		assert.truthy(shown.reads("Rodustry"))
		-- The server hasn't said what its map is, and then it has.
		assert.truthy(shown.reads("Map:Unknown"))
		player.about.Value = state.about
		Vars.ui.join:hide()
		shown.frame(30)
		Vars.ui.join:show()
		shown.frame(30)
		shown.click("Map:Ridges/Survival")
		assert.equal(#player.sent, 1)
		-- Upstream's first color of a player's, the setting's default.
		assert.equal(player.sent[1], { type = "enter", session = 1, mobile = false, color = "ffa108" })
		assert.equal(Vars.net:client(), true)

		fire(by[1])
		shown.frame(5)
		assert.equal(sent("connectConfirm"), 1)
		assert.equal(Vars.state:isGame(), true)
		assert.equal({ Vars.world:width(), Vars.world:height() }, { state.width, state.height })
		for i = 2, #by do
			fire(by[i])
			shown.frame(1)
		end
		assert.equal(Vars.player.unit.type.name, "alpha")
		assert.equal({ Vars.player:core().tile.x, Vars.player:core().tile.y }, { state.x, state.y })
		assert.truthy(Groups.unit:size() > 0)
		-- One each 66 ms, by the machine's own clock.
		assert.truthy(sent("clientSnapshot") > 0)
		assert.equal(Vars.ui.join:isShown(), false)
		assert.equal(Vars.ui.loadfrag.table.visibleField, false)
		for _, warned in player.world.warnings do
			-- The test's Roblox makes no images.
			assert.truthy(string.find(warned, "no triangles") or string.find(warned, "no image for a buffer"), warned)
		end
		assert.equal(#shown.logged, 4, table.concat(shown.logged, "\n"))

		player.remotes.Events:fire("textRefused", "soon")
		shown.frame(5)
		assert.truthy(shown.reads("Waitaminutebeforeyouchangethistextagain."))
		-- It is there for five seconds.
		shown.frame(60 * 5)
		assert.truthy(not shown.reads("Waitaminutebeforeyouchangethistextagain."))
		player.remotes.Events:fire("textRefused", "other")
		shown.frame(5)
		assert.truthy(shown.reads("Thistextwasn'ttaken:other"))
		assert.equal(Core.app:getClipboardText(), nil)

		-- The program of a processor that wasn't taken is in the clipboard. Later refusals aren't of it.
		local logic, changed = Vars.ui.logic, {}
		local function edit(from: string, to: string)
			logic:show(from, nil, false, function(code: string)
				table.insert(changed, code)
			end)
			logic.canvas:load(to)
			logic:hide()
			shown.frame(10)
		end
		edit("end\n", "end\n")
		player.remotes.Events:fire("textRefused", "soon")
		assert.equal(Core.app:getClipboardText(), nil)
		edit("end\n", "stop\n")
		assert.equal(changed, { "stop\n" })
		player.remotes.Events:fire("textRefused", "chat")
		assert.equal(Core.app:getClipboardText(), nil)
		player.remotes.Events:fire("textRefused", "soon")
		assert.equal(Core.app:getClipboardText(), "stop\n")
		Core.app:setClipboardText("")
		player.remotes.Events:fire("textRefused", "soon")
		assert.equal(Core.app:getClipboardText(), "")

		-- A program that waits on the server is kept for when it is refused later, whatever was written since.
		local one, other = { x = 1, y = 2 }, { x = 3, y = 4 }
		shown.frame(60 * 5)
		edit("end\n", "set one 1\n")
		player.remotes.Events:fire("textWaits", one)
		shown.frame(5)
		assert.truthy(shown.reads("Saved.Withnewwordsinit,itstartsinaminuteorso."))
		edit("end\n", "set two 1\n")
		player.remotes.Events:fire("textWaits", other)
		edit("end\n", "set three 1\n")
		player.remotes.Events:fire("textRefused", { why = "code", build = one })
		assert.equal(Core.app:getClipboardText(), "set one 1\n")
		player.remotes.Events:fire("textRefused", { why = "filter", build = other })
		assert.equal(Core.app:getClipboardText(), "set two 1\n")
		player.remotes.Events:fire("textRefused", { why = "filter", build = other })
		assert.equal(Core.app:getClipboardText(), "set two 1\n")
		player.remotes.Events:fire("textRefused", "often")
		assert.equal(Core.app:getClipboardText(), "set three 1\n")

		-- What a processor prints on a message is there once the server says what Ana may see of it.
		local asked: { string } = {}
		player.world.replicated.RodustryPrinted = {
			InvokeServer = function(_self: any, text: string): string
				table.insert(asked, text)
				return "the filter's"
			end,
		}
		assert.equal(UI.shown("a word"), "the filter's")
		assert.equal(UI.shown("a word"), "the filter's")
		assert.equal(asked, { "a word" })
		assert.equal(UI.shown("12 / 50"), "12 / 50")

		-- Out to the menu. What is still on its way isn't for the menu.
		Vars.ui.paused:runExitSave()
		shown.frame(30)
		assert.equal(Vars.state:isMenu(), true)
		assert.equal(sent("leave"), 1)
		fire(by[1])
		shown.frame(5)
		assert.equal(Vars.state:isMenu(), true)

		-- And in again, where a packet that can't be read ends it, with a message.
		Vars.ui.join:connect("roblox", Vars.port)
		shown.frame(5)
		local session = player.sent[#player.sent].session
		assert.truthy(session > 1)
		fire(by[1], session)
		shown.frame(5)
		assert.equal(sent("connectConfirm"), 2)
		assert.equal(Vars.state:isGame(), true)
		for _, chunk in Frames.stream({ buffer.fromstring("\255\255\255") }) do
			player.remotes.Packets:fire(session, chunk)
		end
		shown.frame(5)
		assert.equal(Vars.state:isMenu(), true)
		assert.equal(sent("leave"), 2)
	end)()
end

tests["what the server had to say of one world isn't over the next one"] = function()
	local by = serve(2)
	clients.playing(false, function(shown: clients.Shown)
		local function fire(all: { Fired })
			for _, one in all do
				if one.remote ~= "Events" then
					shown.player.remotes[one.remote]:fire(1, one.args[2])
				end
			end
		end
		local function notice(message: string)
			for _, chunk in Frames.stream({ PacketCodec.write({ call = "infoMessage", message = message }, true) }) do
				shown.player.remotes.Packets:fire(1, chunk)
			end
			shown.frame(30)
			assert.truthy(shown.reads(message))
		end
		shown.load()
		shown.frame(30)
		Vars.ui.join:connect("roblox", Vars.port)
		shown.frame(5)
		fire(by[1])
		shown.frame(30)
		assert.equal(Vars.state:isGame(), true)

		-- One that they have read, and one that is open as the next world comes, beside a dialog of their own.
		notice("welcome")
		shown.click("OK")
		shown.frame(60)
		assert.equal(shown.reads("welcome"), false)
		Vars.ui.settings:show()
		shown.frame(30)
		notice("gameover")
		fire(by[1])
		shown.frame(60)
		assert.equal(Vars.state:isGame(), true)
		assert.equal(shown.reads("gameover"), false)
		assert.equal(Vars.ui.settings:isShown(), true)
		-- What comes after the world is of it.
		notice("begun")
		shown.frame(60)
		assert.truthy(shown.reads("begun"))
	end)()
end

tests["what a player keeps, and the packs of the place"] = function()
	local kept: { [string]: buffer } = {}
	clients.playing(false, function(shown: clients.Shown)
		shown.load()
		Core.settings:put("fpscap", 75)
		Core.settings:put("name", "someone else")
		shown.frame(60 * 11)
		local reader = Frames.Reader.new()
		for _, chunk in shown.player.changes do
			for _, packet in reader:read(chunk) do
				local change: any = KeptFiles.change(packet)
				kept[change.name] = change.bytes
			end
		end
		assert.truthy(kept["settings.bin"] ~= nil)
		assert.equal(Vars.ui:hasAnnouncement(), false)
	end)()
	clients.playing(false, function(shown: clients.Shown)
		shown.load()
		shown.frame(30)
		assert.equal(Core.settings:getInt("fpscap"), 75)
		-- Roblox says who a player is.
		assert.equal(Vars.player.name, "Ana")
		local logos = 0
		for _, object in shown.player.parent:FindFirstChild("Rodustry"):GetChildren() do
			if object.Visible and object.ClassName == "ImageLabel" then
				local ok, image = pcall(function()
					return object.Image
				end)
				logos += if ok and image == "rbxassetid://21" then 1 else 0
			end
		end
		assert.truthy(logos > 0)
	end, function(player)
		player.kept = kept
		player.packs.menu =
			{ sprites = { ["icon-font/play"] = { image = "rbxassetid://21", width = 89, height = 50 } }, sounds = {} }
	end)()
end

tests["a player is told what isn't kept"] = clients.playing(false, function(shown: clients.Shown)
	local function tell(name: string, data: any)
		shown.player.remotes.Events:fire(name, data)
		shown.frame(10)
	end
	-- Before the game is there, it waits.
	tell("notKept", "maps/a.msav")
	shown.load()
	shown.frame(10)
	assert.truthy(shown.reads("Thereisnoroom"))
	shown.click("OK")
	assert.truthy(shown.reads("Yoursettings"))
	shown.click("OK")
	Vars.ui.host:show()
	shown.frame(10)
	assert.truthy(shown.reads("Nobodycanjoin"))
	shown.click("OK")
	assert.equal(Vars.ui.host:isShown(), false)
	Vars.ui.mods:show()
	shown.frame(10)
	assert.truthy(shown.reads("Rodustryhasnomods"))
	shown.click("OK")
	assert.equal(Vars.ui.mods:isShown(), false)
	-- A map's file, a folder and a web page.
	FileChooser.open({ "msav" }):submit(function() end)
	shown.frame(10)
	assert.truthy(shown.reads("yourdevice."))
	shown.click("OK")
	assert.equal(Core.app:openFolder("saves"), false)
	shown.frame(10)
	assert.truthy(shown.reads("yourdevice."))
	shown.click("OK")
	assert.equal(Core.app:openURI("https://example.com"), true)
	shown.frame(10)
	assert.truthy(shown.reads("pages."))
	shown.click("OK")
	tell("notKept", "saves/1.msav")
	assert.truthy(shown.reads("Thereisnoroom"))
	shown.click("OK")
	tell("notKept", nil)
	assert.truthy(shown.reads("Whatyouchange"))
	assert.equal(shown.player.changes, {})
end, function(player)
	player.saving = false
end)

return keep({ Core, Vars, FileSystem }, tests)
