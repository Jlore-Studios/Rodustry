--!strict
-- Rodustry: original file (GPL-3.0).
-- Every screen that a player can reach, by name, and how to open it (Screens.spec and its kin).
--
--   everyscreen.MENU, GAME, EDITOR     the screens of the main menu, of a game and of the map editor
--   everyscreen.visit(it, screen)      opens it twice, resizes it, leaves it, and returns what was wrong, a line each
local Administration = require("../../src/core/net/Administration") :: any
local Color = require("../../src/core/arc/graphics/Color") :: any
local Core = require("../../src/core/arc/Core") :: any
local Player = require("../../src/core/entities/Player") :: any
local Gamemode = require("../../src/core/game/Gamemode") :: any
local IconSelectDialog = require("../../src/core/ui/dialogs/IconSelectDialog") :: any
local LaunchLoadoutDialog = require("../../src/core/ui/dialogs/LaunchLoadoutDialog") :: any
local Loadouts = require("../../src/core/content/Loadouts") :: any
local MapObjectivesDialog = require("../../src/core/editor/MapObjectivesDialog") :: any
local MapPlayDialog = require("../../src/core/ui/dialogs/MapPlayDialog") :: any
local Menus = require("../../src/core/ui/Menus") :: any
local Rules = require("../../src/core/game/Rules") :: any
local screens = require("./screens")
local Seq = require("../../src/core/arc/struct/Seq") :: any
local Table = require("../../src/core/arc/scene/ui/layout/Table") :: any
local Team = require("../../src/core/game/Team") :: any
local Throwable = require("../../src/core/java/Throwable") :: any
local Vars = require("../../src/core/Vars") :: any
local Weather = require("../../src/core/type/Weather") :: any

local everyscreen = {}

export type Screen = {
	name: string,
	open: (it: screens.Screens) -> (),
	-- How a player leaves it, where it isn't by a button that says so.
	close: ((it: screens.Screens) -> ())?,
	-- What to look at, if it isn't what lies on top.
	root: (() -> any)?,
	-- What it lies over, if it isn't all of the screen.
	base: (() -> any)?,
}

local function dialog(name: string): Screen
	return {
		name = name,
		open = function()
			Vars.ui[name]:show()
		end,
	}
end

local function nothing() end

-- A dialog that something opens with what it is about.
local function shown(name: string, open: (it: screens.Screens) -> ()): Screen
	return { name = name, open = open }
end

-- A screen that a button in the last one opens.
local function through(name: string, open: () -> (), ...: string): Screen
	local words = { ... }
	return shown(name, function(it)
		open()
		it.settle()
		for _, word in words do
			local button = screens.find(word)
			if button == nil then
				error(`no button "{word}"`)
			end
			it.press(button)
		end
	end)
end

local function settings()
	Vars.ui.settings:show()
end

local function firstMap(): any
	return Vars.maps:all():first()
end

local LONG = "What a server says can be long, and then it takes several lines, on a phone as well as on a computer."

everyscreen.MENU = {
	{ name = "the menu", open = nothing, close = nothing },
	dialog("effects"),
	dialog("controls"),
	dialog("join"),
	dialog("load"),
	dialog("custom"),
	dialog("language"),
	dialog("database"),
	dialog("settings"),
	through("settings: game", settings, "Game"),
	through("settings: graphics", settings, "Graphics"),
	through("settings: sound", settings, "Sound"),
	through("settings: data", settings, "Game Data"),
	dialog("about"),
	dialog("maps"),
	dialog("planet"),
	dialog("research"),
	dialog("mods"),
	dialog("schematics"),
	shown("a map to play", function()
		MapPlayDialog.new():showMap(firstMap())
	end),
	shown("custom rules", function()
		local play = MapPlayDialog.new()
		play.dialog:showRules(Rules.new(), Rules.new)
	end),
	shown("a map", function()
		Vars.ui.maps:showMap(firstMap())
	end),
	shown("a color", function()
		Vars.ui.picker:showColor(Color.red, true, nothing)
	end),
	shown("a color without alpha", function()
		Vars.ui.picker:showColor(Color.red, false, nothing)
	end),
	shown("a full text", function()
		Vars.ui.fullText:showText("@objective", string.rep(LONG .. " ", 20))
	end),
	shown("campaign rules", function()
		Vars.ui.campaignRules:showPlanet(Vars.content:planet("serpulo"))
	end),
	shown("a trace", function()
		local info = Administration.TraceInfo.new(
			"127.0.0.1",
			"abcdefghijklmnopqrstuv==",
			"en_US",
			false,
			true,
			12,
			2,
			{ "127.0.0.1", "127.0.0.2" },
			{ "Ana", "Bo" }
		)
		Vars.ui.traces:show(Vars.player, info)
	end),
	dialog("bans"),
	dialog("admins"),
	shown("a message", function()
		Vars.ui:showInfo(LONG)
	end),
	shown("an error", function()
		Vars.ui:showErrorMessage(LONG)
	end),
	shown("an exception", function()
		Vars.ui:showException("@editor.errorload", Throwable.new("java.io.IOException", LONG))
	end),
	shown("a question", function()
		Vars.ui:showConfirm("@confirm", LONG, nothing)
	end),
	shown("a text", function()
		Vars.ui:showText("A title", LONG)
	end),
	shown("a small text", function()
		Vars.ui:showSmall("A title", "A text.")
	end),
	shown("a server's menu", function()
		Menus.menu(3, "Shop", LONG, { { "Copper", "Lead", "Graphite" }, { "Titanium" }, { "Close" } })
	end),
	shown("a server's long menu", function()
		local options = {}
		for i = 1, 20 do
			options[i] = { `Option {i}` }
		end
		Menus.menu(3, "Shop", LONG, options)
	end),
} :: { Screen }

for _, name in
	{
		"item:copper",
		"block:duo",
		"block:multiplicative-reconstructor",
		"unit:quell",
		"liquid:water",
		"statusEffect:wet",
	}
do
	local kind, what = string.match(name, "^(%w+):(.+)$")
	table.insert(
		everyscreen.MENU,
		shown(name, function()
			Vars.ui.content:show(Vars.content[kind](Vars.content, what))
		end)
	)
end

-- A world to play in, of the player's own: the first map in the list, in the sandbox, with others in it.
function everyscreen.play(it: screens.Screens)
	local rules = firstMap():applyRules(Gamemode.sandbox)
	Vars.control:playMap(firstMap(), rules)
	for _ = 1, 60 do
		it.settle()
		if Vars.state:isGame() and not Vars.player:dead() then
			return
		end
	end
	error("the player isn't in the world")
end

-- A player who has been here for a while: schematics with tags, saves, a map of their own.
function everyscreen.fill(it: screens.Screens)
	local Schematics = require("../../src/core/game/Schematics") :: any
	for i = 1, 12 do
		local schematic = Schematics.readBase64(Loadouts.text.basicShard)
		schematic.tags:put("name", `Schematic {i}`)
		schematic.labels:add(`tag {i}`)
		Vars.schematics:add(schematic)
		Vars.ui.schematics.tags:addUnique(`tag {i}`)
	end
	everyscreen.play(it)
	for i = 1, 5 do
		Vars.control.saves:addSave(`Save {i}`)
	end
	Vars.logic:reset()
	it.settle()
end

local function rulesWithWeather(): any
	local rules = Rules.new()
	for _, name in { "rain", "snow", "sandstorm", "sporestorm" } do
		rules.weather:add(Weather.WeatherEntry.new(Vars.content:weather(name)))
	end
	return rules
end

local function ruled(name: string, ...: string): Screen
	return through(`custom rules: {name}`, function()
		MapPlayDialog.new().dialog:showRules(rulesWithWeather(), rulesWithWeather)
	end, ...)
end

everyscreen.FULL = {
	dialog("schematics"),
	shown("schematics: tags", function()
		Vars.ui.schematics:show()
		Vars.ui.schematics:showAllTags()
	end),
	shown("schematics: an icon", function()
		Vars.ui.schematics:showNewIconTag(nothing)
	end),
	shown("schematics: info", function()
		Vars.ui.schematics:showInfo(Vars.schematics:all():first())
	end),
	shown("schematics: edit", function()
		Vars.ui.schematics:showEdit(Vars.schematics:all():first())
	end),
	shown("schematics: export", function()
		Vars.ui.schematics:showExport(Vars.schematics:all():first())
	end),
	shown("schematics: import", function()
		Vars.ui.schematics:showImport()
	end),
	dialog("load"),
	ruled("weather", "Weather"),
	ruled("banned blocks", "Banned Blocks"),
	ruled("banned units", "Banned Units"),
	ruled("loadout", "Configure Loadout"),
	shown("a launch's loadout", function()
		local planet = Vars.content:planet("serpulo")
		LaunchLoadoutDialog.new():showCoreBlock(
			Vars.content:block("core-shard"),
			Vars.content:sector("groundZero").sector,
			Vars.content:sector("frozenForest").sector,
			nothing
		)
		return planet
	end),
	shown("an icon", function()
		IconSelectDialog.new():showIntc(nothing)
	end),
} :: { Screen }

local NAMES = { "Bo", "A name of the greatest length: 40 letter", "Cy" }

-- Others who play in it, as a server's world has them. admin: whether the player is one. Returns what sends them away
function everyscreen.others(admin: boolean): () -> ()
	local net, before = Vars.net, {}
	for _, name in { "client", "active" } do
		before[name] = rawget(net, name)
	end
	local function yes(): boolean
		return true
	end
	net.active, net.client = yes, yes
	local was = Vars.player.admin
	Vars.player.admin = admin
	local all = {}
	for i, name in NAMES do
		local other = Player.create()
		other.name = name
		other.color:set(Color.sky)
		other.admin = i == 3
		other.teamField = Vars.player.team
		other:add()
		all[i] = other
	end
	return function()
		for _, other in all do
			other:remove()
		end
		net.active, net.client = before.active, before.client
		Vars.player.admin = was
	end
end

-- The part of a group that has a text.
local function within(group: any, text: string): any
	for _, child in group:getChildren() do
		if child.visibleField and string.find(screens.name(child), `"{text}"`, 1, true) ~= nil then
			return child
		end
	end
	error(`no "{text}"`)
end

local function toggled(name: string): Screen
	return {
		name = name,
		open = function(it)
			Vars.ui[name]:toggle()
			it.settle()
		end,
		close = function(it)
			Vars.ui[name]:toggle()
			it.settle()
		end,
	}
end

everyscreen.GAME = {
	{ name = "the game", open = nothing, close = nothing },
	dialog("paused"),
	through("pause: settings", function()
		Vars.ui.paused:show()
	end, "Settings"),
	dialog("host"),
	dialog("database"),
	dialog("research"),
	dialog("schematics"),
	{
		name = "the map",
		open = function(it)
			it.settle()
			Vars.ui.minimapfrag:toggle()
		end,
		root = function(): any
			return within(Vars.ui.hudGroup, "Minimap")
		end,
		close = function()
			Vars.ui.minimapfrag:toggle()
		end,
	},
	{
		name = "the chat",
		open = function()
			Vars.ui.chatfrag:toggle()
		end,
		close = function(it)
			if Vars.mobile then
				-- The prompt's Cancel, which is before its OK.
				local buttons = it.shown.player.buttons
				buttons[#buttons - 1].Activated:fire()
			else
				Vars.ui.chatfrag:hide()
			end
			it.settle()
			if Vars.ui.chatfrag:shown() then
				error("the chat is still open")
			end
		end,
	},
	toggled("consolefrag"),
	shown("logic", function()
		Vars.ui.logic:show('set x 1\nprint "text"\nend\n', nil, false, nothing)
	end),
	shown("logic of the world", function()
		Vars.ui.logic:show("cutscene pan 1 2 3\nsetrule waves 1\nend\n", nil, true, nothing)
	end),
	shown("logic: add", function(it)
		Vars.ui.logic:show("end\n", nil, true, nothing)
		it.settle()
		it.press(screens.find("Add..."))
	end),
	shown("logic: edit", function(it)
		Vars.ui.logic:show("end\n", nil, true, nothing)
		it.settle()
		it.press(screens.find("Edit"))
	end),
	shown("logic: variables", function(it)
		Vars.ui.logic:show("end\n", nil, true, nothing)
		it.settle()
		it.press(screens.find("Built-in Variables"))
	end),
	{
		name = "over",
		open = function()
			Vars.ui.restart:show(Vars.player.team)
		end,
		close = function()
			Vars.ui.restart:hide()
		end,
	},
} :: { Screen }

-- The list of players, as an admin has it, or someone else. more: with what the button of the last one opens.
local function players(name: string, admin: boolean, more: boolean): Screen
	local restore: (() -> ())? = nil
	return {
		name = name,
		open = function(it)
			restore = everyscreen.others(admin)
			Vars.ui.listfrag:toggle()
			it.settle()
			if more then
				-- What is on the right of the first who isn't the player.
				local list = Vars.ui.listfrag.content
				local last = screens.buttons(list)
				it.press(last[#last])
			end
		end,
		root = function(): any
			local top = screens.top()
			return if top == Core.scene.root then within(Vars.ui.hudGroup, "4 players") else top
		end,
		close = function(it)
			if more then
				local top = screens.top()
				if top ~= Core.scene.root then
					it.press(screens.find("Back") or screens.find("Cancel"))
				else
					local buttons = it.shown.player.buttons
					buttons[#buttons - 1].Activated:fire()
				end
				it.settle()
			end
			Vars.ui.listfrag:toggle()
			if restore ~= nil then
				restore()
			end
			it.settle()
			if screens.top() ~= Core.scene.root then
				error("still there")
			end
		end,
	}
end

everyscreen.PLAYERS = {
	players("players", false, false),
	players("players: an admin", true, false),
	players("players: a vote", false, true),
	players("players: what an admin does", true, true),
} :: { Screen }

-- Every block that has something to choose, or items to take, built in the middle of the view.
function everyscreen.blocks(it: screens.Screens): { Screen }
	local out: { Screen } = {}
	local world, input = Vars.world, Vars.control.input
	local tile = world:tile(world:width() // 2, world:height() // 2)
	local function built(block: any): any
		tile:setBlock(block, Vars.player.team, 0)
		-- At a computer the view follows the player.
		Vars.player.unit:set(tile:worldx(), tile:worldy())
		Core.camera.position:set(tile:worldx(), tile:worldy())
		return tile.build
	end
	Vars.content:blocks():each(function(block: any)
		if block:isHidden() or not block:hasBuilding() then
			return
		end
		if block.configurable then
			table.insert(out, {
				name = `{block.name}'s choice`,
				open = function()
					local build = built(block)
					input.config:showConfig(build)
				end,
				root = function(): any
					return input.config.table
				end,
				close = function()
					input.config:hideConfig()
					it.settle()
					tile:setAir()
				end,
			})
		end
		if block.hasItems and block:isAccessible() then
			table.insert(out, {
				name = `{block.name}'s items`,
				open = function()
					local build = built(block)
					local kinds = 0
					Vars.content:items():each(function(item: any)
						kinds += 1
						if
							build.items ~= nil
							and (
								block:consumesItem(item)
								or (build:acceptItem(build, item) and (kinds <= 4 or block.itemCapacity > 100))
							)
						then
							build.items:set(item, 1234)
						end
					end)
					input.inv:showFor(build)
				end,
				root = function(): any
					return input.inv.table
				end,
				close = function()
					input.inv:hide()
					it.settle()
					tile:setAir()
				end,
			})
		end
	end)
	return out
end

-- The map editor, with a map that has a name, a core and a world processor.
function everyscreen.edit(it: screens.Screens)
	Vars.ui.editor:show()
	it.settle()
	local editor = Vars.editor
	editor.tags:put("name", "A map")
	editor:tile(50, 50):setBlock(Vars.content:block("core-shard"), Team.sharded, 0)
	editor:tile(60, 60):setBlock(Vars.content:block("world-processor"), Team.sharded, 0)
	it.settle()
end

local function editor(): any
	return Vars.ui.editor
end

-- What the buttons of the editor's menu open, one after another.
local function editing(name: string, ...: string): Screen
	local words = { ... }
	return {
		name = `editor: {name}`,
		open = function(it)
			editor().menu:show()
			it.settle()
			for _, word in words do
				local button = screens.find(word)
				if button == nil then
					error(`no button "{word}"`)
				end
				it.press(button)
			end
		end,
		base = editor,
	}
end

everyscreen.EDITOR = {
	{ name = "the editor", open = nothing, close = nothing },
	editing("menu"),
	editing("info", "Map Info"),
	editing("rules", "Map Info", "Rules"),
	editing("waves", "Map Info", "Waves"),
	editing("waves: edit", "Map Info", "Waves", "Edit..."),
	editing("objectives", "Map Info", "Objectives"),
	editing("objectives: add", "Map Info", "Objectives", "Add..."),
	editing("filters", "Map Info", "Generation"),
	editing("filters: add", "Map Info", "Generation", "Add..."),
	editing("locales", "Map Info", "Locale Bundles"),
	editing("processors", "Map Info", "World Processors"),
	editing("assets", "Map Info", "Data Patches & Assets"),
	editing("generate", "Generate"),
	editing("generate: add", "Generate", "Add..."),
	editing("resize", "Resize"),
	editing("import", "Import..."),
	editing("import a map", "Import...", "Import Map"),
	editing("export", "Export..."),
	editing("playtest", "Playtest"),
	editing("quit", "Quit"),
} :: { Screen }

function everyscreen.visit(it: screens.Screens, screen: Screen): { string }
	local out: { string } = {}
	local function add(when: string)
		for _, fault in if screen.root ~= nil then it.look(screen.root()) else it.faults() do
			local line = `{screen.name}{when}: {fault}`
			if table.find(out, line) == nil then
				table.insert(out, line)
			end
		end
	end
	local size = it.size
	local function base(): any
		return if screen.base ~= nil then screen.base() else Core.scene.root
	end
	for time = 1, 2 do
		local ok, thrown = xpcall(function()
			screen.open(it)
			it.settle()
			add("")
			if time == 1 then
				it.resize(screens.SIZES.window)
				it.settle()
				it.resize(size)
				it.settle()
				add(" resized")
			end
			if screen.close ~= nil then
				screen.close(it)
				return
			end
			for _ = 1, 5 do
				local top = screens.top()
				if top == base() then
					break
				end
				local out_ = nil
				for _, word in { "Back", "Close", "Cancel", "OK" } do
					out_ = out_ or screens.find(word)
				end
				if out_ == nil then
					table.insert(out, `{screen.name}: no way out`)
					top:hide()
				else
					it.press(out_)
				end
				it.settle()
			end
			if screens.top() ~= base() then
				table.insert(out, `{screen.name}: still there`)
			end
		end, debug.traceback)
		if not ok then
			table.insert(out, `{screen.name}: ERROR {thrown}`)
		end
	end
	return out
end

return everyscreen
