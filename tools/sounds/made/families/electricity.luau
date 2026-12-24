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
		shootPulsar = {
			use = "The pulsar's arc, which hurts and mends, twice a second",
			volume = 1,
			over = -1.5,
			make = function(kit)
				local needles = Parts.crackle(kit, 75, Kit.glide({ 0, 2400 }, { 0.3, 1300 }), 0.035)
				local hum = kit:fm(Kit.glide({ 0, 392 }, { 0.35, 196 }), 1.5, Kit.hit(0.002, 0.3))
				local out = kit:mix(
					{ kit:full(kit:shaped(needles, Kit.hit(0.002, 0.5))), 0.6 },
					{ kit:shaped(hum, Kit.hit(0.004, 0.4)), 0.4 },
					{ Parts.burst(kit, 2600, 600, 0.04, 0.1), 0.35 },
					{ Parts.thump(kit, 170, 88, 0.06, 0.14), 0.45 }
				)
				return kit:room(kit:low(kit:driven(out, 1.8), 3900, 0.6), 0.25, 0.35)
			end,
		},
		shootEnergyField = {
			use = "The aegires strikes all that is around it, once a second",
			volume = 1,
			over = 1.5,
			make = function(kit)
				local needles = Parts.crackle(kit, 70, Kit.glide({ 0, 2600 }, { 0.8, 1000 }), 0.05)
				local buzz = kit:band(kit:tone(Kit.glide({ 0, 116 }, { 0.8, 58 }), "saw"), 800, 0.6)
				local out = kit:mix(
					{ kit:full(kit:shaped(needles, Kit.hit(0.003, 0.95))), 0.7 },
					{ kit:shaped(buzz, Kit.hit(0.004, 0.8)), 0.6 },
					{ Parts.burst(kit, 3000, 300, 0.1, 0.25), 0.5 },
					{ Parts.thump(kit, 140, 46, 0.14, 0.5), 0.8 }
				)
				return kit:room(kit:low(kit:driven(out, 2.4), 4000, 0.6), 0.55, 0.45)
			end,
		},
	},
}

return family
