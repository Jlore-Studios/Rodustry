--!strict
-- Rodustry: original file (GPL-3.0).
-- The client where the place has the schematics itself (Server.start's `schematics`): what the place wouldn't do is as it was, in
-- the list, in the files and on the screen, and the player reads why (roblox/client/Returned). The server's end is SchematicStore.spec's.

local assert = require("../assert")
local Blocks = require("../../src/core/content/Blocks") :: any
local clients = require("./clients")
local Core = require("../../src/core/arc/Core") :: any
local Fi = require("../../src/core/arc/files/Fi")
local FileSystem = require("../../src/core/java/FileSystem") :: any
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

local function bytesOf(name: string): buffer
	local before = FileSystem.current
	FileSystem.current = FileSystem.memory()
	Schematics.write(schematic(name), Fi.new("/tmp/one.msch"))
	local bytes = FileSystem.current.read("/tmp/one.msch")
	FileSystem.current = before
	return bytes
end

-- listed: whether the place could list them.
local function playing(names: { string }, listed: boolean, test: (shown: Shown) -> ()): () -> ()
	return function()
		-- Before the content is there, a schematic can't be written.
		require("../savedialogs").content()
		local files = {}
		for _, name in names do
			files[`schematics/{name}.msch`] = bytesOf(name)
		end
		clients.playing(false, function(shown)
			shown.load()
			shown.frame(10)
			test(shown)
		end, function(player: players.Player)
			player.kept, player.listed, player.saving = files, listed, false
		end)()
	end
end

local function has(): string
	local out = {}
	for _, s in Vars.schematics:all() do
		table.insert(out, s:name())
		assert.truthy(s.file:exists(), s:name())
	end
	table.sort(out)
	assert.equal(#Vars.schematicDirectory:list(), #out)
	return table.concat(out, " ")
end

local function named(name: string): any
	return Vars.schematics:all():find(function(s: any): boolean
		return s:name() == name
	end)
end

local function hide(shown: Shown)
	while Core.scene:getDialog() ~= nil do
		Core.scene:getDialog():hide(nil)
		shown.frame(2)
	end
end

-- What the server would have heard, by the names of the files, and forgets it.
local function heard(shown: Shown): number
	-- Out of the window: whatever changed is handed out.
	shown.player.uis.WindowFocusReleased:fire()
	shown.frame(2)
	local count = #shown.player.changes
	table.clear(shown.player.changes)
	return count
end

local function back(shown: Shown, files: { any }, why: string?, most: number?)
	shown.player.remotes.Events:fire("schematicsBack", { files = files, why = why, most = most })
	shown.frame(10)
end

local tests = {}

tests["what the place refused is as it was, and the player reads why"] = playing({ "a", "b" }, true, function(shown)
	heard(shown)
	-- One is new, one has another name, and one is gone.
	Vars.schematics:add(schematic("new"))
	local a, b = named("a"), named("b")
	a.tags:put("name", "z")
	a:save()
	local file = a.file:name()
	Vars.schematics:remove(b)
	assert.equal(has(), "new z")
	assert.truthy(heard(shown) > 0)
	local dialog = Vars.ui.schematics
	dialog:show()
	dialog:showInfo(a)
	shown.frame(30)
	back(shown, {
		{ name = "schematics/new.msch" },
		{ name = `schematics/{file}`, bytes = bytesOf("a") },
		{ name = "schematics/b.msch", bytes = bytesOf("b") },
	}, "Buy [more] room.")
	assert.equal(has(), "a b")
	assert.truthy(shown.reads("Buy[more]room."))
	-- What it was of is another now.
	assert.equal(dialog.info:isShown(), false)
	Core.scene:getDialog():hide(nil)
	shown.frame(30)
	assert.equal(Core.scene:getDialog(), dialog)
	assert.equal({ shown.reads("new"), shown.reads("z") }, { false, false })
	hide(shown)
	-- And none of it is the player's doing.
	assert.equal(heard(shown), 0)
	-- What they do next is.
	Vars.schematics:add(schematic("new"))
	assert.equal(has(), "a b new")
	assert.truthy(heard(shown) > 0)
end)

tests["what the player changed again since stays, for that is on its way"] = playing({ "a" }, true, function(shown)
	heard(shown)
	Vars.schematics:add(schematic("new"))
	assert.truthy(heard(shown) > 0)
	local new = named("new")
	new.tags:put("description", "again")
	new:save()
	shown.player.remotes.Events:fire("schematicsBack", { files = { { name = "schematics/new.msch" } }, why = "No." })
	shown.frame(2)
	assert.equal(has(), "a new")
	shown.frame(10)
	assert.truthy(shown.reads("No."))
	hide(shown)
	assert.truthy(heard(shown) > 0)
end)

tests["where there is no room it says how many there can be"] = playing({ "a" }, true, function(shown)
	Vars.schematics:add(schematic("new"))
	heard(shown)
	back(shown, { { name = "schematics/new.msch" } }, nil, 1)
	assert.equal(has(), "a")
	assert.truthy(shown.reads("Youmaykeep1schematic"))
	-- Words that look like the name of a text are words.
	hide(shown)
	back(shown, {}, "@ok")
	assert.truthy(shown.reads("@ok"))
end)

tests["who has none for a fault of the place's reads that"] = playing({}, false, function(shown)
	assert.truthy(shown.reads("Yourschematicscouldn'tbeloaded"))
end)

-- The server keeps no file whose name is longer than 200 bytes, and a player hasn't seen a file's name.
tests["one of any name is kept, by a name of its file that can be"] = playing({}, true, function(shown)
	heard(shown)
	local KeptFiles = require("../../roblox/shared/KeptFiles")
	local long = string.rep("\u{5899}", 330)
	for _, name in { long, long, string.rep("a", 1000), "\u{1F600}" .. string.rep("\u{1F600}b", 200), "\u{1F600}" } do
		Vars.schematics:add(schematic(name))
	end
	local count = 0
	for _, file in Vars.schematicDirectory:list() do
		count += 1
		assert.truthy(KeptFiles.isName(`schematics/{file:name()}`), file:name())
	end
	assert.equal(count, 5)
	assert.truthy(heard(shown) > 0)
	Vars.schematics:load()
	local names = {}
	for _, s in Vars.schematics:all() do
		names[s:name()] = (names[s:name()] or 0) + 1
	end
	assert.equal(names[long], 2)
end)

return keep({ Core, Vars, FileSystem }, tests)
