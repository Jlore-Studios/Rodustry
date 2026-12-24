--!strict
-- Rodustry: original file (GPL-3.0).
-- Lasers and plasma, by the shot: a tone that falls. The small ones are heard as often as small guns, and are as soft.
local Family = require("../Family")
local Kit = require("../Kit")
local Parts = require("../Parts")

local family: Family.Family = {
	title = "Lasers and plasma",
	loudness = -26,
	within = 4,
	sounds = {
		shootLaser = {
			use = "Novas, megas and other units with small lasers, twice a second from each",
			volume = 1,
			over = -2.5,
			make = function(kit)
				return Parts.laser(kit, {
					tone = { 1250, 260, 0.13, 0.24 },
					ratio = 1.5,
					index = 1.6,
					hiss = 0.35,
					from = 3000,
					thump = { 190, 90, 0.05, 0.11 },
					weight = 0.35,
					top = 3600,
				})
			end,
		},
		shootLancer = {
			use = "The lancer's bolt, after its charge; quasars",
			volume = 1,
			over = 1.5,
			make = function(kit)
				return Parts.laser(kit, {
					tone = { 880, 110, 0.32, 0.7 },
					ratio = 1.41,
					index = 3.2,
					hiss = 0.55,
					from = 3600,
					thump = { 170, 48, 0.14, 0.5 },
					weight = 0.9,
					top = 4200,
					room = { 0.5, 0.4 },
					drive = 2.4,
				})
			end,
		},
		shootCleroi = {
			use = "The cleroi's bolts, twice a second",
			volume = 1,
			over = -1.5,
			make = function(kit)
				return Parts.laser(kit, {
					tone = { 980, 230, 0.16, 0.34 },
					ratio = 1.5,
					index = 2,
					hiss = 0.4,
					from = 2600,
					thump = { 180, 76, 0.07, 0.2 },
					weight = 0.55,
					top = 3400,
				})
			end,
		},
		shootAvert = {
			use = "The avert, a small aircraft, nearly twice a second",
			volume = 1,
			over = -2,
			make = function(kit)
				return Parts.laser(kit, {
					tone = { 1400, 330, 0.14, 0.32 },
					ratio = 2,
					index = 1.2,
					hiss = 0.35,
					from = 3000,
					thump = { 200, 90, 0.05, 0.15 },
					weight = 0.4,
					top = 3600,
				})
			end,
		},
		shootElude = {
			use = "The elude, a small hovering thing, more than once a second",
			volume = 1,
			over = -2,
			make = function(kit)
				return Parts.laser(kit, {
					tone = { 740, 260, 0.18, 0.36 },
					ratio = 1,
					index = 1.6,
					hiss = 0.45,
					from = 2200,
					thump = { 190, 85, 0.06, 0.18 },
					weight = 0.5,
					top = 3000,
				})
			end,
		},
		shootMalign = {
			use = "The malign, seventeen a second, and the tecta",
			doubt = "whether seventeen a second are a stream or a saw",
			volume = 1,
			over = -1.5,
			make = function(kit)
				return Parts.laser(kit, {
					tone = { 620, 170, 0.12, 0.26 },
					ratio = 1.5,
					index = 1.8,
					hiss = 0.35,
					from = 2100,
					thump = { 170, 72, 0.06, 0.2 },
					weight = 0.6,
					top = 2700,
					attack = 0.004,
				})
			end,
		},
		shootEclipse = {
			use = "The eclipse's two great bolts, more than once a second",
			volume = 1,
			over = 2,
			make = function(kit)
				return Parts.laser(kit, {
					tone = { 760, 88, 0.36, 0.75 },
					ratio = 1.5,
					index = 3.6,
					hiss = 0.6,
					from = 3200,
					thump = { 150, 42, 0.16, 0.6 },
					weight = 1,
					top = 3900,
					room = { 0.6, 0.45 },
					drive = 2.8,
				})
			end,
		},
		shootAfflict = {
			use = "The afflict sends a slow ball of plasma, more than once a second",
			volume = 1,
			over = 1.5,
			make = function(kit)
				return Parts.laser(kit, {
					tone = { 330, 72, 0.4, 0.9 },
					ratio = 1.5,
					index = 3,
					hiss = 0.5,
					from = 1700,
					thump = { 130, 38, 0.18, 0.75 },
					weight = 1,
					top = 2900,
					room = { 0.65, 0.45 },
					drive = 2.4,
				})
			end,
		},
		shootQuad = {
			use = "The quad lets a great ball of green plasma fall, once a second",
			volume = 1,
			over = 0.5,
			make = function(kit)
				return Parts.laser(kit, {
					tone = { 560, 105, 0.42, 0.8 },
					ratio = 1,
					index = 2.2,
					hiss = 0.35,
					from = 1500,
					thump = { 140, 46, 0.14, 0.5 },
					weight = 0.85,
					top = 2700,
					room = { 0.5, 0.4 },
					attack = 0.006,
					drive = 1.8,
				})
			end,
		},
		shootNavanax = {
			use = "The navanax's cannon, which stops machines where it hits, once a second",
			volume = 1,
			over = 2,
			make = function(kit)
				local shot = Parts.laser(kit, {
					tone = { 470, 80, 0.38, 0.85 },
					ratio = 1.41,
					index = 4,
					hiss = 0.6,
					from = 2600,
					thump = { 140, 40, 0.17, 0.65 },
					weight = 1,
					top = 3500,
					room = { 0.6, 0.45 },
					drive = 2.6,
				})
				local sparks = Parts.crackle(kit, 45, 1900, 0.05)
				return kit:add(shot, kit:full(kit:shaped(sparks, Kit.hit(0.01, 0.9))), 0.14)
			end,
		},
		shootBeamPlasma = {
			use = "The vela's beam as it breaks out",
			volume = 1,
			over = 2,
			make = function(kit)
				return Parts.laser(kit, {
					tone = { 520, 98, 0.3, 0.8 },
					ratio = 1.5,
					index = 3,
					hiss = 0.75,
					from = 3000,
					thump = { 150, 46, 0.14, 0.5 },
					weight = 0.9,
					top = 3800,
					room = { 0.5, 0.4 },
					drive = 2.4,
				})
			end,
		},
		shootBeamPlasmaSmall = {
			use = "The navanax's beams as they break out",
			volume = 1,
			over = 0,
			make = function(kit)
				return Parts.laser(kit, {
					tone = { 660, 146, 0.26, 0.65 },
					ratio = 1.5,
					index = 2.6,
					hiss = 0.65,
					from = 3200,
					thump = { 170, 62, 0.11, 0.35 },
					weight = 0.7,
					top = 3800,
					room = { 0.4, 0.4 },
					drive = 2,
				})
			end,
		},
		shootMeltdown = {
			use = "The meltdown breaks out, and burns for nearly four seconds with its loop over it",
			volume = 1,
			over = 4,
			make = function(kit)
				local strike = Parts.laser(kit, {
					tone = { 640, 73.4, 0.6, 1.6 },
					ratio = 1.5,
					index = 4,
					hiss = 0.8,
					from = 4000,
					thump = { 140, 33, 0.3, 1.5 },
					weight = 1.2,
					top = 4200,
					room = { 0.8, 0.45 },
					drive = 3,
				})
				-- What burns on under it, and goes out.
				local shape = Kit.glide({ 0, 0.02 }, { 0.25, 1 }, { 3.6, 0.6 }, { 4.3, 0.08 }, { 5, 0.001 })
				local sink = Kit.glide({ 0, 73.4 }, { 3.7, 73.4 }, { 4.8, 36 })
				local burn = kit:mix(
					{ kit:low(kit:tone(sink, "saw"), 700, 0.9), 0.5 },
					{ kit:low(kit:tone(Kit.times(sink, 1.504), "saw", 0.3), 600, 0.9), 0.3 },
					{ kit:full(kit:low(kit:noise(), 260, 0.8)), 0.6 },
					{ kit:full(kit:band(kit:noise(), 1700, 0.8)), 0.25 }
				)
				return kit:add(strike, kit:shaped(kit:driven(burn, 1.8), shape), 0.42)
			end,
		},
		shootCorvus = {
			use = "The corvus's beam, the greatest that a walker has, every six seconds",
			volume = 1,
			over = 4,
			make = function(kit)
				local strike = Parts.laser(kit, {
					tone = { 900, 73.4, 0.7, 1.7 },
					ratio = 1.41,
					index = 4.5,
					hiss = 0.8,
					from = 4500,
					thump = { 135, 32, 0.32, 1.6 },
					weight = 1.2,
					top = 4400,
					room = { 0.9, 0.5 },
					drive = 3.2,
				})
				local shape = Kit.glide({ 0, 0.03 }, { 0.12, 1 }, { 1.2, 0.5 }, { 2.9, 0.001 })
				local glow = kit:mix(
					{ kit:fm(Kit.glide({ 0, 293.7 }, { 2.5, 146.8 }), 1.5, 1.2), 0.4 },
					{ kit:fm(Kit.glide({ 0, 440 }, { 2.5, 220 }), 1.002, 0.8), 0.25 }
				)
				return kit:add(strike, kit:shaped(glow, shape), 0.3)
			end,
		},
		chargeLancer = {
			use = "A lancer gathers its charge, two thirds of a second before its bolt",
			volume = 1,
			over = -3,
			make = function(kit)
				return Parts.charge(kit, { from = 196, to = 880, peak = 0.6, index = 1.6, air = 0.4 })
			end,
		},
		chargeVela = {
			use = "A vela gathers its beam",
			volume = 1,
			over = -1.5,
			make = function(kit)
				return Parts.charge(kit, { from = 110, to = 587, peak = 0.64, index = 2, air = 0.45, top = 3400 })
			end,
		},
		chargeCorvus = {
			use = "A corvus gathers its beam, for a second and a third: time to run",
			volume = 1,
			over = 0,
			make = function(kit)
				return Parts.charge(kit, { from = 73.4, to = 698, peak = 1.32, index = 2.6, air = 0.5, top = 3600 })
			end,
		},
	},
}

return family
