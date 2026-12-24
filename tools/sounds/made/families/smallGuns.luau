--!strict
-- Rodustry: original file (GPL-3.0).
-- Small guns: heard hundreds of times a minute, by the dozen. Short, soft and dull, each with a voice of its own.
local Family = require("../Family")
local Kit = require("../Kit")
local Parts = require("../Parts")

local family: Family.Family = {
	title = "Small guns",
	loudness = -33,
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
		shootSap = {
			use = "Spirocts and arkyids, which drain what they hit, six times a second from each",
			volume = 1,
			over = -1.5,
			make = function(kit)
				local gun = Parts.gun(kit, {
					burst = { 1500, 380, 0.06, 0.13 },
					thump = { 270, 120, 0.05, 0.12 },
					weight = 0.6,
					drive = 1.6,
					top = 2600,
				})
				-- A wet pull, after which it lets go.
				local pull = kit:band(kit:noise(), Kit.glide({ 0, 480 }, { 0.09, 1250 }, { 0.2, 420 }), 2.4)
				return kit:add(gun, kit:full(kit:shaped(pull, Kit.hit(0.02, 0.24))), 0.45)
			end,
		},
		shootAtrax = {
			use = "The atrax, which spits slag over walls, seven times a second",
			doubt = "whether it spits, or bubbles like water in a pipe",
			volume = 1,
			over = -2,
			make = function(kit)
				-- A mouthful that leaves: air, then drops.
				local spit = kit:shaped(
					kit:band(kit:noise(), Kit.glide({ 0, 380 }, { 0.05, 1000 }, { 0.3, 300 }), 1.1),
					Kit.hit(0.012, 0.32)
				)
				local drops = kit:silence()
				for i = 1, 7 do
					local at = kit:random(0.02, 0.28)
					local tone = kit:random(260, 620)
					local drop = kit:tone(Kit.glide({ at, tone }, { at + 0.03, tone * 1.7 }))
					kit:add(drops, kit:shaped(drop, Kit.hit(0.003, 0.05, at)), 0.5 / math.sqrt(i))
				end
				local out = kit:mix(
					{ kit:full(spit), 0.7 },
					{ drops, 0.35 },
					{ Parts.thump(kit, 210, 110, 0.05, 0.12), 0.45 }
				)
				return kit:room(kit:low(kit:driven(out, 1.5), 2600, 0.6), 0.2, 0.3)
			end,
		},
		shootSegment = {
			use = "The segment, which shoots bullets out of the air, a few a second",
			volume = 1,
			over = -2,
			make = function(kit)
				local gun = Parts.gun(kit, {
					burst = { 3400, 900, 0.03, 0.08 },
					thump = { 380, 170, 0.03, 0.09 },
					weight = 0.5,
					drive = 1.8,
					top = 4200,
				})
				local spark = kit:tone(Kit.glide({ 0, 1500 }, { 0.06, 620 }), "triangle")
				return kit:add(gun, kit:shaped(spark, Kit.hit(0.001, 0.12)), 0.3)
			end,
		},
	},
}

return family
