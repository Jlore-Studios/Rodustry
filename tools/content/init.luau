--!strict
-- Rodustry: original file (GPL-3.0).
-- The content data's command line (docs/PLAN.md, M4), run from the repository root:
--
--   lune run tools/content generate   write src/core/content/data/<type>.luau from data/upstream/content/constructed
--   lune run tools/content check      fail if a data module isn't what generate writes (CI's content job)

local fs = require("@lune/fs")
local process = require("@lune/process")

local lib = require("@self/lib")

local SOURCE = "data/upstream/content/constructed"
local TARGET = "src/core/content/data"

-- Each dump file and the module it makes, by module path.
local function build(): { [string]: string }
	local out = {}
	for _, file in fs.readDir(SOURCE) do
		if string.match(file, "%.json$") then
			local name = string.gsub(file, "%.json$", "")
			out[`{TARGET}/{name}.luau`] = lib.module(file, fs.readFile(`{SOURCE}/{file}`))
		end
	end
	return out
end

local command = process.args[1]
if command == "generate" then
	if not fs.isDir(TARGET) then
		fs.writeDir(TARGET)
	end
	for path, text in build() do
		fs.writeFile(path, text)
	end
	print(`content: wrote {TARGET}`)
elseif command == "check" then
	local stale = {}
	local built = build()
	for path, text in built do
		if not fs.isFile(path) or fs.readFile(path) ~= text then
			table.insert(stale, path)
		end
	end
	for _, file in fs.readDir(TARGET) do
		if built[`{TARGET}/{file}`] == nil then
			table.insert(stale, `{TARGET}/{file} (no dump makes it)`)
		end
	end
	table.sort(stale)
	if #stale > 0 then
		print("content: these data modules aren't what `lune run tools/content generate` writes:")
		for _, path in stale do
			print("  " .. path)
		end
		process.exit(1)
	end
	print("content: data modules current")
else
	print("usage: lune run tools/content generate|check")
	process.exit(2)
end
