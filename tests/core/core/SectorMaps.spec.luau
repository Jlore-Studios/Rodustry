--!strict
-- Rodustry: original file (GPL-3.0).
-- World.loadSector (src/core/core) on the game's own preset maps, against Java's (tests/sectorcases.luau), and which
-- file a preset's generator takes for its map.

local Core = require("../../../src/core/arc/Core")
local FileMapGenerator = require("../../../src/core/maps/generators/FileMapGenerator")
local FileTree = require("../../../src/core/core/FileTree")
local Planets = require("../../../src/core/content/Planets") :: any
local Threads = require("../../../src/core/arc/util/Threads")
local Vars = require("../../../src/core/Vars") :: any
local assert = require("../../assert")
local savefiles = require("../../savefiles")
local sectorcases = require("../../sectorcases")

local tests = {}

-- Beside what it loads: The Onset is 512 by 512, a loop over its tiles takes most of a second, and Roblox stops a script
-- that runs for long, so the host can rest at each row of each loop.
for name, check in sectorcases.tests(true) do
	tests[name] = function()
		local rests: { [string]: number } = {}
		local rows = 0
		Threads.setRest(function()
			local module = string.match(debug.info(3, "s"), "(%w+)$") or "?"
			rests[module] = (rests[module] or 0) + 1
			rows = Vars.world:height()
		end)
		local ok, message = pcall(check)
		Threads.setRest(nil)
		if not ok then
			error(message, 0)
		end
		assert.truthy(rows > 0, "it rests")
		-- World: endMapLoad's, addDarkness' six with its radius of 4, and setSectorRules'.
		for module, loops in { World = 8, FileMapGenerator = 1, BlockIndexer = 1 } do
			local count = rests[module] or 0
			assert.truthy(count >= loops * rows, `{module} rests {count} times in {loops} loops over {rows} rows`)
		end
	end
end

local FOUND = { "maps/serpulo/pack-one.msav", "maps/pack-one.msav", "maps/serpulo/one.msav", "maps/one.msav" }
local REAL = { "groundZero", "frozenForest", "saltFlats", "ruinousShores" }

tests["a preset's generator takes the first of the files its map can be in, as Java's"] = function()
	Core.files = savefiles.assets()
	for _, case in sectorcases.vectors.names do
		local modded, there, took = case[1], case[2], case[3]
		Vars.tree = FileTree.new()
		for i, found in FOUND do
			if bit32.extract(there, i - 1) == 1 then
				Vars.tree:addFile(found, Core.files:internal(`maps/serpulo/{REAL[i]}.msav`))
			end
		end
		local preset = { planet = Planets.serpulo, minfo = { mod = if modded then { name = "pack" } else nil } }
		local ok, generator = pcall(FileMapGenerator.new, "pack-one", preset)
		local label = `files {there}{if modded then ", of a mod" else ""}`
		if took == "ArcRuntimeException" then
			assert.truthy(not ok and string.find(tostring(generator), took, 1, true) ~= nil, label)
		else
			assert.truthy(ok, tostring(generator))
			assert.equal(`{generator.map.file:path()} {generator.map.width} {generator.preset == preset}`, took, label)
		end
	end
end

return savefiles.inGame(tests)
