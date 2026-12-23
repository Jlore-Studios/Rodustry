--!strict
-- Rodustry: original file (GPL-3.0).
-- The remote calls' command line, run from the repository root:
--
--   lune run tools/calls generate   write src/core/gen/CallData.luau from data/upstream/vectors/net-calls.json
--   lune run tools/calls check      fail if that module isn't what generate writes

local fs = require("@lune/fs")
local process = require("@lune/process")

local lib = require("@self/lib")

local command = process.args[1]
local text = lib.module(fs.readFile(lib.SOURCE))
if command == "generate" then
	fs.writeFile(lib.TARGET, text)
	print(`calls: wrote {lib.TARGET}`)
elseif command == "check" then
	if not fs.isFile(lib.TARGET) or fs.readFile(lib.TARGET) ~= text then
		print(`calls: {lib.TARGET} is stale: run lune run tools/calls generate`)
		process.exit(1)
	end
	print("calls: current")
else
	print("usage: lune run tools/calls generate|check")
	process.exit(2)
end
