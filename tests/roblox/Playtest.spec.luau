--!strict
-- Rodustry: original file (GPL-3.0).
-- The way from the map editor into its map and back, by a phone's presses, in the whole client (screens.luau).
local assert = require("../assert")
local Core = require("../../src/core/arc/Core") :: any
local every = require("./everyscreen")
local FileSystem = require("../../src/core/java/FileSystem") :: any
local keep = require("../keep")
local screens = require("./screens")
local Team = require("../../src/core/game/Team") :: any
local Vars = require("../../src/core/Vars") :: any

local tests = {}

local function name(x: number, y: number): string
	return Vars.editor:tile(x, y):block().name
end

-- Presses the buttons with these texts, one after another, and waits for what the last one does.
local function presses(it: screens.Screens, ...: string)
	for _, word in { ... } do
		local button = screens.find(word)
		assert.truthy(button ~= nil, `no button "{word}"`)
		it.press(button)
		it.settle()
	end
	it.settle()
end

local function menu(it: screens.Screens)
	Vars.ui.editor.menu:show()
	it.settle()
end

local function editing()
	assert.equal(Vars.state:isGame(), false)
	assert.equal(Vars.ui.editor:isShown(), true)
	assert.equal(Vars.state.playtestingMap, nil)
	assert.truthy(screens.top() == Vars.ui.editor)
	assert.equal(name(50, 50), "core-shard")
end

local function playing()
	assert.equal(Vars.state:isGame(), true)
	assert.equal(Vars.ui.editor:isShown(), false)
	assert.truthy(screens.top() == Core.scene.root)
end

tests["a map can be tried and left again, and tried again"] = screens.playing("phone", function(it)
	every.edit(it)
	for _ = 1, 2 do
		menu(it)
		presses(it, "Playtest", "Play")
		playing()
		assert.truthy(Vars.state.playtestingMap ~= nil)
		-- What happens to the map there doesn't stay.
		Vars.world:tile(70, 70):setBlock(Vars.content:block("copper-wall"), Team.sharded, 0)
		Vars.ui.paused:show()
		it.settle()
		presses(it, "Quit", "OK")
		editing()
		assert.equal(name(70, 70), "air")
	end

	-- The core falls.
	menu(it)
	presses(it, "Playtest", "Play")
	Vars.player.team:core():kill()
	for _ = 1, 6 do
		it.settle()
	end
	presses(it, "Menu")
	editing()

	-- In the game's own way of building, what is built stays.
	menu(it)
	presses(it, "Edit In-Game")
	playing()
	Vars.world:tile(70, 70):setBlock(Vars.content:block("copper-wall"), Team.sharded, 0)
	Vars.ui.paused:show()
	it.settle()
	presses(it, "Quit", "OK")
	editing()
	assert.equal(name(70, 70), "copper-wall")

	-- A map that nobody can play says so, over the editor.
	Vars.editor:tile(50, 50):setAir()
	it.settle()
	menu(it)
	presses(it, "Playtest", "Play")
	assert.equal(Vars.state:isGame(), false)
	assert.equal(Vars.ui.editor:isShown(), true)
	assert.truthy(screens.find("OK") ~= nil)
	assert.equal(it.faults(), {})
	presses(it, "OK")
	assert.truthy(screens.top() == Vars.ui.editor)
end)

return keep({ Core, Vars, FileSystem }, tests)
