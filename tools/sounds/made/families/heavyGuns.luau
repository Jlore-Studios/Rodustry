--!strict
-- Rodustry: original file (GPL-3.0).
-- Heavy guns: a thump that one feels, a charge that takes its time, and a yard that answers. Never mistaken for a small one.
local Family = require("../Family")
local Kit = require("../Kit")
local Parts = require("../Parts")

local family: Family.Family = {
	title = "Heavy guns",
	loudness = -26.5,
	within = 3,
	sounds = {
		shootArtillerySmall = {
			use = "The hail and the mortar boat: a small shell, thrown high",
			volume = 1,
			over = -2,
			make = function(kit)
				return Parts.gun(kit, {
					burst = { 1300, 210, 0.12, 0.3 },
					thump = { 150, 52, 0.12, 0.42 },
					weight = 1.25,
					barrel = { of = "box", tone = 172, rings = 0.2, dull = 0.5 },
					ringing = 0.4,
					bolt = { 0.24, 820, 0.05 },
					tail = 1.2,
					drive = 2.2,
					top = 2600,
					room = { 0.4, 0.4 },
				})
			end,
		},
		shootArtillery = {
			use = "Fortresses and brydes: a heavy shell each second",
			volume = 1,
			over = -0.5,
			make = function(kit)
				return Parts.gun(kit, {
					burst = { 1500, 170, 0.15, 0.4 },
					thump = { 135, 45, 0.14, 0.55 },
					weight = 1.3,
					barrel = { of = "box", tone = 138, rings = 0.26, dull = 0.5 },
					ringing = 0.4,
					bolt = { 0.3, 700, 0.05 },
					tail = 1.3,
					drive = 2.6,
					top = 2700,
					room = { 0.45, 0.4 },
				})
			end,
		},
		shootRipple = {
			use = "The ripple: four shells at once, every two seconds",
			volume = 1,
			over = 1,
			make = function(kit)
				local gun = Parts.gun(kit, {
					burst = { 1700, 150, 0.2, 0.55 },
					thump = { 128, 40, 0.18, 0.75 },
					weight = 1.3,
					barrel = { of = "box", tone = 118, rings = 0.35, dull = 0.55 },
					ringing = 0.4,
					tail = 2.1,
					drive = 3,
					top = 2900,
					room = { 0.6, 0.45 },
				})
				-- The other three barrels, a breath behind the first.
				local rest = kit:silence()
				for i = 1, 3 do
					kit:add(rest, Parts.burst(kit, 1500, 180, 0.12, 0.32, i * 0.027), 0.4)
					kit:add(rest, Parts.thump(kit, 120 + i * 9, 46, 0.12, 0.4, i * 0.027), 0.35)
				end
				return kit:add(gun, kit:room(kit:low(rest, 2600), 0.5, 0.4), 0.8)
			end,
		},
		shootArtillerySap = {
			use = "The arkyid's shell, which drains where it lands",
			volume = 1,
			over = -0.5,
			make = function(kit)
				local gun = Parts.gun(kit, {
					burst = { 1200, 190, 0.14, 0.36 },
					thump = { 140, 48, 0.13, 0.5 },
					weight = 1.2,
					barrel = { of = "box", tone = 150, rings = 0.24, dull = 0.5 },
					ringing = 0.35,
					tail = 1.3,
					drive = 2.4,
					top = 2400,
					room = { 0.45, 0.4 },
				})
				local pull = kit:band(kit:noise(), Kit.glide({ 0, 300 }, { 0.2, 900 }, { 0.5, 260 }), 2)
				return kit:add(gun, kit:full(kit:shaped(pull, Kit.hit(0.05, 0.55))), 0.3)
			end,
		},
		shootArtillerySapBig = {
			use = "The toxopid's great shell, every three and a half seconds",
			volume = 1,
			over = 2,
			make = function(kit)
				local gun = Parts.gun(kit, {
					burst = { 1400, 130, 0.24, 0.7 },
					thump = { 118, 34, 0.24, 1.05 },
					weight = 1.4,
					barrel = { of = "box", tone = 104, rings = 0.45, dull = 0.55 },
					ringing = 0.4,
					tail = 2.4,
					drive = 3.2,
					top = 2500,
					room = { 0.75, 0.45 },
				})
				local pull = kit:band(kit:noise(), Kit.glide({ 0, 260 }, { 0.35, 760 }, { 1, 200 }), 2)
				return kit:add(gun, kit:full(kit:shaped(pull, Kit.hit(0.09, 1.1))), 0.3)
			end,
		},
		shootToxopidShotgun = {
			use = "The toxopid's two shotguns, twice a second",
			volume = 0.8,
			over = -0.5,
			make = function(kit)
				return Parts.gun(kit, {
					burst = { 2100, 200, 0.16, 0.45 },
					thump = { 140, 44, 0.13, 0.52 },
					weight = 1.2,
					barrel = { of = "plate", tone = 170, rings = 0.25, dull = 0.65 },
					ringing = 0.35,
					tail = 1.1,
					drive = 3.4,
					top = 3000,
					room = { 0.45, 0.4 },
				})
			end,
		},
		shootScepter = {
			use = "The scepter's great gun, whose bullets throw lightning, more than once a second",
			volume = 0.95,
			over = 0,
			make = function(kit)
				local gun = Parts.gun(kit, {
					burst = { 2000, 180, 0.17, 0.42 },
					thump = { 140, 42, 0.13, 0.55 },
					weight = 1.25,
					barrel = { of = "bar", tone = 124, rings = 0.3, dull = 0.6 },
					ringing = 0.4,
					tail = 1.1,
					drive = 3,
					top = 3100,
					room = { 0.5, 0.4 },
				})
				local sparks = Parts.crackle(kit, 60, 2200, 0.03)
				return kit:add(gun, kit:full(kit:shaped(sparks, Kit.hit(0.002, 0.4))), 0.16)
			end,
		},
		shootTank = {
			use = "The titan and the vanquish: a long barrel, every second or two",
			volume = 1,
			over = 0.5,
			make = function(kit)
				return Parts.gun(kit, {
					burst = { 1900, 160, 0.16, 0.42 },
					thump = { 132, 40, 0.14, 0.56 },
					weight = 1.35,
					barrel = { of = "bar", tone = 112, rings = 0.32, dull = 0.55 },
					ringing = 0.4,
					bolt = { 0.32, 640, 0.06 },
					tail = 0.99,
					drive = 3.2,
					top = 2900,
					room = { 0.45, 0.4 },
				})
			end,
		},
		shootConquer = {
			use = "The conquer, the greatest of the tanks, every two seconds",
			volume = 1,
			over = 3,
			make = function(kit)
				return Parts.gun(kit, {
					burst = { 2300, 120, 0.28, 0.9 },
					thump = { 120, 31, 0.28, 1.3 },
					weight = 1.45,
					barrel = { of = "bar", tone = 86, rings = 0.6, dull = 0.6 },
					ringing = 0.4,
					bolt = { 0.62, 520, 0.05 },
					tail = 3.2,
					drive = 4,
					top = 3200,
					room = { 0.9, 0.5 },
				})
			end,
		},
		shootBreach = {
			use = "The breach with beryllium: a slug, three times in two seconds",
			volume = 1,
			over = -1.5,
			make = function(kit)
				return Parts.gun(kit, {
					burst = { 1900, 220, 0.13, 0.32 },
					thump = { 150, 48, 0.12, 0.62 },
					weight = 1.15,
					barrel = { of = "bar", tone = 140, rings = 0.26, dull = 0.6 },
					ringing = 0.4,
					bolt = { 0.24, 760, 0.06 },
					tail = 1,
					drive = 2.6,
					top = 3100,
					room = { 0.4, 0.4 },
				})
			end,
		},
		shootBreachCarbide = {
			use = "The breach with carbide and tungsten: a harder one",
			volume = 1,
			over = -0.5,
			make = function(kit)
				return Parts.gun(kit, {
					burst = { 2200, 190, 0.15, 0.38 },
					thump = { 142, 43, 0.12, 0.52 },
					weight = 1.25,
					barrel = { of = "bar", tone = 128, rings = 0.34, dull = 0.65 },
					ringing = 0.45,
					bolt = { 0.27, 700, 0.06 },
					tail = 1.2,
					drive = 3,
					top = 3300,
					room = { 0.45, 0.4 },
				})
			end,
		},
		shootDiffuse = {
			use = "The diffuse: a cloud of splinters, twice a second",
			volume = 1,
			over = 0,
			make = function(kit)
				local gun = Parts.gun(kit, {
					burst = { 1900, 200, 0.2, 0.5 },
					thump = { 138, 44, 0.13, 0.5 },
					weight = 1.1,
					barrel = { of = "plate", tone = 150, rings = 0.25, dull = 0.6 },
					ringing = 0.3,
					tail = 1.6,
					drive = 3,
					top = 3000,
					room = { 0.5, 0.45 },
				})
				local splinters =
					kit:ring(kit:shaped(kit:specks(420), Kit.hit(0.02, 0.45, 0.02)), kit:body("plate", 980, 0.025, 0.7))
				return kit:add(gun, kit:full(kit:low(splinters, 3000)), 0.12)
			end,
		},
		shootMerui = {
			use = "The merui, a small walker, lobs a shell once a second",
			volume = 1,
			over = -3,
			make = function(kit)
				return Parts.gun(kit, {
					burst = { 1400, 230, 0.11, 0.3 },
					thump = { 145, 50, 0.11, 0.44 },
					weight = 1.15,
					barrel = { of = "box", tone = 160, rings = 0.22, dull = 0.5 },
					ringing = 0.35,
					bolt = { 0.22, 760, 0.05 },
					tail = 1.3,
					drive = 2.2,
					top = 2500,
					room = { 0.4, 0.4 },
				})
			end,
		},
		shootCollaris = {
			use = "The collaris, a great walker, throws eight shells every two seconds",
			volume = 1,
			over = 1.5,
			make = function(kit)
				local gun = Parts.gun(kit, {
					burst = { 1500, 140, 0.2, 0.6 },
					thump = { 124, 37, 0.19, 0.85 },
					weight = 1.3,
					barrel = { of = "box", tone = 100, rings = 0.35, dull = 0.55 },
					ringing = 0.35,
					tail = 1.6,
					drive = 3,
					top = 2600,
					room = { 0.65, 0.45 },
				})
				local hum = kit:fm(Kit.glide({ 0, 300 }, { 0.5, 92 }), 1.5, 1.4)
				return kit:add(gun, kit:shaped(hum, Kit.hit(0.004, 0.8)), 0.22)
			end,
		},
		shootForeshadow = {
			use = "The foreshadow: one shot across the map, every three seconds",
			doubt = "whether the falling ring is a rail gun's or a toy's",
			volume = 1,
			over = 3,
			make = function(kit)
				return Parts.rail(kit, {
					ring = { 620, 105, 0.5, 1.25 },
					thump = { 130, 32, 0.22, 1 },
					crack = 0.95,
					fall = 1.1,
					room = { 0.9, 0.5 },
				})
			end,
		},
		shootOmura = {
			use = "The omura, a battleship, whose rail gun fires every two seconds",
			volume = 1,
			over = 2.5,
			make = function(kit)
				return Parts.rail(kit, {
					ring = { 470, 82, 0.4, 1.2 },
					thump = { 122, 34, 0.2, 1 },
					crack = 0.85,
					fall = 1.1,
					room = { 0.85, 0.5 },
				})
			end,
		},
		shootSmite = {
			use = "The smite throws a ring of plasma that hums as it goes, every second and a half",
			volume = 1,
			over = 1,
			make = function(kit)
				local out = kit:mix(
					{ Parts.burst(kit, 2000, 170, 0.16, 0.45), 0.7 },
					{ Parts.thump(kit, 130, 40, 0.15, 0.65), 0.85 },
					{ Parts.burst(kit, 700, 260, 0.2, 0.55), 0.6 },
					{ kit:shaped(kit:fm(Kit.glide({ 0, 420 }, { 0.45, 110 }), 1.5, 2), Kit.hit(0.003, 0.7)), 0.3 }
				)
				return kit:room(kit:low(kit:driven(out, 2.6), 3200, 0.6), 0.65, 0.45)
			end,
		},
		shootPayload = {
			use = "A unit assembler lets its unit go",
			volume = 1,
			over = -1,
			make = function(kit)
				-- Pistons: air, then a weight that lands.
				local air = kit:shaped(
					kit:band(kit:noise(), Kit.glide({ 0, 500 }, { 0.12, 1500 }, { 0.5, 350 }), 0.7),
					Kit.hit(0.03, 0.5)
				)
				local out = kit:mix(
					{ kit:full(air), 0.45 },
					{ Parts.thump(kit, 125, 44, 0.12, 0.5, 0.05), 0.85 },
					{ Parts.burst(kit, 800, 280, 0.15, 0.4, 0.05), 0.55 },
					{ kit:ring(kit:strike(0.05, 0.008), kit:body("box", 128, 0.3, 0.6)), 0.5 }
				)
				return kit:room(kit:low(kit:driven(out, 2), 2600, 0.6), 0.5, 0.4)
			end,
		},
	},
}

return family
