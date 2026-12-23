--!strict
-- Rodustry: original file (GPL-3.0).
-- CLAUDE.md, License: every Luau file says where it comes from, and every file runs in strict mode. A file
-- translated from upstream carries, after its --! directives:
--
--   -- Rodustry: derived from Mindustry <upstream path> at <tag> (GPL-3.0, Anuke and contributors).
--   -- Translated to Luau by Jlore Studios, <YYYY-MM-DD>. Changes: <one line>.
--
-- (or "derived from Arc <path> at <short commit> (Apache-2.0, Anuke and contributors)."), and an original file:
--
--   -- Rodustry: original file (GPL-3.0).
--
-- The GPL requires a modified file to say that it was modified and when; this is how Rodustry says it.

local fs = require("@lune/fs")
local assert = require("./assert")
local source = require("./source")

local DIRS = { "src", "roblox", "tests", "tools", "bench" }

local DERIVED = "^%-%- Rodustry: derived from (%a+) (%S+) at (%S+) %((.-)%)%.$"
local TRANSLATED = "^%-%- Translated to Luau by Jlore Studios, %d%d%d%d%-%d%d%-%d%d%. Changes: .+%.$"
local ORIGINAL = "^%-%- Rodustry: original file %(GPL%-3%.0%)%.$"
local LICENSES = {
	Mindustry = "GPL-3.0, Anuke and contributors",
	Arc = "Apache-2.0, Anuke and contributors",
}

-- What is wrong with a file's header, or nil.
local function problem(text: string): string?
	local lines = string.split(text, "\n")
	local i = 1
	local strict = false
	while lines[i] and string.match(lines[i], "^%-%-!") do
		if lines[i] == "--!strict" then
			strict = true
		end
		i += 1
	end
	if not strict then
		return "has no --!strict directive at the top"
	end
	local first = lines[i] or ""
	if string.match(first, ORIGINAL) then
		return nil
	end
	local origin, _, _, license = string.match(first, DERIVED)
	if origin then
		if LICENSES[origin] == nil then
			return `names an unknown upstream "{origin}" (Mindustry or Arc)`
		end
		if license ~= LICENSES[origin] then
			return `gives {origin}'s license as "{license}", not "{LICENSES[origin]}"`
		end
		if not string.match(lines[i + 1] or "", TRANSLATED) then
			return "is derived but its second header line is not the 'Translated to Luau by Jlore Studios' line"
		end
		return nil
	end
	return "has no Rodustry header line after its --! directives"
end

return {
	["every Luau file is strict and has a Rodustry header"] = function()
		local found: { string } = {}
		for _, dir in DIRS do
			for _, path in source.files(dir) do
				local why = problem(fs.readFile(path))
				if why then
					table.insert(found, `{path} {why}`)
				end
			end
		end
		assert.none(found, "files without a proper header (CLAUDE.md, License)")
	end,

	["the header check accepts both forms and rejects a bare file"] = function()
		assert.equal(problem("--!strict\n-- Rodustry: original file (GPL-3.0).\nreturn nil\n"), nil)
		assert.equal(
			problem(
				"--!strict\n--!native\n-- Rodustry: derived from Mindustry core/src/mindustry/world/Tile.java at v160.8 "
					.. "(GPL-3.0, Anuke and contributors).\n-- Translated to Luau by Jlore Studios, 2026-12-10. "
					.. "Changes: tiles live in buffers.\n"
			),
			nil
		)
		assert.truthy(problem("return nil\n"), "a file with nothing is rejected")
		assert.truthy(problem("--!strict\nreturn nil\n"), "a strict file without a header is rejected")
		assert.truthy(
			problem(
				"--!strict\n-- Rodustry: derived from Arc a/B.java at 7445105cd2 (GPL-3.0, Anuke and contributors).\n"
			),
			"Arc under the wrong license is rejected"
		)
	end,
}
