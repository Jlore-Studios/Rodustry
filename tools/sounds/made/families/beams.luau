--!strict
-- Rodustry: original file (GPL-3.0).
-- Beams: what burns or pulls for as long as it is held, each a loop. A chord of low saws that lean on each other, with a hiss.
local Family = require("../Family")
local Kit = require("../Kit")
local Parts = require("../Parts")

local family: Family.Family = {
	title = "Beams",
	loudness = -31,
	within = 6,
	loop = true,
	sounds = {
		beamMeltdown = {
			use = "The meltdown's beam, for nearly four seconds",
			doubt = "whether it is mighty for four seconds, or tires",
			volume = 2,
			over = 5,
			make = function(kit)
				return Parts.beam(kit, {
					tone = Parts.NOTE.D2,
					over = { { 1, 0.7 }, { 1.5, 0.4 }, { 2, 0.35 }, { 3, 0.15 } },
					open = 900,
					moves = 0.35,
					hiss = 2300,
					hissing = 0.3,
					burn = 210,
					burning = 0.75,
					drive = 2.4,
				})
			end,
		},
		beamPlasma = {
			use = "The vela's beam",
			volume = 1,
			over = 3,
			make = function(kit)
				return Parts.beam(kit, {
					tone = Parts.NOTE.D2 * 1.5,
					over = { { 1, 0.6 }, { 1.5, 0.35 }, { 2, 0.3 }, { 4, 0.12 } },
					open = 1000,
					moves = 0.4,
					hiss = 2500,
					hissing = 0.28,
					burn = 240,
					burning = 0.55,
					drive = 2,
				})
			end,
		},
		beamPlasmaSmall = {
			use = "The navanax's beams",
			volume = 1,
			over = 1,
			make = function(kit)
				return Parts.beam(kit, {
					tone = Parts.NOTE.D3,
					over = { { 1, 0.5 }, { 1.5, 0.3 }, { 2, 0.25 } },
					open = 1100,
					moves = 0.4,
					hiss = 2700,
					hissing = 0.3,
					burn = 300,
					burning = 0.4,
				})
			end,
		},
		beamLustre = {
			use = "The lustre's beam, which turns slowly round its turret and never stops",
			volume = 1,
			over = 0,
			make = function(kit)
				return Parts.beam(kit, {
					tone = Parts.NOTE.A2,
					over = { { 1, 0.5 }, { 2, 0.3 }, { 2.997, 0.15 } },
					open = 760,
					moves = 0.45,
					hiss = 1900,
					hissing = 0.3,
					burn = 230,
					burning = 0.45,
					top = 3600,
				})
			end,
		},
		beamParallax = {
			use = "The parallax pulls an aircraft in",
			volume = 0.9,
			over = -1,
			make = function(kit)
				-- It wavers as it pulls, and has no hiss.
				local wave, slow = kit:turns(5.5), kit:life(1, 4)
				local pull = function(seconds: number): number
					return Parts.NOTE.D3 * Kit.exp2(0.03 * wave(seconds) + 0.03 * slow(seconds))
				end
				local out = kit:mix(
					{ kit:fm(pull, 2, Kit.waver(1.3, 0.5, slow)), 0.5 },
					{ kit:fm(Kit.times(pull, 1.503), 1, 0.8, 0.3), 0.25 },
					{ kit:fm(Kit.times(pull, 0.5), 2, 1.2, 0.6), 0.4 },
					{ kit:full(kit:band(kit:noise(), 700, 0.7)), 0.25 }
				)
				return kit:low(kit:driven(out, 1.5), 2600, 0.6)
			end,
		},
		beamHeal = {
			use = "Repair points and turrets, and units with repair beams, while they mend",
			volume = 1,
			over = -5,
			make = function(kit)
				-- A soft chord that breathes.
				local out = kit:silence()
				for _, note in { Parts.NOTE.D4, Parts.NOTE.A4, Parts.NOTE.D5, Parts.NOTE.F4 } do
					local slow = kit:life(1, 4)
					local tone = kit:fm(note * kit:random(0.997, 1.003), 1, 0.5, kit:random(0, 1))
					kit:add(
						out,
						kit:shaped(tone, function(seconds: number): number
							return 0.6 + 0.4 * slow(seconds)
						end),
						0.3 * Parts.NOTE.D4 / note
					)
				end
				local air = kit:band(kit:noise(), Kit.waver(1500, 0.3, kit:life(2, 6)), 0.9)
				return kit:low(
					kit:mix({ out, 0.6 }, { kit:full(air), 0.22 }, { kit:full(kit:low(kit:noise(), 260)), 0.25 }),
					2800,
					0.6
				)
			end,
		},
	},
}

return family
