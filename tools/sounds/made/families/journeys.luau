--!strict
-- Rodustry: original file (GPL-3.0).
-- Between sectors: cores that land and leave, launch pads, the interplanetary accelerator. Heard once in a long while, and close.
local Family = require("../Family")
local Kit = require("../Kit")
local Parts = require("../Parts")

local family: Family.Family = {
	title = "Launching and landing",
	loudness = -23,
	within = 5,
	sounds = {
		coreLand = {
			use = "The core comes down at the start of a sector: its engines for two and two thirds seconds, then the ground",
			doubt = "whether the engines hold for as long as the core falls, and the ground comes with it",
			volume = 1,
			over = 0,
			make = function(kit)
				-- Its engines.
				local flutter = kit:low(kit:noise(), 13, 0.7)
				local fire = kit:mix(
					{ kit:full(kit:low(kit:noise(), Kit.glide({ 0, 220 }, { 2.5, 520 }, { 3, 160 }), 0.8)), 0.8 },
					{ kit:full(kit:band(kit:noise(), Kit.glide({ 0, 380 }, { 2.4, 1100 }, { 3.2, 300 }), 0.6)), 0.45 }
				)
				for i = 1, kit.n do
					fire[i] *= 1 + Kit.soft(flutter[i] * 22) * 0.3
				end
				local shape = Kit.glide({ 0, 0.02 }, { 1.9, 0.75 }, { 2.55, 1 }, { 2.75, 0.3 }, { 4.4, 0.001 })
				local ground = Parts.knock(kit, {
					thump = { 100, 32, 0.25, 1.4 },
					body = { of = "plate", tone = 98, rings = 1, dull = 0.75 },
					ringing = 0.4,
					touch = 0.02,
					dust = 0.6,
					settle = 1.9,
					top = 2800,
					at = 2.667,
				})
				-- Its legs lock, one after the other.
				for i, at in { 3.5, 3.72, 3.95 } do
					kit:add(ground, kit:ring(kit:strike(at, 0.005), kit:body("plate", 240 + 30 * i, 0.16, 0.7)), 0.2)
				end
				local out = kit:mix({ kit:shaped(kit:driven(fire, 1.6), shape), 0.6 }, { ground, 1.2 })
				return kit:room(kit:low(kit:driven(out, 1.8), 3600, 0.6), 0.85, 0.4)
			end,
		},
		coreLaunch = {
			use = "The core leaves for another sector",
			volume = 1,
			over = 0,
			make = function(kit)
				-- Its engines.
				local flutter = kit:low(kit:noise(), 13, 0.7)
				local fire = kit:mix(
					{ kit:full(kit:low(kit:noise(), Kit.glide({ 0, 180 }, { 0.5, 620 }, { 4, 150 }), 0.8)), 0.8 },
					{ kit:full(kit:band(kit:noise(), Kit.glide({ 0, 500 }, { 0.7, 1300 }, { 4, 260 }), 0.6)), 0.5 }
				)
				for i = 1, kit.n do
					fire[i] *= 1 + Kit.soft(flutter[i] * 22) * 0.3
				end
				local shape = Kit.glide({ 0, 0.1 }, { 0.35, 1 }, { 1.6, 0.6 }, { 4, 0.001 })
				local out = kit:mix(
					{ kit:shaped(kit:driven(fire, 1.8), shape), 0.75 },
					{ Parts.blast(kit, { size = 0.7, fall = 1.8, crack = 0.4, debris = 0 }), 0.5 }
				)
				return kit:room(kit:low(kit:driven(out, 1.8), 3600, 0.6), 0.85, 0.4)
			end,
		},
		padLaunch = {
			use = "A launch pad sends its container off",
			volume = 1,
			over = -2,
			make = function(kit)
				-- Its engines.
				local flutter = kit:low(kit:noise(), 13, 0.7)
				local fire = kit:mix(
					{ kit:full(kit:low(kit:noise(), Kit.glide({ 0, 240 }, { 0.4, 700 }, { 3.7, 190 }), 0.8)), 0.8 },
					{ kit:full(kit:band(kit:noise(), Kit.glide({ 0, 600 }, { 0.6, 1500 }, { 3.7, 320 }), 0.6)), 0.55 }
				)
				for i = 1, kit.n do
					fire[i] *= 1 + Kit.soft(flutter[i] * 22) * 0.3
				end
				local shape = Kit.glide({ 0, 0.1 }, { 0.3, 1 }, { 1.3, 0.5 }, { 3.6, 0.001 })
				local out = kit:mix(
					{ kit:shaped(kit:driven(fire, 1.6), shape), 0.75 },
					{ kit:ring(kit:strike(0, 0.01), kit:body("plate", 164, 0.3, 0.75)), 0.4 },
					{ Parts.thump(kit, 130, 45, 0.15, 0.6), 0.6 }
				)
				return kit:room(kit:low(out, 3600, 0.6), 0.65, 0.4)
			end,
		},
		padLand = {
			use = "A container comes down on a landing pad: two and a half seconds, then the pad",
			volume = 0.75,
			over = -2,
			make = function(kit)
				-- Its engines.
				local flutter = kit:low(kit:noise(), 13, 0.7)
				local fire = kit:mix(
					{ kit:full(kit:low(kit:noise(), Kit.glide({ 0, 260 }, { 2.3, 600 }, { 2.8, 200 }), 0.8)), 0.8 },
					{ kit:full(kit:band(kit:noise(), Kit.glide({ 0, 500 }, { 2.3, 1300 }, { 3, 400 }), 0.6)), 0.5 }
				)
				for i = 1, kit.n do
					fire[i] *= 1 + Kit.soft(flutter[i] * 22) * 0.3
				end
				local shape = Kit.glide({ 0, 0.02 }, { 1.8, 0.7 }, { 2.4, 1 }, { 2.55, 0.2 }, { 3.6, 0.001 })
				local pad = Parts.knock(kit, {
					thump = { 125, 44, 0.15, 0.7 },
					body = { of = "plate", tone = 147, rings = 0.55, dull = 0.75 },
					ringing = 0.5,
					touch = 0.012,
					dust = 0.3,
					settle = 0.8,
					top = 3000,
					at = 2.5,
				})
				-- Air is let out of it.
				local air = kit:band(kit:noise(), Kit.glide({ 2.8, 1600 }, { 4.2, 700 }), 0.8)
				local out = kit:mix(
					{ kit:shaped(kit:driven(fire, 1.6), shape), 0.6 },
					{ pad, 1 },
					{ kit:full(kit:shaped(air, Kit.line({ 2.85, 0 }, { 3, 1 }, { 3.5, 0.5 }, { 4.5, 0 }))), 0.12 }
				)
				return kit:room(kit:low(out, 3600, 0.6), 0.6, 0.4)
			end,
		},
		acceleratorConstruct = {
			use = "The accelerator closes round the core that it will send to another planet",
			volume = 1,
			over = -3,
			make = function(kit)
				local out = kit:silence()
				-- Four clamps, each a little lower.
				for i, at in { 0, 0.21, 0.44, 0.7 } do
					kit:add(
						out,
						Parts.knock(kit, {
							thump = { 150 - i * 9, 60 - i * 4, 0.08, 0.35 },
							body = { of = "plate", tone = 220 - i * 22, rings = 0.3, dull = 0.75 },
							ringing = 0.6,
							touch = 0.007,
							top = 3200,
							at = at,
						}),
						0.6 + i * 0.1
					)
				end
				local motor = kit:low(kit:tone(Kit.glide({ 0, 73 }, { 0.8, 147 }), "saw"), 700, 0.9)
				kit:add(out, kit:shaped(motor, Kit.line({ 0, 0 }, { 0.1, 1 }, { 0.65, 0.8 }, { 0.8, 0 })), 0.14)
				return kit:room(kit:driven(out, 1.6), 0.6, 0.4)
			end,
		},
		acceleratorCharge = {
			use = "The accelerator charges for three and two thirds seconds",
			doubt = "whether it climbs like a machine, or like a siren",
			volume = 1,
			over = -1,
			make = function(kit)
				return Parts.charge(kit, {
					from = Parts.NOTE.D1,
					to = Parts.NOTE.A4,
					peak = 3.65,
					index = 3,
					air = 0.6,
					top = 4200,
				})
			end,
		},
		acceleratorLaunch = {
			use = "The accelerator throws the core off the planet",
			volume = 1,
			over = 3,
			make = function(kit)
				local rail = Parts.rail(kit, {
					ring = { 700, 73.4, 1.2, 3.4 },
					thump = { 120, 28, 0.35, 2 },
					crack = 0.9,
					fall = 2.8,
					room = { 1, 0.5 },
				})
				return kit:add(rail, Parts.blast(kit, { size = 0.9, fall = 3.6, crack = 0.6, debris = 0.3 }), 0.55)
			end,
		},
		acceleratorLightning1 = {
			use = "Lightning jumps from the accelerator as it charges (one of three, by chance)",
			volume = 0.85,
			over = -4,
			make = function(kit)
				local needles = Parts.crackle(kit, 70, Kit.glide({ 0, 3000 }, { 0.6, 1200 }), 0.045)
				local out = kit:mix(
					{ kit:full(kit:shaped(needles, Kit.hit(0.001, 0.65))), 0.7 },
					{ Parts.burst(kit, 4200, 420, 0.06, 0.2), 0.6 },
					{ Parts.thump(kit, 150, 56, 0.09, 0.3), 0.6 }
				)
				return kit:room(kit:low(kit:driven(out, 2.4), 4600, 0.6), 0.5, 0.4)
			end,
		},
		acceleratorLightning2 = {
			use = "Another of the three",
			volume = 0.85,
			over = -4,
			make = function(kit)
				local needles = Parts.crackle(kit, 95, Kit.glide({ 0, 3400 }, { 0.3, 1700 }), 0.025)
				local out = kit:mix(
					{ kit:full(kit:shaped(needles, Kit.hit(0.001, 0.33))), 0.7 },
					{ Parts.burst(kit, 4800, 700, 0.04, 0.12), 0.6 },
					{ Parts.thump(kit, 180, 80, 0.06, 0.16), 0.5 }
				)
				return kit:room(kit:low(kit:driven(out, 2.4), 4800, 0.6), 0.25, 0.35)
			end,
		},
	},
}

return family
