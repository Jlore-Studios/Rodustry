--!strict
-- Rodustry: original file (GPL-3.0).
-- Electricity: needles that jump about in bursts, over a hum that breaks off.
local Family = require("../Family")
local Kit = require("../Kit")
local Parts = require("../Parts")

local family: Family.Family = {
	title = "Electricity",
	loudness = -26,
	within = 4,
	sounds = {
		shootArc = {
			use = "The arc, twice a second; lightning from surge walls and from units that throw it",
			doubt = "whether it is a spark or only a rattle",
			volume = 1,
			over = -1,
			make = function(kit)
				local needles = Parts.crackle(kit, 85, Kit.glide({ 0, 3000 }, { 0.3, 1500 }), 0.03)
				local buzz = kit:band(kit:tone(Kit.glide({ 0, 150 }, { 0.35, 96 }), "saw"), 1100, 0.6)
				local out = kit:mix(
					{ kit:shaped(kit:full(needles), Kit.hit(0.001, 0.5)), 0.8 },
					{ kit:shaped(buzz, Kit.hit(0.002, 0.34)), 0.75 },
					{ Parts.burst(kit, 3800, 700, 0.03, 0.07), 0.5 },
					{ Parts.thump(kit, 160, 78, 0.06, 0.14), 0.5 }
				)
				return kit:room(kit:low(kit:driven(out, 2.2), 4600, 0.6), 0.2, 0.35)
			end,
		},
	},
}

return family
