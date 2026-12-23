--!strict
-- Rodustry: original file (GPL-3.0).
-- The client of a place that has its own way into the world and out of it (roblox/client/Place), as Server.start's straight,
-- menu, paused and onLeave have it.

local assert = require("../assert")
local clients = require("./clients")
local Core = require("../../src/core/arc/Core") :: any
local FileSystem = require("../../src/core/java/FileSystem") :: any
local Frames = require("../../roblox/shared/Frames")
local keep = require("../keep")
local PacketCodec = require("../../src/net/PacketCodec") :: any
local players = require("./players")
local Vars = require("../../src/core/Vars") :: any

type Shown = clients.Shown

local tests = {}

local function says(said: any): (player: players.Player) -> ()
	return function(player: players.Player)
		player.said = {
			straight = said.straight == true,
			leaves = said.leaves == true,
			menu = said.menu,
			paused = said.paused,
		}
	end
end

-- The kinds of the intents the client has sent.
local function sent(shown: Shown): { string }
	local out = {}
	for i, intent in shown.player.sent do
		out[i] = intent.type
	end
	return out
end

-- As the server lets a player out, or turns them away.
local function kick(shown: Shown, why: string)
	local session = 0
	for _, intent in shown.player.sent do
		session = if intent.type == "enter" then intent.session else session
	end
	local data = PacketCodec.write({ call = "kick", overload = 1, reason = why }, true)
	for _, chunk in Frames.stream({ data }) do
		shown.player.remotes.Packets:fire(session, chunk)
	end
	shown.frame(5)
end

-- The desktop's main menu, whose entries stand under one another: the texts of all of them, whether open or not.
local function entries(): { string }
	local out = {}
	for _, button in Vars.ui.menufrag.desktopButtons do
		local text = button.text
		if button.submenu ~= nil then
			local inner = {}
			for _, one in button.submenu do
				table.insert(inner, one.text)
			end
			text ..= ` {table.concat(inner, " ")}`
		end
		table.insert(out, text)
	end
	return out
end

-- The texts of the buttons of a menu, in order, the hidden ones too.
local function buttons(of: any): { string }
	local out = {}
	for _, child in of:getChildren() do
		-- A phone's have the text under the picture.
		local label = if child.getText ~= nil then child else child:getChildren():peek()
		table.insert(out, tostring(label:getText()))
	end
	return out
end

tests["a place whose players go straight in never shows them the main menu"] = clients.playing(
	false,
	function(shown: Shown)
		local seen = false
		repeat
			shown.frame(1)
			seen = seen or shown.reads("Settings")
		until Vars.clientLoaded
		for _ = 1, 40 do
			shown.frame(1)
			seen = seen or shown.reads("Settings")
		end
		assert.equal(seen, false)
		assert.equal(shown.player.sent, { { type = "enter", session = 1, mobile = false, color = "ffa108" } })
		assert.equal(Vars.net:client(), true)

		-- Once they are out, and have read why, the main menu is there.
		kick(shown, "not you")
		shown.frame(120)
		assert.truthy(shown.reads("notyou"))
		assert.equal(shown.reads("Settings"), false)
		assert.equal(sent(shown), { "enter", "leave" })
		shown.click("OK")
		assert.equal(shown.reads("notyou"), false)
		assert.truthy(shown.reads("Settings"))
		-- They stay there until they want in.
		shown.frame(60)
		assert.equal(sent(shown), { "enter", "leave" })
		assert.equal(shown.player.kicked, nil)
	end,
	says({ straight = true })
)

tests["a place that hears of who leaves has them wait to be sent elsewhere, and come back if they aren't"] = clients.playing(
	false,
	function(shown: Shown)
		shown.load()
		shown.frame(30)
		assert.equal(sent(shown), { "enter" })
		-- Whoever is still being let in isn't out, however long it takes.
		shown.frame(300)
		assert.equal(sent(shown), { "enter" })
		assert.equal(Vars.ui.loadfrag:shown(), true)

		-- By the menu in the world.
		Vars.ui.paused:runExitSave()
		Vars.ui.loadfrag:hide()
		shown.frame(60)
		assert.equal(sent(shown), { "enter", "leave", "quit" })
		assert.truthy(shown.reads("Leaving..."))
		assert.equal(shown.reads("Settings"), false)
		-- Nothing more is said, and there is no way back while the place may still be at it.
		shown.frame(60 * 14)
		assert.equal(#shown.player.sent, 3)
		assert.equal(Vars.ui.loadfrag.button.visibleField, false)
		shown.frame(60 * 2)
		assert.equal(Vars.ui.loadfrag.button.visibleField, true)
		assert.equal(#shown.player.sent, 3)
		Vars.ui.loadfrag.button:fireClick()
		shown.frame(10)
		assert.equal(sent(shown), { "enter", "leave", "quit", "enter" })
		assert.equal(shown.reads("Leaving..."), false)

		-- The server lets them out: they read why first.
		kick(shown, "game over")
		shown.frame(120)
		assert.truthy(shown.reads("gameover"))
		assert.equal(sent(shown)[6], nil)
		shown.click("OK")
		assert.equal(sent(shown)[6], "quit")
		assert.truthy(shown.reads("Leaving..."))
	end,
	says({ straight = true, leaves = true })
)

tests["the main menu's Quit leaves for elsewhere too, and a game of one's own doesn't"] = clients.playing(
	false,
	function(shown: Shown)
		shown.load()
		shown.frame(30)
		assert.equal(shown.player.sent, {})
		assert.truthy(shown.reads("Settings"))
		-- A game of their own, which is over.
		Vars.ui.loadfrag:show()
		shown.frame(5)
		Vars.ui.loadfrag:hide()
		shown.frame(5)
		assert.equal(shown.player.sent, {})

		Core.app:exit()
		shown.frame(5)
		assert.equal(sent(shown), { "quit" })
		assert.equal(shown.player.kicked, nil)
		assert.equal(shown.reads("Settings"), false)
		shown.frame(60 * 16)
		Vars.ui.loadfrag.button:fireClick()
		shown.frame(10)
		assert.truthy(shown.reads("Settings"))
		assert.equal(sent(shown), { "quit" })
	end,
	says({ leaves = true })
)

tests["the menus have the entries that the place says, on a computer"] = clients.playing(false, function(shown: Shown)
	shown.load()
	shown.frame(30)
	assert.equal(entries(), { "@play @joingame", "@database.button @about.button", "@settings" })
	assert.equal(shown.reads("Editor"), false)
	assert.truthy(shown.reads("Settings"))

	-- A game of one's own has the whole menu, or there would be no way out of it.
	local paused = Vars.ui.paused
	paused:rebuild()
	assert.equal(#buttons(paused.cont), 7)
	Vars.ui.join:connect("roblox", Vars.port)
	shown.frame(5)
	paused:rebuild()
	-- The first is a campaign's, which isn't seen here.
	assert.equal(buttons(paused.cont), { "@abandon", "@back", "Settings" })
end, says({ menu = { "join", "about", "settings" }, paused = { "settings" } }))

tests["the menus have the entries that the place says, on a phone"] = clients.playing(true, function(shown: Shown)
	shown.load()
	shown.frame(30)
	local container = Vars.ui.menufrag.container
	assert.equal(buttons(container), { "Join Game", "Settings" })
	local paused = Vars.ui.paused
	Vars.ui.join:connect("roblox", Vars.port)
	shown.frame(5)
	paused:rebuild()
	assert.equal(buttons(paused.cont), { "@back", "@load", "@quit" })
end, says({ menu = { "settings", "join" }, paused = { "database", "quit" } }))

return keep({ Core, Vars, FileSystem }, tests)
