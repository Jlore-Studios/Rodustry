--!strict
-- Rodustry: original file (GPL-3.0).
-- The client where a place says how many schematics a player may keep (Server.start's mostSchematics): what they read, and
-- that nothing is lost where there is no room (roblox/client/Room). What the server makes of it is Kept.spec's.

local assert = require("../assert")
local Blocks = require("../../src/core/content/Blocks") :: any
local clients = require("./clients")
local Core = require("../../src/core/arc/Core") :: any
local Fi = require("../../src/core/arc/files/Fi")
local FileSystem = require("../../src/core/java/FileSystem") :: any
local host = require("./host")
local InputHandler = require("../../src/core/input/InputHandler") :: any
local keep = require("../keep")
local players = require("./players")
local Schematic = require("../../src/core/game/Schematic") :: any
local Schematics = require("../../src/core/game/Schematics") :: any
local Seq = require("../../src/core/arc/struct/Seq")
local StringMap = require("../../src/core/arc/struct/StringMap")
local Vars = require("../../src/core/Vars") :: any

type Shown = clients.Shown

local function schematic(name: string): any
	local tiles = Seq.with(Schematic.Stile.new(Blocks.conveyor, 0, 0, nil, 0))
	return Schematic.new(tiles, StringMap.of("name", name), 1, 1)
end

-- The files of a player who kept these.
local function kept(names: { string }): { [string]: buffer }
	local before = FileSystem.current
	FileSystem.current = FileSystem.memory()
	local out = {}
	for _, name in names do
		local file = Fi.new(`/tmp/{name}.msch`)
		Schematics.write(schematic(name), file)
		out[`schematics/{name}.msch`] = FileSystem.current.read(`/tmp/{name}.msch`)
	end
	FileSystem.current = before
	return out
end

-- A test of a player who has these schematics and may keep so many. more: what the server says to who wants more.
local function playing(names: { string }, most: any, more: (adds: number) -> any, test: (shown: Shown) -> ()): () -> ()
	return function()
		-- Before the content is there, a schematic can't be written.
		require("../savedialogs").content()
		local files = kept(names)
		clients.playing(false, function(shown)
			shown.load()
			shown.frame(10)
			test(shown)
		end, function(player: players.Player)
			player.kept, player.most, player.more = files, most, more
			player.files = table.clone(player.files)
			player.files["bundles/bundle.properties"] ..= "\nschematic.saved = Saved\nload.clipboard = Clipboard\nimport.file = From file\n"
		end)()
	end
end

-- The names of what the player has, on their screen and in their files.
local function has(): string
	local names = {}
	for _, s in Vars.schematics:all() do
		table.insert(names, s:name())
		assert.truthy(s.file:exists(), s:name())
	end
	table.sort(names)
	assert.equal(Vars.schematicDirectory:list().length or #Vars.schematicDirectory:list(), #names)
	return table.concat(names, " ")
end

-- Draws a schematic and saves it by this name. Returns what is in the player's hands then.
local function save(shown: Shown, name: string): any
	local drawn = schematic("drawn")
	local ui = Vars.ui
	local input = { lastSchematic = drawn }
	local asks, confirms = ui.showTextInput, ui.showConfirm
	function ui.showTextInput(_self: any, _title: any, _text: any, _length: any, _def: any, go: (string) -> ())
		go(name)
	end
	function ui.showConfirm(_self: any, _title: any, _text: any, go: () -> ())
		go()
	end
	InputHandler.showSchematicSave(input)
	shown.frame(5)
	ui.showTextInput, ui.showConfirm = asks, confirms
	assert.equal(input.lastSchematic, drawn)
	return drawn
end

local function hide(shown: Shown)
	while Core.scene:getDialog() ~= nil do
		Core.scene:getDialog():hide(nil)
		shown.frame(2)
	end
end

local tests = {}

local wishes: { number } = {}
local answer: any = nil
local function more(adds: number): any
	table.insert(wishes, adds)
	if answer == "fails" then
		error("no server", 0)
	end
	return answer
end

tests["who has no room reads it before anything is lost, and more room counts at once"] = playing(
	{ "a", "b" },
	2,
	more,
	function(shown)
		table.clear(wishes)
		answer = 2
		Vars.ui.schematics:show()
		shown.frame(30)
		assert.truthy(shown.reads("2/2"))
		hide(shown)

		local drawn = save(shown, "c")
		assert.equal(wishes, { 1 })
		assert.truthy(shown.reads("Youmaykeep2schematics"))
		assert.equal({ has(), drawn:name(), drawn.file } :: any, { "a b", "drawn", nil } :: any)
		hide(shown)

		-- Another's place needs no room.
		save(shown, "b")
		assert.equal({ has(), #wishes } :: any, { "a b", 1 } :: any)
		hide(shown)

		-- The place gave them more meanwhile.
		answer = 3
		save(shown, "c")
		assert.equal({ has(), #wishes } :: any, { "a b c", 2 } :: any)
		hide(shown)
		Vars.ui.schematics:show()
		shown.frame(30)
		assert.truthy(shown.reads("3/3"))
		-- Or the server says so by itself.
		shown.player.remotes.Events:fire("mostSchematics", 5)
		shown.frame(10)
		assert.truthy(shown.reads("3/5"))
		hide(shown)
		save(shown, "d")
		assert.equal({ has(), #wishes } :: any, { "a b c d", 2 } :: any)
	end
)

tests["imports stop where there is no room, and what came before stays"] = playing({ "a" }, 1, more, function(shown)
	table.clear(wishes)
	answer = 1
	local dialog = Vars.ui.schematics
	Core.app:setClipboardText(Vars.schematics:writeBase64(schematic("clip")))
	dialog:show()
	shown.frame(10)
	dialog:showImport()
	shown.frame(30)
	shown.click("Clipboard")
	assert.equal(has(), "a")
	assert.truthy(shown.reads("Youmaykeep1schematic"))
	hide(shown)
	answer = 2
	dialog:show()
	dialog:showImport()
	shown.frame(30)
	shown.click("Clipboard")
	assert.equal(has(), "a clip")
	hide(shown)

	-- A host with files of its own: two of three have room.
	answer = 4
	local files = {}
	for i, name in { "x", "y", "z" } do
		files[i] = Fi.new(`/tmp/{name}.msch`)
		Schematics.write(schematic(name), files[i])
	end
	dialog:importAndShow(files[1])
	shown.frame(5)
	assert.equal(has(), "a clip x")
	hide(shown)
	Vars.platform.showFileChooser = function(_self: any, params: any)
		params:handleChooseResult({ files[2], files[3], files[1] })
	end
	dialog:showImport()
	shown.frame(30)
	shown.click("Fromfile")
	assert.truthy(shown.reads("Youmaykeep4schematics"))
	assert.equal(has(), "a clip x y")
	dialog:importAndShow(files[3])
	shown.frame(5)
	assert.equal(has(), "a clip x y")
end)

tests["over the limit nothing changes, but one can be deleted"] = playing({ "a", "b", "c" }, 1, more, function(shown)
	table.clear(wishes)
	answer = 1
	local dialog = Vars.ui.schematics
	dialog:show()
	shown.frame(30)
	assert.truthy(shown.reads("3/1"))
	local first = Vars.schematics:all():get(0)
	local done = 0
	dialog:addTag(first, "tag", function()
		done += 1
	end)
	shown.frame(5)
	assert.equal({ first.labels:any(), done } :: any, { false, 0 } :: any)
	assert.equal(wishes, { 0 })
	assert.truthy(shown.reads("Youmaykeep1schematic"))
	hide(shown)
	dialog:showEdit(first)
	shown.frame(30)
	assert.equal(wishes, { 0, 0 })
	assert.truthy(shown.reads("Youmaykeep1schematic"))
	hide(shown)
	-- Not even a name is asked for.
	local drawn = save(shown, "a")
	assert.equal({ has(), drawn.file } :: any, { "a b c", nil } :: any)
	hide(shown)
	Vars.schematics:remove(Vars.schematics:all():get(2))
	Vars.schematics:remove(Vars.schematics:all():get(1))
	assert.equal(has(), "a")
	dialog:addTag(first, "tag", function()
		done += 1
	end)
	assert.equal({ first.labels:any(), done, #wishes } :: any, { true, 1, 3 } :: any)
end)

tests["a server that can't answer leaves what it said last"] = playing({ "a" }, 1, more, function(shown)
	answer = "fails"
	save(shown, "b")
	assert.equal(has(), "a")
	hide(shown)
	-- While the place has yet to say, it is no limit, and none is shown.
	answer = false
	save(shown, "b")
	assert.equal(has(), "a b")
	hide(shown)
	Vars.ui.schematics:show()
	shown.frame(30)
	assert.equal(shown.reads("2/1"), false)
	hide(shown)
	answer = "fails"
	save(shown, "c")
	assert.equal(has(), "a b c")
end)

tests["without a limit nobody is asked, and nothing is shown"] = playing({ "a" }, nil, function()
	error("asked")
end, function(shown)
	assert.equal(Schematics.room, nil)
	save(shown, "b")
	assert.equal(has(), "a b")
end)

tests["one wish at a time, whose answer comes in a later frame"] = function()
	local world = host.new()
	local Room = world.load("roblox/client/Room")
	local posted: { () -> () } = {}
	local waiting: { thread } = {}
	local count, full, went = 3, {}, 0
	local room = Room.new(3, {
		count = function(): number
			return count
		end,
		more = function(): any
			table.insert(waiting, coroutine.running())
			return coroutine.yield()
		end,
		spawn = function(run: () -> ())
			coroutine.resume(coroutine.create(run))
		end,
		post = function(run: () -> ())
			table.insert(posted, run)
		end,
		full = function(have: number, most: number)
			table.insert(full, `{have} of {most}`)
		end,
	})
	local function go()
		went += 1
	end
	local otherwise = 0
	room:want(1, go, function()
		-- Before the player is told, so that what it opens doesn't cover that.
		assert.equal(full, {})
		otherwise += 1
	end)
	room:want(1, go)
	assert.equal({ #waiting, went }, { 1, 0 })
	coroutine.resume(waiting[1], 3)
	assert.equal({ #posted, #full }, { 1, 0 })
	posted[1]()
	assert.equal({ went, otherwise, #full }, { 0, 1, 1 })
	-- One that was deleted meanwhile makes room, whatever the answer.
	room:want(1, go)
	count = 2
	coroutine.resume(waiting[2], 3)
	posted[2]()
	assert.equal({ went, #full }, { 1, 1 })
	room:set(nil)
	count = 100
	room:want(1, go)
	assert.equal({ went, #waiting }, { 2, 2 })
	assert.equal(room:limit(), nil)
end

return keep({ Core, Vars, FileSystem }, tests)
