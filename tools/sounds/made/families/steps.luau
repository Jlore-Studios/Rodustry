--!strict
-- Rodustry: original file (GPL-3.0).
-- Steps: a foot on the ground, and what moves it. Dozens walk at once, so they stay below everything that matters.
local Family = require("../Family")
local Kit = require("../Kit")
local Parts = require("../Parts")

local family: Family.Family = {
	title = "Steps",
	loudness = -40,
	within = 5,
	sounds = {
		mechStepSmall = {
			use = "The steps of daggers, maces, novas and other small mechs",
			volume = 0.45,
			make = function(kit)
				local foot = Parts.knock(kit, {
					thump = { 125, 62, 0.05, 0.14 },
					body = { of = "box", tone = 235, rings = 0.06, dull = 0.6 },
					ringing = 0.35,
					touch = 0.012,
					dust = 0.35,
					settle = 0.08,
					top = 1900,
					at = 0.05,
				})
				-- The knee, before it.
				local motor = kit:band(kit:tone(Kit.glide({ 0, 190 }, { 0.12, 330 }), "triangle"), 520, 0.8)
				kit:add(foot, kit:shaped(motor, Kit.line({ 0, 0 }, { 0.03, 1 }, { 0.09, 0.7 }, { 0.15, 0 })), 0.16)
				return kit:room(foot, 0.15, 0.25)
			end,
		},
		mechStep = {
			use = "The steps of scepters and velas",
			volume = 0.35,
			over = 3,
			make = function(kit)
				local foot = Parts.knock(kit, {
					thump = { 98, 44, 0.08, 0.3 },
					body = { of = "box", tone = 168, rings = 0.1, dull = 0.65 },
					ringing = 0.8,
					touch = 0.016,
					dust = 0.8,
					settle = 0.2,
					top = 1800,
					at = 0.08,
				})
				local motor = kit:band(kit:tone(Kit.glide({ 0, 110 }, { 0.2, 210 }), "triangle"), 340, 0.8)
				kit:add(foot, kit:shaped(motor, Kit.line({ 0, 0 }, { 0.04, 1 }, { 0.14, 0.7 }, { 0.23, 0 })), 0.16)
				return kit:room(kit:driven(foot, 1.6), 0.35, 0.3)
			end,
		},
		mechStepHeavy = {
			use = "A reign's steps",
			volume = 0.45,
			over = 5,
			make = function(kit)
				local foot = Parts.knock(kit, {
					thump = { 82, 34, 0.12, 0.42 },
					body = { of = "plate", tone = 118, rings = 0.16, dull = 0.65 },
					ringing = 0.5,
					touch = 0.02,
					dust = 0.6,
					settle = 0.3,
					top = 1700,
					at = 0.1,
				})
				local motor = kit:band(kit:tone(Kit.glide({ 0, 75 }, { 0.24, 150 }), "triangle"), 260, 0.8)
				kit:add(foot, kit:shaped(motor, Kit.line({ 0, 0 }, { 0.04, 1 }, { 0.18, 0.7 }, { 0.28, 0 })), 0.18)
				kit:add(foot, Parts.burst(kit, 900, 200, 0.12, 0.3, 0.1, 0.006), 0.35)
				return kit:room(kit:driven(foot, 2), 0.45, 0.32)
			end,
		},
		walkerStep = {
			use = "A great leg comes down: corvus, arkyid, toxopid, tecta, collaris",
			doubt = "whether a leg of metal comes down, or a pipe",
			volume = 1,
			over = 3,
			make = function(kit)
				local foot = Parts.knock(kit, {
					thump = { 120, 46, 0.07, 0.28 },
					body = { of = "bar", tone = 212, rings = 0.3, dull = 0.55 },
					ringing = 0.5,
					touch = 0.008,
					dust = 0.5,
					settle = 0.22,
					top = 2300,
				})
				-- Its joint takes the weight.
				local joint = kit:band(kit:noise(), Kit.glide({ 0.1, 900 }, { 0.42, 480 }), 1.6)
				local sigh = Kit.line({ 0, 0 }, { 0.09, 0 }, { 0.17, 1 }, { 0.45, 0 })
				kit:add(foot, kit:full(kit:shaped(joint, sigh)), 0.12)
				return kit:room(kit:driven(foot, 1.7), 0.4, 0.32)
			end,
		},
		walkerStepSmall = {
			use = "A small leg: atrax, spiroct, cleroi, anthicus. Eight of them walk at once",
			volume = 0.35,
			over = -1,
			make = function(kit)
				local foot = Parts.knock(kit, {
					thump = { 185, 95, 0.03, 0.09 },
					body = { of = "box", tone = 390, rings = 0.05, dull = 0.55 },
					ringing = 0.45,
					touch = 0.008,
					dust = 0.35,
					settle = 0.07,
					top = 2300,
				})
				return kit:room(foot, 0.12, 0.22)
			end,
		},
		walkerStepTiny = {
			use = "The feet of crawlers and meruis: a patter",
			volume = 0.4,
			over = -3,
			make = function(kit)
				return Parts.knock(kit, {
					thump = { 260, 150, 0.015, 0.045 },
					body = { of = "box", tone = 560, rings = 0.028, dull = 0.5 },
					ringing = 0.45,
					touch = 0.006,
					dust = 0.25,
					settle = 0.035,
					top = 2400,
				})
			end,
		},
		stepMud = {
			use = "Anything small that walks in mud, down to two fifths as high",
			volume = 0.15,
			over = -4,
			make = function(kit)
				local pull = kit:band(kit:noise(), Kit.glide({ 0, 380 }, { 0.06, 240 }, { 0.2, 760 }), 1.3)
				local shape = Kit.line({ 0, 0 }, { 0.015, 1 }, { 0.07, 0.25 }, { 0.15, 0.6 }, { 0.3, 0 })
				local gulp = kit:tone(Kit.glide({ 0.1, 170 }, { 0.2, 430 }))
				return kit:low(
					kit:mix(
						{ Parts.thump(kit, 130, 70, 0.04, 0.1), 0.5 },
						{ kit:full(kit:shaped(pull, shape)), 0.6 },
						{ kit:shaped(gulp, Kit.line({ 0, 0 }, { 0.1, 0 }, { 0.15, 1 }, { 0.21, 0 })), 0.18 }
					),
					2200,
					0.6
				)
			end,
		},
		stepWater = {
			use = "Anything small that walks in water",
			volume = 0.2,
			over = -3,
			make = function(kit)
				local splash = kit:band(kit:noise(), Kit.glide({ 0, 600 }, { 0.05, 1250 }, { 0.4, 520 }), 0.7)
				local drops = kit:shaped(Parts.bubbles(kit, 60, 420, 1500, 0.02, 0.06), Kit.hit(0.05, 0.42, 0.02))
				return kit:low(
					kit:mix(
						{ Parts.thump(kit, 170, 90, 0.04, 0.09), 0.35 },
						{ kit:full(kit:shaped(splash, Kit.hit(0.02, 0.34))), 0.7 },
						{ kit:full(drops), 0.4 }
					),
					3000,
					0.6
				)
			end,
		},
	},
}

return family
