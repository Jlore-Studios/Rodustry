--!strict
-- Rodustry: original file (GPL-3.0).
-- How much memory the port needs (docs/lanes/memory.md):
--
--   lune run tools/memory                       the modules, the content, and an empty world by its size
--   lune run tools/memory serpulo-27 [least]    a server that lands in a sector: what its world takes, and where all of it is,
--                                               by lines of `least` MB or more, 2 without it
--   sh tools/memory/client.sh [serpulo-27]      a client of the demo place in it, with its Instances
--
-- It is what Luau has in use once the collector went over everything (heap.luau), with modules that are interpreted, as on a
-- computer. Roblox's own objects, images and sounds aren't in it, nor the bytecode of the modules that are loaded.
local process = require("@lune/process")

local heap = require("@self/heap")
local loader = require("../bench/loader")
local Tally = require("@self/tally")

loader.keeps = false
local load = loader.new("none")
local last = heap.size()

local function say(name: string, per: number?)
	local now = heap.size()
	local each = if per ~= nil then string.format("%8.0f bytes a tile", (now - last) * 1048576 / per) else ""
	print(string.format("%-28s %8.1f MB, of %8.1f %s", name, now - last, now, each))
	last = now
end

local sector = process.args[1]
if sector ~= nil then
	local landing, host = load("tools/bases/landing"), load("tests/hostcampaign")
	host.closing(function()
		landing.open(load("src/core/ui/dialogs/PlanetDialog"))
		say("the modules")
		local world = host.create({ campaign = { sector = landing.sector(sector) } })
		load("src/api").settleClasses()
		local Vars, Groups = load("src/core/Vars"), load("src/core/gen/Groups")
		say("content and the sector", Vars.world:width() * Vars.world:height())
		world:step(60)
		say("60 ticks")
		local least = tonumber(process.args[2]) or 2
		print(table.concat(Tally.tree({ Vars = Vars, Groups = Groups }, least), "\n"))
	end)()
	return
end

say("nothing")
local Api = load("src/api")
say("the modules of src/api")

-- Without a local that would hold the last world while the next is made.
local function with(size: number)
	local blocks = { { block = "core-shard", x = 30, y = 30, team = "sharded" } }
	local map = { width = size, height = size, blocks = blocks }
	Api.createWorld({ map = map, mode = "sandbox", seed = 1 }):close()
end
with(50)
say("content, and 50 by 50 tiles")
for _, size in { 200, 500 } do
	with(50)
	last = heap.size()
	with(size)
	say(`{size} by {size} tiles`, size * size - 2500)
end
