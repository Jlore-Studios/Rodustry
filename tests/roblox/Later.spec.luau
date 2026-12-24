--!strict
-- Rodustry: original file (GPL-3.0).
-- The maps, which a client's start leaves for later (roblox/client/Later): when they come, that whatever needs them finds them there, and
-- that who plays in the server's world is sent none of them.
local assert = require("../assert")
local clients = require("./clients")
local Core = require("../../src/core/arc/Core") :: any
local EventType = require("../../src/core/game/EventType") :: any
local Events = require("../../src/core/arc/Events") :: any
local FileSystem = require("../../src/core/java/FileSystem") :: any
local fs = require("@lune/fs") :: any
local GameState = require("../../src/core/core/GameState") :: any
local keep = require("../keep")
local screens = require("./screens")
local SettingsMenuDialog = require("../../src/core/ui/dialogs/SettingsMenuDialog") :: any
local StringMap = require("../../src/core/arc/struct/StringMap") :: any
local Vars = require("../../src/core/Vars") :: any

-- What upstream keeps beside a map's picture: a version, how many spawns, and the teams.
local CACHE = "\0\0\0\0\3\1\1"

type Line = {
	-- Runs frames. What waits for the server, or for the next frame, goes on after each.
	frame: (count: number?) -> (),
	-- Has the server answer what it was asked, or not.
	answer: (fails: boolean?) -> (),
	asked: () -> { string },
	-- All that it ever was.
	ever: { string },
	-- Frames and answers until something is so.
	till: (what: string, is: () -> boolean) -> (),
	-- Runs something of the test's in the game's own way, which may wait, and frames until it is over.
	through: (what: () -> ()) -> (),
	later: any,
}

local function launcher(): any
	return Core.app:getListeners():find(function(one: any): boolean
		return one.later ~= nil
	end)
end

-- From here on the server answers when the test says so, and the client's threads wait as Roblox's do.
local function slow(shown: clients.Shown): Line
	local player = shown.player
	local task_: any = player.world.task
	local waiting: { thread } = {}
	local held: { { thread: thread, path: string } } = {}
	local function run(thread: thread, ...: any)
		local ok, fault = coroutine.resume(thread, ...)
		if not ok then
			error(debug.traceback(thread, tostring(fault)), 0)
		end
	end
	function task_.wait()
		table.insert(waiting, coroutine.running())
		coroutine.yield()
	end
	function task_.spawn(what: any, ...: any)
		run(if type(what) == "thread" then what else coroutine.create(what), ...)
	end
	local ever: { string } = {}
	local remote = player.world.replicated.RodustryFiles
	local invoke = remote.InvokeServer
	function remote.InvokeServer(self: any, path: string): any
		table.insert(ever, path)
		table.insert(held, { thread = coroutine.running(), path = path })
		if coroutine.yield() then
			error("no answer")
		end
		return invoke(self, path)
	end
	local function frame(count: number?)
		for _ = 1, count or 1 do
			run(coroutine.create(function()
				shown.frame(1)
			end))
			local now = waiting
			waiting = {}
			for _, thread in now do
				run(thread)
			end
		end
	end
	local function answer(fails: boolean?)
		local now = held
		held = {}
		for _, one in now do
			run(one.thread, fails == true)
		end
	end
	local function till(what: string, is: () -> boolean)
		local frames = 0
		while not is() do
			answer()
			frame()
			frames += 1
			if frames > 1500 then
				error(`{what} never comes`, 0)
			end
		end
	end
	return {
		later = launcher().later,
		ever = ever,
		frame = frame,
		answer = answer,
		till = till,
		through = function(what: () -> ())
			local thread = coroutine.create(what)
			run(thread)
			till("what the test does", function(): boolean
				return coroutine.status(thread) == "dead"
			end)
		end,
		asked = function(): { string }
			local out = {}
			for i, one in held do
				out[i] = one.path
			end
			return out
		end,
	}
end

-- The classes and texts of all that is in an element.
local function tree(root: any): string
	local out: { string } = {}
	local function walk(element: any, depth: number)
		local text = if element.getText ~= nil then tostring(element:getText()) else ""
		table.insert(out, string.rep(" ", depth) .. text)
		if element.getChildren ~= nil then
			for _, child in element:getChildren() do
				walk(child, depth + 1)
			end
		end
	end
	walk(root, 0)
	return table.concat(out, "\n")
end

local tests = {}

tests["the start asks for no maps, and the menu brings them beside its frames"] = screens.playing("window", function(it)
	local shown = it.shown
	assert.truthy(#shown.player.asked > 0)
	for _, path in shown.player.asked do
		assert.equal(
			string.match(path, "^maps/") or string.match(path, "^previews/") or string.match(path, "^base"),
			nil
		)
	end
	shown.player.files["previews/maze_v2.png"] = shown.player.files["sprites/error.png"]
	shown.player.files["previews/maze-cache_v2.dat"] = CACHE
	local line = slow(shown)
	local slot = { meta = { tags = StringMap.of("mapname", "Maze") } }
	local none = { meta = { tags = StringMap.of("mapname", "none of them") } }
	Vars.control.saves.saves:add(slot)
	Vars.control.saves.saves:add(none)
	-- Not at once: who goes on into the server's world is sent none of it.
	line.later.idle = 0
	line.frame(line.later.SOON)
	assert.equal(line.asked(), {})

	-- One folder at a time, and each once.
	line.frame()
	assert.equal(line.asked(), { "maps/default/" })
	line.frame(3)
	line.answer()
	line.frame()
	assert.equal(line.asked(), { "previews/" })
	assert.equal(line.later.state, "waits")
	line.answer()
	line.till("the maps", function(): boolean
		return line.later.state == "done"
	end)
	-- What a player's own game asks for as its enemy builds is on its way before that.
	line.till("the parts", function(): boolean
		return #line.ever == 4
	end)
	assert.equal(line.ever, { "maps/default/", "previews/", "basepartnames", "baseparts/" })

	-- All of it is there, as the game's own loading has it.
	assert.equal(Vars.maps:all().size, 18)
	assert.equal(slot.meta.map, Vars.maps:byName("Maze"))
	assert.equal(none.meta.map, nil)
	local maze = Vars.maps:byName("Maze")
	line.till("the picture", function(): boolean
		return maze.texture ~= nil
	end)
	assert.equal(maze.spawns, 3)
	line.till("all of the pictures", function(): boolean
		return line.later.pictured
	end)
	-- And no more of it is asked for.
	Vars.ui.custom:show()
	assert.equal(Vars.ui.custom:isShown(), true)
	line.frame(10)
	assert.equal(#line.ever, 4)
end)

tests["a screen waits for the maps, and says if they don't come"] = screens.playing("window", function(it)
	local shown = it.shown
	shown.player.files["previews/maze_v2.png"] = shown.player.files["sprites/error.png"]
	shown.player.files["previews/maze-cache_v2.dat"] = CACHE
	local line = slow(shown)
	local ui = Vars.ui
	ui.custom:show()
	assert.equal(ui.custom:isShown(), false)
	assert.equal(ui.loadfrag:shown(), true)
	assert.equal(line.asked(), { "maps/default/" })

	-- The player has changed their mind.
	ui.loadfrag.cancelListener()
	line.frame(60)
	assert.equal(ui.loadfrag:shown(), false)

	-- Nothing comes, so it can't open. The next time asks again.
	ui.maps:show()
	for _ = 1, 10 do
		line.answer(true)
		line.frame()
	end
	-- The loading screen fades.
	line.frame(40)
	assert.equal({ ui.maps:isShown(), ui.custom:isShown(), ui.loadfrag:shown() }, { false, false, false })
	assert.truthy(string.find(tree(screens.top()), "The server didn't send what this needs", 1, true) ~= nil)
	screens.top():hide()
	line.frame(30)
	assert.equal(line.asked(), {})

	-- The one that the player chose last opens, and it alone.
	ui.custom:show()
	ui.maps:show()
	line.till("the maps", function(): boolean
		return line.later.state == "done"
	end)
	assert.equal(ui.maps:isShown(), false, "the pictures aren't there")
	line.till("it", function(): boolean
		return ui.maps:isShown()
	end)
	assert.equal(Vars.maps:all().size, 18)
	assert.truthy(Vars.maps:byName("Maze").texture ~= nil)
	line.frame(60)
	assert.equal({ ui.custom:isShown(), ui.loadfrag:shown() }, { false, false })
	ui.maps:hide()
	line.frame(60)
	ui.planet:show()
	assert.equal(ui.planet:isShown(), true)
end)

tests["what a player in the server's world does asks for none of it"] = screens.playing("window", function(it)
	local line = slow(it.shown)
	local ui, state, later = Vars.ui, Vars.state, line.later
	-- The place has no menu, or one that leads nowhere else, or the player isn't in it.
	local function quiet(why: string)
		later.idle = later.SOON
		line.frame(3)
		assert.equal(line.asked(), {}, why)
		assert.equal({ later.begun, later.state } :: { any }, { false, "waits" } :: { any }, why)
	end
	ui.menufrag.entries = { join = true, settings = true }
	quiet("the menu has no entry for it")
	ui.menufrag.entries = nil
	local place = launcher().place
	place.hidden = true
	quiet("the menu is hidden")
	place.hidden = false
	ui.loadfrag:show()
	quiet("something loads")
	ui.loadfrag:hide()
	state:set(GameState.State.playing)
	later.idle = later.SOON
	later:update(true)
	assert.equal(later.idle, 0)
	assert.equal(line.asked(), {}, "a game is played")

	-- The owner of the server's campaign looks at its planets.
	local net = Vars.net
	local isClient = net.client
	net.client = function(): boolean
		return true
	end
	line.through(function()
		Events.fire(EventType.WorldLoadEvent.new())
	end)
	ui.planet:show()
	assert.equal(line.ever, {})
	net.client = isClient
	state:set(GameState.State.menu)
end)

tests["whatever reads the maps waits for them"] = screens.playing("window", function(it)
	local line = slow(it.shown)
	local got: any = nil
	local thread = coroutine.create(function()
		got = Vars.maps:defaultMaps()
	end)
	assert.equal(coroutine.resume(thread), true)
	assert.equal({ got, line.asked() } :: { any }, { nil, { "maps/default/" } } :: { any })
	-- Another one that wants them doesn't ask again.
	local named: any = nil
	assert.equal(
		coroutine.resume(coroutine.create(function()
			named = Vars.maps:byName("Maze")
		end)),
		true
	)
	assert.equal(line.asked(), { "maps/default/" })
	line.till("the map", function(): boolean
		return named ~= nil
	end)
	assert.equal(got.size, 18)
	assert.equal(named:name(), "Maze")
	assert.equal(line.ever, { "maps/default/", "previews/" })

	-- Each method that has to do with the list, as the module has them.
	local source = fs.readFile("src/core/maps/Maps.luau")
	local names: { string } = {}
	for name, body in string.gmatch(source, "\nfunction Maps%.(%w+)(.-)\nend\n") do
		if string.find(body .. "\n", "self%.maps[^%w]") ~= nil or name == "reload" then
			table.insert(names, name)
		end
	end
	table.sort(names)
	local held = table.clone(line.later.OF_MAPS)
	table.insert(held, "new")
	table.sort(held)
	assert.equal(names, held)
end)

tests["the settings are what upstream's dialog shows, made once"] = screens.playing("window", function()
	assert.equal(SettingsMenuDialog.once, true)
	SettingsMenuDialog.once = false
	local made, plain = Vars.ui.settings, SettingsMenuDialog.new()
	SettingsMenuDialog.once = true
	for _, page in { "sound", "game", "graphics", "dev" } do
		local text = tree(made[page])
		assert.truthy(#text > 50, page)
		assert.equal(text, tree(plain[page]), page)
	end
	assert.equal(made.game.list.size, plain.game.list.size)
	-- One that is added later is there at once.
	made.game:checkPref("later", true)
	assert.equal(#tree(made.game) > #tree(plain.game), true)
end)

return keep({ Core, Vars, FileSystem }, tests)
