--!strict
-- Rodustry: original file (GPL-3.0).
-- What Roblox has to draw in a recorded scene: parts, how many of them move, images, and an estimate of the draw calls (lib.luau says how that
-- is made, and how near it comes). Record first, 2 minutes, and then count, a second:
--
--   sh tools/draws/record.sh
--   lune run tools/draws build/draws/fight build/draws/crowded build/draws/crowdedfight
--
-- With several folders, as of before and after a change, their columns stand side by side. WINDOW is the recording's.
local fs = require("@lune/fs") :: any
local process = require("@lune/process") :: any
local serde = require("@lune/serde") :: any

local lib = require("@self/lib")

local ROWS = {
	{ "parts", "parts near the view" },
	{ "seen", "  in the view" },
	{ "moved", "  moved within 4 frames" },
	{ "solid", "  in the view, of one solid color" },
	{ "faint", "  half clear" },
	{ "decals", "  with a Decal" },
	{ "guis", "  with a SurfaceGui" },
	{ "labels", "    labels on those" },
	{ "nothing", "  with nothing to show" },
	{ "layers", "times that Decals and guis cover the view" },
	{ "images", "images" },
	{ "sprites", "different sprites of uploaded images" },
	{ "room", "  the pages of 1024 by 1024 that they'd fill" },
	{ "heights", "heights" },
	{ "calls", "draw calls, about" },
	{ "fewest", "  at least" },
	{ "guiCalls", "  of SurfaceGuis" },
	{ "onePage", "  with all uploaded sprites on one page" },
}

local folders: { string } = table.clone(process.args)
if #folders == 0 then
	table.insert(folders, "build/draws/fight")
end
local width, height = string.match(process.env.WINDOW or "911x416", "^(%d+)x(%d+)$")
local wide = (tonumber(width) or 911) / (tonumber(height) or 416)
local columns: { { [string]: number } } = {}
for n, folder in folders do
	local path = `{folder}/scenes.json`
	if not fs.isFile(path) then
		print(`draws: no {path}: the head of tools/draws/init.luau says how to record one`)
		process.exit(1)
	end
	local scenes: { lib.Scene } = serde.decode("json", fs.readFile(path))
	local mean: { [string]: number } = {}
	for _, scene in scenes do
		for key, value in lib.count(scene, wide) :: any do
			mean[key] = (mean[key] or 0) + value / #scenes
		end
	end
	columns[n] = mean
end
print(string.format("%-46s", `the mean of a recording's scenes`) .. table.concat(folders, "  "))
for _, row in ROWS do
	local line = string.format("%-44s", row[2])
	for n, folder in folders do
		line ..= string.format(
			`%{math.max(8, #folder + 2)}.{if row[1] == "layers" or row[1] == "room" then 1 else 0}f`,
			columns[n][row[1]]
		)
	end
	print(line)
end
