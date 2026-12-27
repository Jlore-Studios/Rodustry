--!strict
-- Rodustry: original file (GPL-3.0).
-- The port tracker (tools/tracker, docs/PLAN.md M2): its rules on made-up inputs, and the committed tracker's
-- consistency with the repository. The checks that need upstream's file list run in CI's tracker job
-- (lune run tools/tracker check).

local fs = require("@lune/fs")
local serde = require("@lune/serde")
local assert = require("./assert")
local source = require("./source")
local lib = require("../tools/tracker/lib")

local function status(entries: { lib.Entry }): lib.Status
	return { mindustry = "v160.8", arc = "7445105cd2683daf5b9ac7033ebb07265d3e814d", entries = entries }
end

local FILES = {
	["src/core/world/Tile.luau"] = true,
	["tests/Tile.spec.luau"] = true,
	["roblox/client/ui/Settings.luau"] = true,
}
local function exists(path: string): boolean
	return FILES[path] == true
end

local TILE = "core/src/mindustry/world/Tile.java"

return {
	["merge adds new upstream files as todo and reports vanished ones"] = function()
		local merged, gone = lib.merge(
			status({
				{ upstream = "Mindustry", path = TILE, status = "ported", luau = "src/core/world/Tile.luau" },
				{ upstream = "Mindustry", path = "core/src/mindustry/Old.java", status = "todo" },
			}),
			{ Mindustry = { TILE, "core/src/mindustry/world/Build.java" }, Arc = { "arc-core/src/arc/Core.java" } }
		)
		assert.equal(gone, { "Mindustry:core/src/mindustry/Old.java" })
		assert.equal(#merged.entries, 3)
		assert.equal(merged.entries[1].path, "core/src/mindustry/world/Build.java", "Mindustry first, sorted")
		assert.equal(merged.entries[1].status, "todo")
		assert.equal(merged.entries[2].status, "ported", "existing entries are kept")
		assert.equal(merged.entries[3].upstream, "Arc")
	end,

	["a consistent tracker has no problems"] = function()
		local problems = lib.check(
			status({
				{
					upstream = "Mindustry",
					path = TILE,
					status = "tested",
					luau = "src/core/world/Tile.luau",
					tests = { "tests/Tile.spec.luau" },
				},
				{
					upstream = "Mindustry",
					path = "core/src/mindustry/ui/dialogs/SettingsMenuDialog.java",
					status = "replaced",
					by = "roblox/client/ui/Settings.luau",
				},
				{
					upstream = "Mindustry",
					path = "core/src/mindustry/graphics/Shaders.java",
					status = "skip",
					reason = "gl-rendering",
				},
			}),
			{
				exists = exists,
				derived = { { luau = "src/core/world/Tile.luau", upstream = "Mindustry", path = TILE } },
			}
		)
		assert.equal(problems, {})
	end,

	["check catches each kind of mistake"] = function()
		local problems = lib.check(
			status({
				{ upstream = "Mindustry", path = "a/Ported.java", status = "ported" },
				{
					upstream = "Mindustry",
					path = "a/Tested.java",
					status = "tested",
					luau = "src/core/world/Tile.luau",
				},
				{ upstream = "Mindustry", path = "a/Replaced.java", status = "replaced", by = "roblox/missing.luau" },
				{ upstream = "Mindustry", path = "a/Skipped.java", status = "skip", reason = "too-hard" },
				{ upstream = "Mindustry", path = "a/Unused.java", status = "skip", reason = "unused-arc" },
				{ upstream = "Mindustry", path = "a/Odd.java", status = "done" },
				{ upstream = "Mindustry", path = TILE, status = "todo" },
			}),
			{
				exists = exists,
				derived = { { luau = "src/core/world/Tile.luau", upstream = "Mindustry", path = TILE } },
				upstreamFiles = { Mindustry = { "a/Ported.java", "a/New.java" } },
			}
		)
		local function has(fragment: string)
			for _, p in problems do
				if string.find(p, fragment, 1, true) then
					return
				end
			end
			error(`no problem mentions "{fragment}":\n  ` .. table.concat(problems, "\n  "))
		end
		has("a/Ported.java: is ported but names no luau file")
		has("a/Tested.java: is tested but names no tests")
		has("a/Replaced.java: the file replacing it, roblox/missing.luau, doesn't exist")
		has([["too-hard" isn't an allowed skip reason]])
		has("only an Arc file can be skipped as unused-arc")
		has([[unknown status "done"]])
		has("src/core/world/Tile.luau: its header names Mindustry:" .. TILE .. ", which the tracker has as todo")
		has("Mindustry:a/New.java: in scope upstream but not listed")
		has("Mindustry:a/Odd.java: listed, but upstream has no such file")
	end,

	["a header may credit a shader, which the tracker doesn't list, and no other file that it doesn't"] = function()
		local function found(path: string): number
			return #lib.check(status({}), {
				exists = function(): boolean
					return true
				end,
				derived = { { luau = "roblox/client/render/Air.luau", upstream = "Mindustry", path = path } },
			})
		end
		assert.equal(found("core/assets/shaders/atmosphere.frag"), 0)
		assert.equal(found("core/assets/shaders"), 0)
		assert.equal(found("core/assets/shadersOfMine.java"), 1)
		assert.equal(found(TILE), 1)
	end,

	["an entry covers extra luau files through also"] = function()
		local function hasThese(paths: { string })
			return function(path: string): boolean
				for _, p in paths do
					if p == path then
						return true
					end
				end
				return false
			end
		end
		local ok = lib.check(
			status({
				{
					upstream = "Mindustry",
					path = "a/Comp.java",
					status = "partial",
					luau = "src/a/Comp.luau",
					also = { "src/a/Entity.luau" },
				},
			}),
			{
				exists = hasThese({ "src/a/Comp.luau", "src/a/Entity.luau" }),
				derived = {
					{ luau = "src/a/Comp.luau", upstream = "Mindustry", path = "a/Comp.java" },
					{
						luau = "src/a/Entity.luau",
						upstream = "Mindustry",
						path = "a/Comp.java",
						changes = "partial: x.",
					},
				},
			}
		)
		assert.equal(ok, {})
		local problems = lib.check(
			status({
				{
					upstream = "Mindustry",
					path = "a/Comp.java",
					status = "partial",
					luau = "src/a/Comp.luau",
					also = { "src/a/Missing.luau" },
				},
			}),
			{
				exists = hasThese({ "src/a/Comp.luau" }),
				derived = {
					{ luau = "src/a/Comp.luau", upstream = "Mindustry", path = "a/Comp.java" },
				},
			}
		)
		assert.equal(problems, { "Mindustry:a/Comp.java: its also file src/a/Missing.luau doesn't exist" })
	end,

	["partial entries, translated paths and upstream's tests"] = function()
		local APP = "tests/src/test/java/ApplicationTests.java"
		assert.equal(lib.luauPath("Mindustry", TILE), "src/core/world/Tile.luau")
		assert.equal(lib.luauPath("Mindustry", "core/src/mindustry/Vars.java"), "src/core/Vars.luau")
		assert.equal(lib.luauPath("Arc", "arc-core/src/arc/util/Time.java"), "src/core/arc/util/Time.luau")
		assert.equal(lib.luauPath("Mindustry", APP), "tests/upstream/mindustry/ApplicationTests.spec.luau")
		assert.equal(
			lib.luauPath("Arc", "arc-core/test/math/MathfTest.java"),
			"tests/upstream/arc/math/MathfTest.spec.luau"
		)
		assert.equal(lib.luauPath("Mindustry", "a/Elsewhere.java"), nil)

		local files = {
			["src/core/world/Tile.luau"] = true,
			["src/world/Tile.luau"] = true,
			["tests/upstream/mindustry/ApplicationTests.spec.luau"] = true,
		}
		local function has(path: string): boolean
			return files[path] == true
		end
		local appSpec = "tests/upstream/mindustry/ApplicationTests.spec.luau"
		local ok = lib.check(
			status({
				{ upstream = "Mindustry", path = TILE, status = "partial", luau = "src/core/world/Tile.luau" },
				{ upstream = "Mindustry", path = APP, status = "partial", luau = appSpec },
			}),
			{
				exists = has,
				derived = {
					{ luau = "src/core/world/Tile.luau", upstream = "Mindustry", path = TILE, changes = "partial: x." },
					{ luau = appSpec, upstream = "Mindustry", path = APP, changes = "partial: timers." },
				},
			}
		)
		assert.equal(ok, {})

		local problems = lib.check(
			status({
				{ upstream = "Mindustry", path = TILE, status = "ported", luau = "src/world/Tile.luau" },
				{ upstream = "Mindustry", path = APP, status = "partial", luau = appSpec },
			}),
			{
				exists = has,
				derived = {
					{ luau = "src/world/Tile.luau", upstream = "Mindustry", path = TILE, changes = "partial: x." },
					{ luau = appSpec, upstream = "Mindustry", path = APP, changes = "none." },
				},
			}
		)
		assert.equal(problems, { -- sorted
			"Mindustry:"
				.. TILE
				.. ": its luau file is src/world/Tile.luau, but upstream's path puts it at "
				.. "src/core/world/Tile.luau",
			"src/world/Tile.luau: its header says partial, but the tracker has it as ported",
			appSpec .. ": is partial, but its header's Changes doesn't start with \"partial:\"",
		})
	end,

	["encode writes one entry per line and round-trips through JSON"] = function()
		local s = status({
			{ upstream = "Arc", path = "arc-core/src/arc/math/Mathf.java", status = "todo" },
			{
				upstream = "Mindustry",
				path = TILE,
				status = "tested",
				luau = "src/core/world/Tile.luau",
				tests = { "tests/Tile.spec.luau" },
				note = 'buffer-backed, "fast"',
			},
		})
		local text = lib.encode(s)
		local decoded = serde.decode("json", text) :: lib.Status
		assert.equal(decoded.entries[1].path, TILE, "Mindustry sorts first")
		assert.equal(decoded.entries[1].note, 'buffer-backed, "fast"')
		assert.equal(decoded.entries[2].upstream, "Arc")
		assert.equal(lib.encode(decoded), text, "encoding is stable")
	end,

	["derivedFrom reads a derived header and ignores an original one"] = function()
		local upstream, path, changes = lib.derivedFrom(
			"--!strict\n-- Rodustry: derived from Mindustry "
				.. TILE
				.. " at v160.8 (GPL-3.0, Anuke and contributors).\n"
				.. "-- Translated to Luau by Jlore Studios, 2026-12-10. Changes: partial: the floor so far.\n"
		)
		assert.equal({ upstream, path, changes }, { "Mindustry", TILE, "partial: the floor so far." })
		assert.equal({ lib.derivedFrom("--!strict\n-- Rodustry: original file (GPL-3.0).\nlocal x = 1\n") }, {})
	end,

	["merge3 joins two branches' entries and names the ones both changed"] = function()
		local function entry(name: string, state: string, luau: string?): lib.Entry
			return { upstream = "Mindustry", path = `core/src/mindustry/{name}.java`, status = state, luau = luau }
		end
		local base = status({ entry("A", "todo"), entry("B", "todo"), entry("C", "todo"), entry("D", "todo") })
		local ours = status({
			entry("A", "partial", "src/core/A.luau"),
			entry("B", "todo"),
			entry("C", "partial", "src/core/C.luau"),
			entry("D", "ported", "src/core/D.luau"),
		})
		local theirs = status({
			entry("A", "todo"),
			entry("B", "tested", "src/core/B.luau"),
			entry("C", "ported", "src/core/C.luau"),
			entry("D", "ported", "src/core/D.luau"),
			entry("E", "todo"),
		})
		local merged, conflicts = lib.merge3(base, ours, theirs)
		local states = {}
		for _, e in merged.entries do
			table.insert(states, e.status)
		end
		assert.equal(states, { "partial", "tested", "partial", "ported", "todo" })
		assert.equal(conflicts, { "Mindustry:core/src/mindustry/C.java" })
	end,

	["merge3 keeps a removal, and reports an entry removed on one side and changed on the other"] = function()
		local function entry(name: string, state: string): lib.Entry
			return { upstream = "Mindustry", path = `core/src/mindustry/{name}.java`, status = state }
		end
		local base = status({ entry("A", "todo"), entry("B", "todo"), entry("C", "todo"), entry("D", "todo") })
		local ours = status({ entry("A", "todo"), entry("C", "skip") })
		local theirs = status({ entry("B", "todo"), entry("D", "skip") })
		local merged, conflicts = lib.merge3(base, ours, theirs)
		assert.equal(#merged.entries, 1, "A is gone on their side, B on ours, D on ours")
		assert.equal(merged.entries[1].status, "skip")
		assert.equal(conflicts, { "Mindustry:core/src/mindustry/C.java", "Mindustry:core/src/mindustry/D.java" })
	end,

	["the committed tracker is consistent with this repository"] = function()
		local committed = serde.decode("json", fs.readFile("port/status.json")) :: lib.Status
		local derived = {}
		for _, dir in { "src", "roblox", "tests" } do
			for _, path in source.files(dir) do
				local upstream, upath, changes = lib.derivedFrom(fs.readFile(path))
				if upstream and upath then
					table.insert(derived, { luau = path, upstream = upstream, path = upath, changes = changes })
				end
			end
		end
		assert.none(
			lib.check(committed, { exists = fs.isFile, derived = derived }),
			"port/status.json problems (docs/PLAN.md, M2)"
		)
		assert.equal(fs.readFile("PORT_STATUS.md"), lib.report(committed), "PORT_STATUS.md is current")
		assert.equal(fs.readFile("port/status.json"), lib.encode(committed), "port/status.json is canonical")
	end,
}
