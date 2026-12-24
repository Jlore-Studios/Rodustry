--!strict
-- Rodustry: original file (GPL-3.0).
-- Machines, belts and drills, for as long as they run: loops that nobody is to notice, until they stop.
local Family = require("../Family")
local Kit = require("../Kit")
local Parts = require("../Parts")

local NOTE = Parts.NOTE

local family: Family.Family = {
	title = "Machines",
	loudness = -41,
	within = 7,
	loop = true,
	sounds = {
		loopConveyor = {
			use = "Belts that carry something, a hundred on a screen, together",
			volume = 0.15,
			over = -2,
			make = function(kit)
				-- Rubber on rollers: a soft rush, and a patter in it that keeps no time.
				local slow = kit:life(1, 5)
				local rush = kit:band(kit:noise(), Kit.waver(420, 0.25, slow), 0.6)
				local belt = kit:low(kit:noise(), 170, 0.8)
				local patter = kit:ring(
					kit:low(kit:specks(26), 1400),
					{ { 310, 1, 0.05 }, { 470, 0.7, 0.04 }, { 690, 0.4, 0.03 }, { 1120, 0.2, 0.02 } }
				)
				return kit:low(
					kit:mix(
						{ rush, 0.9 },
						{ belt, 1.1 },
						{ kit:full(patter), 0.55 },
						{ Parts.hum(kit, NOTE.A2, { 0.05, 0.04, 0.02 }, 0.5), 0.5 }
					),
					1900,
					0.6
				)
			end,
		},
		loopDrill = {
			use = "Drills, a dozen on a screen together, and cliff crushers",
			volume = 0.2,
			make = function(kit)
				-- A bit that turns in stone, with a motor over it. The stone gives way when it likes.
				local motor = Parts.hum(kit, NOTE.D2, { 0.8, 0.5, 0.45, 0.25, 0.2, 0.1, 0.08 }, 0.25)
				local bite = kit:life(3, 14)
				local turning = kit:turns(9.2)
				local stone = kit:shaped(
					kit:band(kit:noise(), Kit.waver(360, 0.3, kit:life(2, 7)), 0.7),
					function(seconds: number): number
						return 0.62 + 0.2 * bite(seconds) + 0.13 * turning(seconds + 0.012 * bite(seconds))
					end
				)
				local grit = kit:ring(
					kit:shaped(kit:specks(170), function(seconds: number): number
						return 0.6 + 0.4 * bite(seconds)
					end),
					kit:body("stone", 640, 0.022, 0.75)
				)
				return kit:low(
					kit:driven(kit:mix({ motor, 0.22 }, { stone, 1.15 }, { kit:full(grit), 0.35 }), 1.5),
					2200,
					0.6
				)
			end,
		},
		loopSmelter = {
			use = "Smelters, kilns and what else burns inside, some of them together",
			volume = 0.2,
			make = function(kit)
				-- A furnace behind a door.
				local breath = kit:life(1, 6)
				local roar = kit:shaped(
					kit:low(kit:noise(), Kit.waver(260, 0.35, breath), 0.9),
					function(seconds: number): number
						return 0.8 + 0.2 * breath(seconds)
					end
				)
				local draught = kit:band(kit:noise(), Kit.waver(720, 0.3, kit:life(2, 8)), 0.8)
				local sparks = kit:ring(kit:specks(14), { { 900, 1, 0.012 }, { 1450, 0.6, 0.01 }, { 520, 0.8, 0.02 } })
				local hum = Parts.hum(kit, NOTE.D2, { 0.5, 0.4, 0.15, 0.12, 0, 0.04 }, 0.3)
				return kit:low(
					kit:mix({ roar, 1.5 }, { draught, 0.22 }, { kit:full(sparks), 0.2 }, { hum, 0.16 }),
					2000,
					0.6
				)
			end,
		},
		loopBuild = {
			use = "A block being built or taken down, by the player or a unit",
			doubt = "whether its two tones are a pleasant thread or a whine",
			volume = 1,
			over = 7,
			make = function(kit)
				-- A bright, soft thread that puts matter in place, ticking.
				local slow, quick = kit:life(1, 4), kit:life(5, 17)
				local thread = kit:mix(
					{ kit:fm(NOTE.D4, 2, Kit.waver(0.7, 0.6, slow)), 0.35 },
					{ kit:fm(NOTE.A4 * 1.003, 1, Kit.waver(0.5, 0.6, quick), 0.4), 0.2 },
					{ kit:fm(NOTE.D4 * 0.996, 2, 0.4, 0.7), 0.25 }
				)
				local shimmer = kit:shaped(
					kit:band(kit:noise(), Kit.waver(1900, 0.35, quick), 1.4),
					function(seconds: number): number
						return 0.6 + 0.2 * quick(seconds)
					end
				)
				local ticks = kit:ring(kit:specks(15), kit:body("plate", 980, 0.035, 0.65))
				return kit:low(
					kit:mix(
						{ thread, 0.2 },
						{ shimmer, 0.8 },
						{ kit:full(ticks), 0.22 },
						{ kit:low(kit:noise(), 240), 0.8 }
					),
					3400,
					0.6
				)
			end,
		},
	},
}

return family
