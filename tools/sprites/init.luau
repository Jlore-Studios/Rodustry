--!strict
-- Rodustry: original file (GPL-3.0).
-- The sprite manifest's command line (docs/PLAN.md, M14), run from the repository root:
--
--   sh tools/sprites/run.sh           run upstream's packer, then generate
--   lune run tools/sprites generate   write data/upstream/sprites.json from what the packer left in upstream/, and
--                                     src/view/SpriteData.luau from that
--   lune run tools/sprites check      fail if SpriteData.luau isn't what generate writes from sprites.json (also in
--                                     tests/view/Sprites.spec.luau)
local fs = require("@lune/fs")
local process = require("@lune/process")

local lib = require("@self/lib")

local command = process.args[1]
if command == "generate" then
	local rows = lib.rows()
	local manifest = lib.json(rows)
	fs.writeFile(lib.MANIFEST, manifest)
	fs.writeFile(lib.MODULE, lib.module(manifest))
	print(`sprites: wrote {#rows} sprites to {lib.MANIFEST} and {lib.MODULE}`)
elseif command == "check" then
	if fs.readFile(lib.MODULE) ~= lib.module(fs.readFile(lib.MANIFEST)) then
		print(`sprites: {lib.MODULE} is stale: run lune run tools/sprites generate`)
		process.exit(1)
	end
	print("sprites: up to date")
else
	print("usage: lune run tools/sprites (generate | check)")
	process.exit(1)
end
