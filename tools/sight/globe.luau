--!strict
-- Rodustry: original file (GPL-3.0).
-- The planets of the campaign as the client shows them, beside the same as upstream's shaders draw it (planets.luau).
--
--   lune run tools/sight/globe                 every moment
--   lune run tools/sight/globe erekir          those whose names begin so
--   AIR=1 lune run tools/sight/globe           each with the planets' air, to look at
--   SIZE=1280x720 lune run tools/sight/globe   as large as that, in place of 640x360
--
-- build/sight/globe-<moment>.png has the client's on the left, then upstream's, then how far they are apart.
local fs = require("@lune/fs")
local process = require("@lune/process")

local compare = require("./compare")
local paint = require("./paint")
local Planets = require("./planets")
local screens = require("../../tests/roblox/screens")

local FOLDER = "build/sight"
local MOST = tonumber(process.env.MOST) or 6
local WIDE, HIGH = string.match(process.env.SIZE or "640x360", "^(%d+)x(%d+)$")
assert(WIDE ~= nil, "SIZE is a width and a height, as 640x360")
local AIR = process.env.AIR ~= nil

-- What is known is known of one size, without the air, and with the colors that upstream's packer makes (planets.luau).
local COLORS = "upstream/mindustry/core/assets/sprites/block_colors.png"
local wrong, told = 0, process.env.SIZE == nil and not AIR and fs.isFile(COLORS)
screens.playing("window", function(it)
	fs.writeDir(FOLDER)
	local globes = Planets.open(it, tonumber(WIDE) :: number, tonumber(HIGH) :: number)
	for _, name in globes.names do
		local wanted = #process.args == 0
		for _, start in process.args do
			wanted = wanted or string.sub(name, 1, #start) == start
		end
		if not wanted then
			continue
		end
		local began = os.clock()
		local look = globes.look(name, AIR)
		fs.writeFile(`{FOLDER}/globe-{name}.png`, paint.png(look.kept, look.plain, look.apart))
		local known = if told then `, {look.known} are known{if look.more then ": WRONG" else ""}` else ""
		print(string.format("%s: %d pixels differ%s, %.1f s", name, look.pixels, known, os.clock() - began))
		if look.more or not told then
			print(compare.text(look.patches, MOST))
		end
		wrong += if look.more and told then 1 else 0
	end
end)()
if told then
	print(`{wrong} moments differ by more than is known`)
end
process.exit(if wrong > 0 then 1 else 0)
