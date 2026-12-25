--!strict
-- Rodustry: original file (GPL-3.0).
-- A core on its way from one sector to another, or to another planet, as the client shows it, beside the same as upstream's sprite batch
-- draws it (flights.luau).
--
--   lune run tools/sight/launch                        all that can fly
--   lune run tools/sight/launch core-shard serpulo     one, through a planet's clouds
--
-- build/sight/launch-<block>-<way>-<part>.png has the client's on the left.
local fs = require("@lune/fs")
local process = require("@lune/process")

local compare = require("./compare")
local Flights = require("./flights")
local paint = require("./paint")

local FOLDER = "build/sight"
local PARTS = { 0.02, 0.1, 0.3, 0.5, 0.7, 0.9, 0.98 }
local all = {
	{ "core-shard", "serpulo", "lands", "starts" },
	{ "core-nucleus", "serpulo", "starts" },
	{ "core-bastion", "erekir", "lands" },
	{ "interplanetary-accelerator", "serpulo", "starts" },
}
if #process.args > 0 then
	all = { { process.args[1], process.args[2] or "serpulo", "lands", "starts" } }
end

fs.writeDir(FOLDER)
local looks, wrong = 0, 0
for _, one in all do
	local flights = Flights.open(one[1], one[2], 640, 360)
	for n = 3, #one do
		for _, part in PARTS do
			local look = flights.look(one[n], part)
			looks += 1
			fs.writeFile(`{FOLDER}/launch-{one[1]}-{one[n]}-{part}.png`, paint.png(look.kept, look.plain))
			if #look.patches > 0 then
				wrong += 1
				print(`{one[1]} {one[n]}, {part} of its way:`)
				print(compare.text(look.patches, 4))
			end
		end
	end
	flights.close()
end
print(`{looks} looks, {wrong} with something that differs`)
process.exit(if wrong > 0 then 1 else 0)
