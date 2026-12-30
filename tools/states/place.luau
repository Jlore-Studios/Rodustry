--!strict
-- Rodustry: original file (GPL-3.0).
-- Builds the place that plays the states (docs/lanes/states.md): the demo's, with its own server and States beside the client.
--
--   lune run tools/states/place                 this checkout's client, in build/RodustryStates.rbxl
--   lune run tools/states/place build/before    another one's (sh tools/before.sh [commit]), in build/RodustryStates-before.rbxl
--
-- The game's files, the pictures and the sounds are the ones in this checkout's build/, for both, if tools/files, tools/upload and
-- tools/sounds have put them there. The campaign needs the first.
local fs = require("@lune/fs")
local process = require("@lune/process") :: any
local serde = require("@lune/serde") :: any

local json = require("../json") :: any
local project = require("./project")

local folder = process.args[1]
if folder ~= nil then
	folder = string.gsub(folder, "/+$", "")
	if not fs.isFile(`{folder}/roblox/client/init.client.luau`) then
		error(`{folder} has no client in it: sh tools/before.sh makes one, in build/before`, 0)
	end
end
local commit = process.exec("git", { "rev-parse", "--short", "HEAD" })
local label = folder or `this checkout, {string.match(commit.stdout, "%x+") or "?"}`
local name = if folder ~= nil then `RodustryStates-{string.match(folder, "[^/]+$")}` else "RodustryStates"
fs.writeDir("build")
local path, place = `build/{name}.project.json`, `build/{name}.rbxl`
fs.writeFile(path, serde.encode("json", project(json.decode(fs.readFile("demo.project.json")), folder, label)))
local built = process.exec("rojo", { "build", path, "-o", place })
if not built.ok then
	error(built.stderr, 0)
end
if not fs.isDir("build/files") then
	print("No build/files: the campaign has no maps then. lune run tools/files makes them (docs/lanes/states.md).")
end
print(place)
