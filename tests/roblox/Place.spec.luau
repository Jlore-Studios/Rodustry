--!strict
-- Rodustry: original file (GPL-3.0).
-- The client of a place that has its own way into the world and out of it (roblox/client/Place), as Server.start's straight,
-- menu, paused and onLeave have it.

local fs = require("@lune/fs")

local assert = require("../assert")
local clients = require("./clients")
local Core = require("../../src/core/arc/Core") :: any
local EventType = require("../../src/core/game/EventType") :: any
local Events = require("../../src/core/arc/Events") :: any
local FileSystem = require("../../src/core/java/FileSystem") :: any
local Frames = require("../../roblox/shared/Frames")
local keep = require("../keep")
local GameState = require("../../src/core/core/GameState") :: any
local LightRenderer = require("../../src/core/graphics/LightRenderer") :: any
local PacketCodec = require("../../src/net/PacketCodec") :: any
local players = require("./players")
local Vars = require("../../src/core/Vars") :: any
local Vec2 = require("../../src/core/arc/math/geom/Vec2") :: any
local WorldPack = require("../../src/net/WorldPack")

local State = GameState.State

type Shown = clients.Shown

local tests = {}

local function says(said: any): (player: players.Player) -> ()
	return function(player: players.Player)
		player.said = {
			straight = said.straight == true,
			leaves = said.leaves == true,
			menu = said.menu,
			paused = said.paused,
			source = said.source,
			leastLight = said.leastLight,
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
		local seen, asked = false, false
		repeat
			shown.frame(1)
			seen = seen or shown.reads("Settings")
			asked = asked or (not Vars.clientLoaded and #shown.player.sent > 0)
		until Vars.clientLoaded
		assert.equal(asked, true, "the world is on its way before the game is up")
		for _ = 1, 40 do
			shown.frame(1)
			seen = seen or shown.reads("Settings")
		end
		assert.equal(seen, false)
		local names = WorldPack.id(WorldPack.names())
		assert.equal(
			shown.player.sent,
			{ { type = "enter", session = 1, mobile = false, color = "ffa108", names = names } }
		)
		assert.equal(Vars.net:client(), true)
		-- Nor is what is behind it made.
		assert.equal(Vars.ui.menufrag.renderer, nil)

		-- Once they are out, and have read why, the main menu is there.
		kick(shown, "not you")
		shown.frame(120)
		assert.truthy(shown.reads("notyou"))
		assert.equal(shown.reads("Settings"), false)
		assert.equal(sent(shown), { "enter", "leave" })
		shown.click("OK")
		assert.equal(shown.reads("notyou"), false)
		assert.truthy(shown.reads("Settings"))
		assert.truthy(Vars.ui.menufrag.renderer ~= nil)
		-- They stay there until they want in.
		shown.frame(60)
		assert.equal(sent(shown), { "enter", "leave" })
		assert.equal(shown.player.kicked, nil)
	end,
	says({ straight = true })
)

tests["a place says the least light that its players have at night"] = clients.playing(false, function(shown: Shown)
	local least = LightRenderer.least
	LightRenderer.least = 0
	shown.load()
	assert.equal(least, 0.4)
end, says({ leastLight = 0.4 }))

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

tests["one who can't even begin to go in has the main menu once they have read why"] = clients.playing(
	false,
	function(shown: Shown)
		repeat
			shown.frame(1)
			-- Upstream lets nobody without a name in.
			if Vars.player ~= nil then
				Vars.player.name = ""
			end
		until Vars.clientLoaded
		shown.frame(30)
		assert.equal(sent(shown), {})
		assert.truthy(shown.reads("@noname"))
		assert.equal(shown.reads("Settings"), false)
		shown.click("OK")
		shown.frame(5)
		assert.truthy(shown.reads("Settings"))
	end,
	says({ straight = true })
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
		shown.frame(60)
		assert.truthy(shown.reads("Settings"))
		assert.equal(shown.reads("Leaving..."), false)
		assert.equal(sent(shown), { "quit" })

		-- Nor is that the last time: from the menu into the world, and out of it.
		Vars.ui.join:connect("roblox", Vars.port)
		shown.frame(60)
		assert.equal(sent(shown), { "quit", "enter" })
		Vars.ui.paused:runExitSave()
		Vars.ui.loadfrag:hide()
		shown.frame(60)
		assert.equal(sent(shown), { "quit", "enter", "leave", "quit" })
		assert.truthy(shown.reads("Leaving..."))
		-- Back in the menu once more, they stay there.
		shown.frame(60 * 16)
		Vars.ui.loadfrag.button:fireClick()
		shown.frame(120)
		assert.truthy(shown.reads("Settings"))
		assert.equal(#sent(shown), 4)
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
	-- The credits are here, since the place's main menu has none.
	assert.equal(buttons(paused.cont), { "@back", "@load", "@about.button", "@quit" })
end, says({ menu = { "settings", "join" }, paused = { "database", "quit" } }))

for _, mobile in { false, true } do
	tests[`a player who never sees the main menu reads whose work it is in the world's, on a {if mobile
		then "phone"
		else "computer"}`] = clients.playing(
		mobile,
		function(shown: Shown)
			shown.load()
			shown.frame(30)
			local paused, about = Vars.ui.paused, Vars.ui.about
			assert.equal(Vars.net:client(), true)
			paused:show()
			shown.frame(30)
			assert.truthy(table.find(buttons(paused.cont), "@about.button") ~= nil)
			local function press(of: any, text: string)
				local at = table.find(buttons(of), text)
				of:getChildren():get((at :: number) - 1):fireClick()
			end
			press(paused.cont, "@about.button")
			shown.frame(30)
			assert.equal(about:isShown(), true)
			local text = tostring(about.cont:getChildren():first():getText())
			for _, part in
				{
					"unofficial port of Mindustry",
					"An unofficial port of Mindustry by Anuke and contributors, who aren't affiliated with it and don't endorse it.",
					"Copyright (C) Anuke and contributors",
					"Copyright (C) 2026 Jlore Studios",
					"GNU General Public License, version 3",
					"with no warranty",
					"you may copy, change and share it",
					"parts of Arc (Apache License 2.0)",
					"Source code: on GitHub, Somebody/TheirPlace, release 5.",
				}
			do
				assert.truthy(string.find(text, part, 1, true), part)
			end
			-- One page: no other with credits, and no address.
			assert.equal(buttons(about.buttons), { "@back", "License" })
			for _, pattern in { "://", "www%.", "@%w" } do
				assert.equal(string.find(text, pattern), nil, pattern)
			end
			-- All of the license, down to its end.
			press(about.buttons, "License")
			-- A few paragraphs come in each frame (LicensePage.spec).
			shown.frame(90)
			local all = {}
			for _, child in Core.scene.root:getChildren() do
				if child.title ~= nil and tostring(child.title:getText()) == "GNU General Public License" then
					local pane = child.cont:getChildren():first()
					assert.truthy(pane:getHeight() > 100 and pane.widget:getHeight() > pane:getHeight() * 3)
					local first = pane.widget:getChildren():first()
					assert.truthy(first.x + first:getWidth() <= pane.areaWidth, "clear of the bar")
					for _, paragraph in pane.widget:getChildren() do
						table.insert(all, tostring(paragraph:getText()))
					end
				end
			end
			assert.truthy(string.find(all[1], "word for word", 1, true))
			assert.equal(all[2], "GNU GENERAL PUBLIC LICENSE Version 3, 29 June 2007")
			assert.truthy(table.find(all, "END OF TERMS AND CONDITIONS") ~= nil)
			assert.truthy(
				table.find(all, "The parts of Arc are under this license:") :: number
					> table.find(all, "END OF TERMS AND CONDITIONS") :: number
			)
			-- Word for word, but for the addresses.
			local function words(path: string): string
				local whole = string.gsub(fs.readFile(path), "<https?://[^>]+>", "(web address)")
				whole = string.gsub(string.gsub(whole, "https?://%S+", "(web address)"), "%s+", " ")
				return (string.gsub(string.gsub(whole, "^ ", ""), " $", ""))
			end
			assert.truthy(
				string.gsub(table.concat(all, " ", 2), "%[%[", "[")
					== `{words("LICENSE")} The parts of Arc are under this license: {words("licenses/Apache-2.0.txt")}`
			)
			-- Roblox allows no other site's address in a game.
			for _, paragraph in all do
				assert.equal(string.find(paragraph, "://", 1, true), nil, paragraph)
			end
		end,
		says({
			straight = true,
			paused = { "quit" },
			source = "on GitHub, Somebody/TheirPlace, release 5",
		})
	)
end

-- The texts of the buttons of a menu, row by row. One that takes two columns has a 2 after it.
local function rows(of: any): { { string } }
	local out: { { string } } = { {} }
	for _, cell in of:getCells() do
		local child = cell:get()
		if child ~= nil then
			local label = if child.getText ~= nil then child else child:getChildren():peek()
			local columns = if cell.colspanField == 1 then "" else ` {cell.colspanField}`
			table.insert(out[#out], tostring(label:getText()) .. columns)
		end
		if cell:isEndRow() then
			table.insert(out, {})
		end
	end
	if #out[#out] == 0 then
		table.remove(out)
	end
	return out
end

tests["the entries that a place leaves fill the rows of a phone's menu, either way up"] = clients.playing(
	true,
	function(shown: Shown)
		shown.load()
		shown.frame(30)
		local menu = Vars.ui.menufrag
		menu:addButton("Shop", function() end)
		local function turned(width: number, height: number): { { string } }
			shown.player.camera.ViewportSize = { X = width, Y = height } :: any
			shown.frame(5)
			Events.fire(EventType.ResizeEvent.new())
			assert.equal(Core.graphics:isPortrait(), width < height)
			return rows(menu.container)
		end
		assert.equal(
			turned(1280, 720),
			{ { "Join Game", "@customgame", "@loadgame", "Editor" }, { "Settings", "Shop", "@quit" } }
		)
		local wide = menu.container:getMarginTop()
		assert.equal(
			turned(720, 1280),
			{ { "@loadgame", "@customgame" }, { "Join Game", "Editor" }, { "Settings", "Shop" }, { "@quit" } }
		)
		assert.truthy(menu.container:getMarginTop() < wide)
	end,
	says({ menu = { "quit", "settings", "editor", "load", "custom", "join" } })
)

tests["at a computer a player sees how to open the menu, and by which key"] = clients.playing(
	false,
	function(shown: Shown)
		shown.load()
		shown.frame(30)
		-- In the main menu there is none.
		assert.equal(shown.reads("MenuBackspace"), false)
		Vars.state:set(State.playing)
		shown.frame(60)
		local paused = Vars.ui.paused
		assert.truthy(shown.reads("MenuBackspace"))
		-- Over the box with the waves, which begins right under it, both at the left edge.
		local function corner(name: string): { number }
			local at = Core.scene:find("overlaymarker"):find(name):localToStageCoordinates(Vec2.new(0, 0))
			return { at.x, at.y }
		end
		local button, box = corner("menu"), corner("statustable")
		local height = Core.scene:find("statustable").height
		assert.equal(button[1], 0)
		assert.equal(box[1], 0)
		assert.truthy(button[2] >= box[2] + height and button[2] < box[2] + height + 10)
		assert.equal(paused:isShown(), false)
		shown.click("MenuBackspace")
		assert.equal(paused:isShown(), true)
		paused:hide()
		shown.frame(60)
		-- The key that it names.
		shown.player.uis.InputBegan:fire(players.event("Keyboard", "Backspace"), false)
		shown.frame(2)
		shown.player.uis.InputEnded:fire(players.event("Keyboard", "Backspace"), false)
		shown.frame(30)
		assert.equal(paused:isShown(), true)
		paused:hide()
		-- It goes with the rest of what is on the screen.
		Vars.ui.hudfrag:toggleMenus()
		shown.frame(60)
		assert.equal(shown.reads("MenuBackspace"), false)
	end
)

tests["a phone has upstream's button for the menu, and no other"] = clients.playing(true, function(shown: Shown)
	shown.load()
	Vars.state:set(State.playing)
	shown.frame(60)
	assert.truthy(Core.scene:find("mobile buttons"):find("menu") ~= nil)
	assert.equal(shown.reads("MenuBackspace"), false)
end)

tests["a list of which a place leaves nothing isn't in a computer's menu"] = clients.playing(
	false,
	function(shown: Shown)
		shown.load()
		shown.frame(30)
		assert.equal(entries(), { "@settings" })
	end,
	says({ menu = { "settings" } })
)

tests["a button that is alone in its row of the paused menu has all of it"] = clients.playing(
	false,
	function(shown: Shown)
		shown.load()
		shown.frame(30)
		local paused = Vars.ui.paused
		Vars.ui.join:connect("roblox", Vars.port)
		shown.frame(5)
		local function with(names: { string }): { { string } }
			paused.entries = {}
			for _, name in names do
				paused.entries[name] = true
			end
			paused:rebuild()
			local out = rows(paused.cont)
			-- A campaign's, which isn't seen here.
			assert.equal(table.remove(out, 1), { "@abandon 2" })
			return out
		end
		assert.equal(with({}), { { "@back 2" } })
		assert.equal(with({ "save" }), { { "@back 2" }, { "@savegame 2" } })
		assert.equal(with({ "settings", "load" }), { { "@back", "Settings" }, { "@loadgame 2" } })
		assert.equal(with({ "settings", "save", "load" }), { { "@back", "Settings" }, { "@savegame", "@loadgame" } })
	end,
	says({ paused = {} })
)

return keep({ Core, Vars, FileSystem }, tests)
