--!strict
-- Rodustry: original file (GPL-3.0).
-- Missiles as they leave: a pop and a rush of air.
local Family = require("../Family")
local Kit = require("../Kit")
local Parts = require("../Parts")

local family: Family.Family = {
	title = "Missiles",
	loudness = -29,
	within = 5,
	sounds = {
		shootMissile = {
			use = "The swarmer, which sends them off in rows, and large aircraft",
			doubt = "whether the rush is a rocket or only wind",
			volume = 1,
			over = -1.5,
			make = function(kit)
				return Parts.rocket(kit, {
					pop = 0.55,
					rush = { 700, 1500, 420 },
					peak = 0.07,
					fall = 0.95,
					burn = 260,
					roar = 0.7,
					top = 3800,
				})
			end,
		},
		shootMissileShort = {
			use = "Small ships and the bryde, two or three times a second",
			volume = 1,
			over = -2.5,
			make = function(kit)
				return Parts.rocket(kit, {
					pop = 0.6,
					rush = { 800, 1700, 520 },
					peak = 0.05,
					fall = 0.7,
					burn = 290,
					roar = 0.6,
					top = 3900,
					room = { 0.25, 0.35 },
				})
			end,
		},
		shootMissileLong = {
			use = "The zenith and the sei, whose missiles go in pairs",
			volume = 1,
			over = -0.5,
			make = function(kit)
				return Parts.rocket(kit, {
					pop = 0.6,
					rush = { 560, 1300, 300 },
					peak = 0.09,
					fall = 1.3,
					burn = 210,
					roar = 0.85,
					top = 3500,
					room = { 0.45, 0.4 },
				})
			end,
		},
		shootMissilePlasma = {
			use = "The cyerce's missiles, which break into plasma",
			volume = 1,
			over = -0.5,
			make = function(kit)
				local rocket = Parts.rocket(kit, {
					pop = 0.45,
					rush = { 600, 1400, 340 },
					peak = 0.09,
					fall = 1.25,
					burn = 220,
					roar = 0.7,
					top = 3500,
					room = { 0.45, 0.4 },
				})
				local tone = kit:fm(Kit.glide({ 0, 520 }, { 0.7, 220 }), 1.5, 1.4)
				return kit:add(rocket, kit:shaped(tone, Kit.hit(0.02, 0.9)), 0.16)
			end,
		},
		shootMissilePlasmaShort = {
			use = "The poly's small missile, twice a second",
			volume = 1,
			over = -2.5,
			make = function(kit)
				local rocket = Parts.rocket(kit, {
					pop = 0.4,
					rush = { 800, 1700, 600 },
					peak = 0.05,
					fall = 0.65,
					burn = 300,
					roar = 0.5,
					top = 3800,
					room = { 0.25, 0.35 },
				})
				local tone = kit:fm(Kit.glide({ 0, 740 }, { 0.3, 330 }), 1.5, 1.2)
				return kit:add(rocket, kit:shaped(tone, Kit.hit(0.01, 0.45)), 0.16)
			end,
		},
		shootMissileSmall = {
			use = "The quell sends a missile that is steered",
			volume = 1,
			over = 0,
			make = function(kit)
				return Parts.rocket(kit, {
					pop = 0.7,
					rush = { 480, 1150, 380 },
					peak = 0.08,
					fall = 1,
					burn = 190,
					roar = 1,
					top = 3300,
					room = { 0.4, 0.4 },
				})
			end,
		},
		shootMissileLarge = {
			use = "The anthicus and the disrupt send large missiles that are steered",
			volume = 0.55,
			over = 0.5,
			make = function(kit)
				return Parts.rocket(kit, {
					pop = 0.9,
					rush = { 380, 950, 240 },
					peak = 0.13,
					fall = 1.45,
					burn = 150,
					roar = 1.3,
					top = 3000,
					room = { 0.55, 0.45 },
				})
			end,
		},
		shootScathe = {
			use = "The scathe launches its great missile across the map, every ten seconds",
			volume = 1,
			over = 4,
			make = function(kit)
				local rocket = Parts.rocket(kit, {
					pop = 1,
					rush = { 260, 900, 150 },
					peak = 0.4,
					fall = 2.7,
					burn = 120,
					roar = 1.7,
					top = 3200,
					room = { 0.85, 0.5 },
				})
				return kit:add(rocket, kit:room(Parts.thump(kit, 120, 34, 0.25, 1.1), 0.8, 0.4), 0.8)
			end,
		},
		shootRetusa = {
			use = "The retusa drops a torpedo into the water",
			volume = 0.9,
			over = -2,
			make = function(kit)
				-- A splash, and a small screw that runs away.
				local splash = kit:shaped(
					kit:band(kit:noise(), Kit.glide({ 0, 900 }, { 0.12, 480 }, { 0.6, 260 }), 0.8),
					Kit.hit(0.008, 0.45)
				)
				local screw = kit:shaped(
					kit:band(kit:tone(Kit.glide({ 0.08, 70 }, { 0.8, 128 }), "saw"), 420, 1.2),
					Kit.line({ 0.06, 0 }, { 0.2, 1 }, { 0.5, 0.5 }, { 0.84, 0 })
				)
				local out = kit:mix(
					{ kit:full(splash), 0.7 },
					{ kit:full(screw), 0.22 },
					{ Parts.thump(kit, 170, 66, 0.09, 0.25), 0.7 }
				)
				return kit:room(kit:low(kit:driven(out, 1.6), 2800, 0.6), 0.35, 0.35)
			end,
		},
	},
}

return family
