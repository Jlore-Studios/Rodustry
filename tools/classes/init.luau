--!strict
-- Rodustry: original file (GPL-3.0).
-- The class metadata's command line, run from the repository root:
--
--   lune run tools/classes generate   write src/core/java/ClassData.luau from data/upstream/vectors/mod-classes.json
--   lune run tools/classes check      fail if that module isn't what generate writes

local fs = require("@lune/fs")
local process = require("@lune/process")

local lib = require("@self/lib")

local command = process.args[1]
local text = lib.module(fs.readFile(lib.SOURCE))
if command == "generate" then
	fs.writeFile(lib.TARGET, text)
	print(`classes: wrote {lib.TARGET}`)
elseif command == "check" then
	if not fs.isFile(lib.TARGET) or fs.readFile(lib.TARGET) ~= text then
		print(`classes: {lib.TARGET} is stale: run lune run tools/classes generate`)
		process.exit(1)
	end
	print("classes: current")
else
	print("usage: lune run tools/classes generate|check")
	process.exit(2)
end
