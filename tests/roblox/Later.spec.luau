--!strict
-- Rodustry: original file (GPL-3.0).
-- What a client's start leaves for later (roblox/client/Later): when it comes, that whatever needs it finds it there, and that who
-- plays in the server's world is sent none of it.
local assert = require("../assert")
local BaseRegistry = require("../../src/core/ai/BaseRegistry") :: any
local clients = require("./clients")
local Core = require("../../src/core/arc/Core") :: any
local EventType = require("../../src/core/game/EventType") :: any
local Events = require("../../src/core/arc/Events") :: any
local FileSystem = require("../../src/core/java/FileSystem") :: any
local fs = require("@lune/fs") :: any
local GameState = require("../../src/core/core/GameState") :: any
local HexMesh = require("../../src/core/graphics/g3d/HexMesh") :: any
local keep = require("../keep")
local screens = require("./screens")
local SettingsMenuDialog = require("../../src/core/ui/dialogs/SettingsMenuDialog") :: any
local EffectsDialog = require("../../src/core/ui/dialogs/EffectsDialog") :: any
local StringMap = require("../../src/core/arc/struct/StringMap") :: any
local Vars = require("../../src/core/Vars") :: any

local START = "start/en_US"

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
	function task_.spawn(what: (...any) -> (), ...: any)
		run(coroutine.create(what), ...)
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

local function states(line: Line): string
	local out = {}
	for _, name in { "ground", "maps", "bases", "pictures" } do
		table.insert(out, line.later.works[name].state)
	end
	return table.concat(out, " ")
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

tests["the start asks once, and the menu brings the rest beside its frames"] = screens.playing("window", function(it)
	local shown = it.shown
	assert.equal(shown.player.asked, { START, "*" })
	shown.player.files["previews/maze_v2.png"] = shown.player.files["sprites/error.png"]
	shown.player.files["previews/maze-cache_v2.dat"] = CACHE
	-- Not at once: who goes on into the server's world is sent none of it.
	local line = slow(shown)
	local serpulo = Vars.content:planet("serpulo")
	assert.equal(getmetatable(serpulo.mesh) ~= HexMesh, true)
	assert.equal(Vars.bases.parts.size, 0)
	local slot = { meta = { tags = StringMap.of("mapname", "Maze") } }
	local none = { meta = { tags = StringMap.of("mapname", "none of them") } }
	Vars.control.saves.saves:add(slot)
	Vars.control.saves.saves:add(none)
	line.later.idle = 0
	line.frame(line.later.SOON)
	assert.equal(line.asked(), {})
	assert.equal(states(line), "waits waits waits waits")

	-- One folder at a time, whatever takes long meanwhile.
	line.frame()
	assert.equal(line.asked(), { "maps/default/" })
	for _, path in { "basepartnames", "baseparts/", "previews/" } do
		line.answer()
		line.frame()
		assert.equal(line.asked(), { path })
	end
	line.till("all of it", function(): boolean
		return states(line) == "done done done done"
	end)
	assert.equal(line.asked(), {})
	assert.equal(states(line), "done done done done")

	-- All of it is there, as the game's own loading has it.
	assert.equal(getmetatable(serpulo.mesh), HexMesh)
	assert.equal(#line.later.grounds, 0)
	assert.equal(Vars.maps:all().size, 18)
	assert.equal(slot.meta.map, Vars.maps:byName("Maze"))
	assert.equal(none.meta.map, nil)
	local maze = Vars.maps:byName("Maze")
	assert.equal({ maze.texture ~= nil, maze.spawns }, { true, 3 } :: { any })
	local read = BaseRegistry.new()
	line.through(function()
		read:load()
	end)
	assert.truthy(read.parts.size > 10, tostring(read.parts.size))
	assert.equal(Vars.bases.parts.size, read.parts.size)
	assert.equal(Vars.bases.cores.size, read.cores.size)
	assert.equal(Vars.bases.reqParts.size, read.reqParts.size)
	for i = 0, read.parts.size - 1 do
		assert.equal(Vars.bases.parts:get(i).tier, read.parts:get(i).tier)
	end
	-- And no more of it is asked for.
	Vars.ui.custom:show()
	assert.equal(Vars.ui.custom:isShown(), true)
	assert.equal(line.asked(), {})
end)

tests["a screen waits for what it shows, and says if it doesn't come"] = screens.playing("window", function(it)
	local shown = it.shown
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
	line.answer(true)
	shown.fails = true
	for _ = 1, 40 do
		line.frame()
		line.answer(true)
	end
	assert.equal({ ui.maps:isShown(), ui.custom:isShown(), ui.loadfrag:shown() }, { false, false, false })
	assert.truthy(string.find(tree(screens.top()), "The server didn't send what this needs", 1, true) ~= nil)
	screens.top():hide()
	line.frame(30)

	ui.maps:show()
	line.till("it", function(): boolean
		return ui.maps:isShown()
	end)
	assert.equal(ui.maps:isShown(), true)
	assert.equal(Vars.maps:all().size, 18)
	-- A game that begins here has what the enemy builds of.
	assert.truthy(Vars.bases.cores.size > 0)
	line.frame(60)
	assert.equal({ ui.custom:isShown(), ui.loadfrag:shown() }, { false, false })
	ui.maps:hide()
	line.frame(60)

	-- The ground is the planet screen's, and nobody has waited for that yet.
	assert.equal(line.later.works.ground.state, "waits")
	ui.planet:show()
	assert.equal(ui.planet:isShown(), false)
	line.till("it", function(): boolean
		return ui.planet:isShown()
	end)
	assert.equal(ui.planet:isShown(), true)
	assert.equal(getmetatable(Vars.content:planet("serpulo").mesh), HexMesh)
end)

tests["what a player in the server's world does asks for none of it"] = screens.playing("window", function(it)
	local line = slow(it.shown)
	local ui, state, later = Vars.ui, Vars.state, line.later
	-- The place has no menu, or one that leads nowhere else, or the player isn't in it.
	local function quiet(why: string)
		later.idle = later.SOON
		line.frame(3)
		assert.equal(line.asked(), {}, why)
		assert.equal(states(line), "waits waits waits waits", why)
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

	-- The server's world is no game of their own.
	local net = Vars.net
	local isClient = net.client
	net.client = function(): boolean
		return true
	end
	local function loads()
		line.through(function()
			Events.fire(EventType.WorldLoadEvent.new())
		end)
	end
	loads()
	assert.equal(line.ever, {})
	-- The owner of its campaign has the planets' ground made, and no more.
	ui.planet:show()
	assert.equal(line.asked(), {})
	net.client = isClient

	-- One that is has the enemy's parts by the time it begins.
	loads()
	assert.equal(line.ever, { "basepartnames", "baseparts/" })
	assert.truthy(Vars.bases.parts.size > 0)
	state:set(GameState.State.menu)
end)

tests["whatever reads the maps waits for them, and what draws a planet has its ground"] = screens.playing(
	"window",
	function(it)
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
		line.answer()
		line.till("the map", function(): boolean
			return named ~= nil
		end)
		assert.equal(got.size, 18)
		assert.equal(named:name(), "Maze")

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

		-- Drawn before anything has asked for it, a planet is made then.
		local erekir = Vars.content:planet("erekir")
		local drawn = 0
		for _, planet in Vars.content:planets() do
			for _, ground in line.later.grounds do
				if ground.planet == planet then
					ground.make = function(): any
						return {
							render = function(_self: any, a: any, b: any, c: any)
								assert.equal({ a, b, c }, { 1, 2, 3 })
								drawn += 1
							end,
							dispose = function() end,
						}
					end
				end
			end
		end
		-- One that the game has made anew stays.
		local own = {
			render = function() end,
		}
		erekir.cloudMesh = own
		erekir:draw(1, 2, 3)
		assert.equal(drawn, 1)
		assert.equal(#line.later.grounds, 0)
		assert.equal(erekir.cloudMesh, own)
		erekir:draw(1, 2, 3)
		assert.equal(drawn, 2)
	end
)

tests["the settings and the effects are what upstream's dialogs show, made once"] = screens.playing("window", function()
	local made, plain = Vars.ui.settings, SettingsMenuDialog.new()
	for _, page in { "sound", "game", "graphics", "dev" } do
		local text = tree(made[page])
		assert.truthy(#text > 50, page)
		assert.equal(text, tree(plain[page]), page)
	end
	assert.equal(made.game.list.size, plain.game.list.size)
	-- One that is added later is there at once.
	made.game:checkPref("later", true)
	assert.equal(#tree(made.game) > #tree(plain.game), true)

	local effects = Vars.ui.effects
	assert.equal(effects.cont:getChildren().size, 0)
	effects:show()
	assert.equal(tree(effects.cont), tree(EffectsDialog.new().cont))
	assert.truthy(#tree(effects.cont) > 500)
end)

return keep({ Core, Vars, FileSystem }, tests)
