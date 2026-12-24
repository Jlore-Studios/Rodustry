--!strict
-- Rodustry: original file (GPL-3.0).
-- Small guns: heard hundreds of times a minute, by the dozen. Short, soft and dull, each with a voice of its own.
local Family = require("../Family")
local Kit = require("../Kit")
local Parts = require("../Parts")

local family: Family.Family = {
	title = "Small guns",
	loudness = -30,
	within = 3.5,
	sounds = {
		shootDuo = {
			use = "The duo, the first turret of every base, three times a second from each; the mortar boat's gun",
			volume = 1,
			over = -0.5,
			make = function(kit)
				return Parts.gun(kit, {
					burst = { 2300, 420, 0.05, 0.13 },
					thump = { 230, 88, 0.045, 0.14 },
					weight = 0.85,
					barrel = { of = "bar", tone = 410, rings = 0.07, dull = 0.5 },
					ringing = 0.22,
					bolt = { 0.055, 1650, 0.05 },
					drive = 1.8,
					top = 3400,
				})
			end,
		},
		shoot = {
			use = "A unit's gun that has no sound of its own: daggers, flares, small ships",
			volume = 1,
			over = -1,
			make = function(kit)
				return Parts.gun(kit, {
					burst = { 2900, 620, 0.035, 0.1 },
					thump = { 290, 125, 0.035, 0.1 },
					weight = 0.65,
					bolt = { 0.042, 2100, 0.04 },
					drive = 1.8,
					top = 3800,
				})
			end,
		},
		shootAlpha = {
			use = "The player's own small ship, while they shoot or it helps to",
			volume = 1,
			over = -2,
			make = function(kit)
				local gun = Parts.gun(kit, {
					burst = { 2000, 500, 0.04, 0.09 },
					thump = { 340, 150, 0.04, 0.11 },
					weight = 0.8,
					drive = 1.5,
					top = 3000,
				})
				-- A small chirp, by which one knows one's own.
				local chirp = kit:tone(Kit.glide({ 0, 1150 }, { 0.05, 430 }), "triangle")
				return kit:add(gun, kit:shaped(chirp, Kit.hit(0.002, 0.075)), 0.22)
			end,
		},
		shootSalvo = {
			use = "The salvo: four shots in quick turn, twice a second",
			volume = 1,
			make = function(kit)
				return Parts.gun(kit, {
					burst = { 3000, 360, 0.06, 0.16 },
					thump = { 205, 72, 0.05, 0.19 },
					weight = 0.95,
					barrel = { of = "bar", tone = 290, rings = 0.09, dull = 0.55 },
					ringing = 0.25,
					bolt = { 0.07, 1350, 0.05 },
					drive = 2.4,
					top = 3700,
				})
			end,
		},
		shootScatter = {
			use = "The scatter, which fills the air with scrap against aircraft, three times a second",
			volume = 1,
			make = function(kit)
				local gun = Parts.gun(kit, {
					burst = { 1900, 500, 0.08, 0.2 },
					thump = { 185, 82, 0.07, 0.2 },
					weight = 0.9,
					barrel = { of = "box", tone = 335, rings = 0.12, dull = 0.6 },
					ringing = 0.4,
					drive = 2,
					top = 3300,
					room = { 0.25, 0.4 },
				})
				-- The scrap that leaves with it.
				local scrap = kit:ring(
					kit:shaped(kit:specks(500), Kit.hit(0.01, 0.22, 0.01)),
					kit:body("plate", 1250, 0.03, 0.75)
				)
				return kit:add(gun, kit:low(scrap, 3200), 0.16)
			end,
		},
	},
}

return family
