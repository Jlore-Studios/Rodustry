--!strict
-- Rodustry: original file (GPL-3.0).
-- Large guns that fire fast: heavier than a small one, and still short enough to come six times a second.
local Family = require("../Family")
local Kit = require("../Kit")
local Parts = require("../Parts")

local family: Family.Family = {
	title = "Large guns that fire fast",
	loudness = -30.5,
	within = 3,
	sounds = {
		shootCyclone = {
			use = "The cyclone's flak, six times a second, and the eclipse's",
			volume = 1,
			over = 0,
			make = function(kit)
				return Parts.gun(kit, {
					burst = { 2600, 340, 0.08, 0.22 },
					thump = { 190, 66, 0.07, 0.24 },
					weight = 0.95,
					barrel = { of = "bar", tone = 236, rings = 0.12, dull = 0.55 },
					ringing = 0.28,
					bolt = { 0.085, 1080, 0.05 },
					drive = 2.6,
					top = 3600,
					room = { 0.25, 0.4 },
				})
			end,
		},
		shootSpectre = {
			use = "The spectre's cannons, eight times a second; the antumbra and the sei",
			volume = 1,
			over = 0.5,
			make = function(kit)
				return Parts.gun(kit, {
					burst = { 2300, 260, 0.08, 0.2 },
					thump = { 165, 56, 0.07, 0.25 },
					weight = 1.15,
					barrel = { of = "bar", tone = 198, rings = 0.12, dull = 0.5 },
					ringing = 0.25,
					bolt = { 0.075, 900, 0.05 },
					drive = 3,
					top = 3300,
					room = { 0.25, 0.35 },
				})
			end,
		},
		shootReign = {
			use = "The reign, the greatest of the walkers, seven times a second",
			volume = 1,
			over = 1,
			make = function(kit)
				return Parts.gun(kit, {
					burst = { 2700, 280, 0.1, 0.26 },
					thump = { 175, 52, 0.09, 0.32 },
					weight = 1.15,
					barrel = { of = "box", tone = 152, rings = 0.18, dull = 0.6 },
					ringing = 0.35,
					drive = 3.2,
					top = 3500,
					room = { 0.35, 0.4 },
				})
			end,
		},
		shootScepterSecondary = {
			use = "The scepter's small guns, four or five times a second",
			volume = 1,
			over = -2,
			make = function(kit)
				return Parts.gun(kit, {
					burst = { 2800, 480, 0.055, 0.15 },
					thump = { 225, 84, 0.05, 0.17 },
					weight = 0.8,
					barrel = { of = "bar", tone = 352, rings = 0.08, dull = 0.5 },
					ringing = 0.25,
					bolt = { 0.06, 1500, 0.04 },
					drive = 2.2,
					top = 3700,
				})
			end,
		},
		shootDisperse = {
			use = "The disperse, which bursts among aircraft, six times a second",
			volume = 1,
			over = 0,
			make = function(kit)
				return Parts.gun(kit, {
					burst = { 2100, 420, 0.1, 0.24 },
					thump = { 180, 74, 0.08, 0.22 },
					weight = 0.8,
					barrel = { of = "plate", tone = 288, rings = 0.14, dull = 0.7 },
					ringing = 0.35,
					drive = 2.4,
					top = 3400,
					room = { 0.3, 0.4 },
				})
			end,
		},
		shootStell = {
			use = "The stell, a small tank, once a second; the vanquish's side guns",
			volume = 1,
			over = 0,
			make = function(kit)
				return Parts.gun(kit, {
					burst = { 2500, 380, 0.07, 0.19 },
					thump = { 195, 70, 0.06, 0.24 },
					weight = 0.95,
					barrel = { of = "box", tone = 246, rings = 0.12, dull = 0.55 },
					ringing = 0.35,
					bolt = { 0.13, 980, 0.06 },
					drive = 2.4,
					top = 3500,
					room = { 0.25, 0.4 },
				})
			end,
		},
		shootLocus = {
			use = "The locus, a tank with two barrels, three times a second",
			volume = 1,
			over = 0,
			make = function(kit)
				return Parts.gun(kit, {
					burst = { 2900, 420, 0.06, 0.18 },
					thump = { 215, 76, 0.055, 0.22 },
					weight = 0.9,
					barrel = { of = "bar", tone = 312, rings = 0.14, dull = 0.6 },
					ringing = 0.35,
					bolt = { 0.1, 1250, 0.05 },
					drive = 2.3,
					top = 3800,
					room = { 0.3, 0.4 },
				})
			end,
		},
		shootHorizon = {
			use = "The horizon lets a bomb fall, five times a second",
			doubt = "whether the whistle of a bomb is too much five times a second",
			volume = 1,
			over = -3,
			make = function(kit)
				local gun = Parts.gun(kit, {
					burst = { 1100, 300, 0.05, 0.1 },
					thump = { 210, 100, 0.05, 0.13 },
					weight = 0.8,
					drive = 1.4,
					top = 2200,
				})
				-- A latch, and a short whistle that falls with it.
				kit:add(gun, kit:ring(kit:strike(0, 0.002), kit:body("plate", 760, 0.06, 0.65)), 0.18)
				local whistle = kit:fm(Kit.glide({ 0.04, 940 }, { 0.5, 420 }), 1, 0.4)
				return kit:add(
					gun,
					kit:shaped(whistle, Kit.line({ 0.03, 0 }, { 0.12, 1 }, { 0.28, 0.5 }, { 0.5, 0 })),
					0.07
				)
			end,
		},
		shootFuse = {
			use = "The fuse: three short, wide bolts at once, nearly twice a second",
			volume = 1,
			over = 1.5,
			make = function(kit)
				return Parts.gun(kit, {
					burst = { 3600, 420, 0.09, 0.24 },
					thump = { 200, 64, 0.07, 0.27 },
					weight = 1,
					barrel = { of = "plate", tone = 330, rings = 0.16, dull = 0.7 },
					ringing = 0.4,
					drive = 3.2,
					top = 4200,
					room = { 0.3, 0.4 },
				})
			end,
		},
	},
}

return family
