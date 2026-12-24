--!strict
-- Rodustry: original file (GPL-3.0).
-- What the factory does once in a while, and one turns one's head for: mass drivers, burst drills, new units, shockwaves.
local Family = require("../Family")
local Kit = require("../Kit")
local Parts = require("../Parts")

local family: Family.Family = {
	title = "Great machines at work",
	loudness = -27,
	within = 6,
	sounds = {
		massdriver = {
			use = "A mass driver throws its load across the map",
			volume = 0.5,
			over = 1,
			make = function(kit)
				local throw = kit:fm(Kit.glide({ 0, 110 }, { 0.12, 390 }, { 0.6, 520 }), 1.5, 1.6)
				local out = kit:mix(
					{ Parts.burst(kit, 2100, 300, 0.12, 0.3), 0.7 },
					{ Parts.thump(kit, 140, 46, 0.12, 0.42), 0.9 },
					{ Parts.burst(kit, 700, 280, 0.2, 0.4), 0.45 },
					{ kit:shaped(throw, Kit.hit(0.012, 0.45)), 0.22 },
					{ kit:ring(kit:strike(0, 0.004), kit:body("bar", 165, 0.3, 0.6)), 0.4 }
				)
				return kit:room(kit:low(kit:driven(out, 2.2), 3200, 0.6), 0.4, 0.4)
			end,
		},
		massdriverReceive = {
			use = "A mass driver catches a load",
			volume = 0.5,
			over = -1,
			make = function(kit)
				local out = Parts.knock(kit, {
					thump = { 160, 62, 0.07, 0.24 },
					body = { of = "bar", tone = 185, rings = 0.18, dull = 0.7 },
					ringing = 0.65,
					touch = 0.006,
					top = 3000,
				})
				kit:add(out, Parts.burst(kit, 1200, 300, 0.1, 0.22), 0.4)
				return kit:room(kit:driven(out, 1.8), 0.3, 0.35)
			end,
		},
		drillImpact = {
			use = "A burst drill strikes, every few seconds",
			volume = 0.6,
			over = 0,
			make = function(kit)
				local out = Parts.knock(kit, {
					thump = { 130, 40, 0.13, 0.65 },
					body = { of = "stone", tone = 172, rings = 0.25, dull = 0.8 },
					ringing = 0.6,
					touch = 0.01,
					dust = 0.7,
					settle = 0.9,
					top = 3000,
				})
				kit:add(out, Parts.burst(kit, 1500, 220, 0.2, 0.5), 0.5)
				return kit:room(kit:driven(out, 2.4), 0.55, 0.4)
			end,
		},
		shockwaveTower = {
			use = "The shockwave tower clears the air of bullets",
			volume = 1,
			over = 2,
			make = function(kit)
				local ring = kit:band(kit:noise(), Kit.glide({ 0, 1800 }, { 0.5, 260 }), 0.9)
				local out = kit:mix(
					{ Parts.thump(kit, 150, 38, 0.2, 0.9), 0.9 },
					{ Parts.burst(kit, 2400, 240, 0.18, 0.5), 0.6 },
					{ kit:full(kit:shaped(ring, Kit.hit(0.03, 0.9))), 0.5 },
					{ kit:shaped(kit:fm(Kit.glide({ 0, 330 }, { 0.6, 73 }), 1.41, 2.4), Kit.hit(0.004, 0.9)), 0.3 }
				)
				return kit:room(kit:low(kit:driven(out, 2.4), 3600, 0.6), 0.7, 0.45)
			end,
		},
		unitCreate = {
			use = "A unit is done",
			volume = 1,
			over = -1,
			make = function(kit)
				-- Its lock opens, and two notes say that it is there.
				local function note(tone: number, at: number): Kit.Signal
					return kit:shaped(kit:fm(tone, 2, Kit.hit(0.003, 0.35, at)), Kit.hit(0.008, 0.45, at))
				end
				local air = kit:band(kit:noise(), Kit.glide({ 0, 1300 }, { 0.3, 500 }), 0.8)
				local out = kit:mix(
					{ kit:ring(kit:strike(0, 0.005), kit:body("plate", 247, 0.12, 0.7)), 0.5 },
					{ Parts.thump(kit, 150, 73, 0.07, 0.22), 0.6 },
					{ kit:full(kit:shaped(air, Kit.hit(0.015, 0.3))), 0.3 },
					{ note(Parts.NOTE.D4, 0.05), 0.2 },
					{ note(Parts.NOTE.A4, 0.16), 0.2 }
				)
				return kit:room(kit:low(out, 3300, 0.6), 0.4, 0.4)
			end,
		},
		unitCreateBig = {
			use = "A great unit is done",
			volume = 1,
			over = 2,
			make = function(kit)
				local function note(tone: number, at: number, long: number): Kit.Signal
					return kit:shaped(kit:fm(tone, 2, Kit.hit(0.003, long * 0.8, at)), Kit.hit(0.012, long, at))
				end
				local air = kit:band(kit:noise(), Kit.glide({ 0, 1500 }, { 0.8, 380 }), 0.7)
				local out = kit:mix(
					{ kit:ring(kit:strike(0, 0.01), kit:body("plate", 124, 0.35, 0.75)), 0.5 },
					{ Parts.thump(kit, 120, 41, 0.14, 0.6), 0.8 },
					{ kit:full(kit:shaped(air, Kit.hit(0.05, 0.9))), 0.35 },
					{ note(Parts.NOTE.D3, 0.1, 1.3), 0.24 },
					{ note(Parts.NOTE.A3, 0.24, 1.2), 0.2 },
					{ note(Parts.NOTE.F4, 0.38, 1.1), 0.16 }
				)
				return kit:room(kit:low(kit:driven(out, 1.6), 3300, 0.6), 0.7, 0.45)
			end,
		},
	},
}

return family
