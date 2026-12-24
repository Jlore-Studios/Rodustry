--!strict
-- Rodustry: original file (GPL-3.0).
-- Shields and healing: glass and breath, in the chord that the machines hum. What heals is soft and rises.
local Family = require("../Family")
local Kit = require("../Kit")
local Parts = require("../Parts")

local NOTE = Parts.NOTE

local family: Family.Family = {
	title = "Shields and healing",
	loudness = -33,
	within = 10,
	sounds = {
		blockHeal = {
			use = "A shot that heals reaches a block, or a unit mends one",
			volume = 0.9,
			over = -2,
			make = function(kit)
				local out = kit:mix(
					{ kit:shaped(kit:fm(NOTE.A4, 1, Kit.hit(0.004, 0.2)), Kit.hit(0.016, 0.3)), 0.6 },
					{ kit:shaped(kit:fm(NOTE.D5, 1, Kit.hit(0.004, 0.2, 0.05)), Kit.hit(0.016, 0.38, 0.05)), 0.5 },
					{ kit:shaped(kit:band(kit:noise(), 1800, 0.8), Kit.hit(0.03, 0.2)), 0.12 }
				)
				return kit:room(kit:low(out, 3000, 0.6), 0.4, 0.4)
			end,
		},
		shieldHit = {
			use = "A shot is stopped by a force field, up to four at once",
			volume = 0.12,
			over = -9.5,
			make = function(kit)
				local out = kit:mix(
					{ kit:ring(kit:strike(0, 0.006), kit:body("bell", NOTE.D4, 0.2, 0.6)), 0.7 },
					{ Parts.burst(kit, 1700, 500, 0.05, 0.1), 0.35 },
					{ Parts.thump(kit, 260, 130, 0.04, 0.11), 0.5 }
				)
				return kit:room(kit:low(out, 2800, 0.6), 0.25, 0.4)
			end,
		},
		healWave = {
			use = "A mender mends all around it, every few seconds; units that do the same",
			volume = 0.5,
			over = -2,
			make = function(kit)
				-- Three notes that open.
				local out = kit:silence()
				for i, tone in { NOTE.D4, NOTE.A4, NOTE.F5 } do
					local at = (i - 1) * 0.07
					kit:add(out, kit:shaped(kit:fm(tone, 1, Kit.hit(0.01, 0.5, at)), Kit.hit(0.04, 0.8, at)), 0.5 / i)
				end
				local air = kit:band(kit:noise(), Kit.glide({ 0, 700 }, { 0.3, 1900 }, { 1, 900 }), 0.9)
				kit:add(out, kit:full(kit:shaped(air, Kit.hit(0.12, 0.8))), 0.12)
				return kit:room(kit:low(out, 2900, 0.6), 0.55, 0.45)
			end,
		},
		shieldWave = {
			use = "A unit gives the ones around it a shield",
			volume = 0.7,
			over = 0,
			make = function(kit)
				local out = kit:mix({
					kit:shaped(
						kit:fm(Kit.glide({ 0, NOTE.D3 }, { 0.2, NOTE.D4 }), 1.5, Kit.hit(0.05, 0.6)),
						Kit.hit(0.05, 0.75)
					),
					0.5,
				}, { kit:shaped(kit:fm(NOTE.A4, 2, Kit.hit(0.02, 0.4, 0.12)), Kit.hit(0.03, 0.6, 0.12)), 0.2 }, {
					kit:full(
						kit:shaped(
							kit:band(kit:noise(), Kit.glide({ 0, 400 }, { 0.25, 1500 }), 0.9),
							Kit.hit(0.08, 0.55)
						)
					),
					0.25,
				})
				return kit:room(kit:low(out, 3200, 0.6), 0.45, 0.4)
			end,
		},
		shieldBreak = {
			use = "A force projector's field gives way",
			volume = 1,
			over = 8,
			make = function(kit)
				-- Glass, all of it at once, and its tone that sinks.
				local splinters = kit:silence()
				for _ = 1, 8 do
					local tones = kit:body("bell", kit:random(700, 1900), 0.12, 0.6)
					kit:add(
						splinters,
						kit:ring(kit:shaped(kit:specks(Kit.glide({ 0, 60 }, { 1.2, 2 })), Kit.hit(0.001, 1.5)), tones),
						1
					)
				end
				local out = kit:mix(
					{ kit:full(kit:low(splinters, 4200)), 0.45 },
					{ Parts.burst(kit, 3800, 500, 0.12, 0.35), 0.6 },
					{ Parts.thump(kit, 170, 50, 0.16, 0.6), 0.7 },
					{
						kit:shaped(kit:fm(Kit.glide({ 0, NOTE.D5 }, { 0.9, NOTE.D3 }), 1.5, 1.8), Kit.hit(0.003, 1.2)),
						0.35,
					}
				)
				return kit:room(kit:low(kit:driven(out, 1.8), 4400, 0.6), 0.6, 0.4)
			end,
		},
		shieldBreakSmall = {
			use = "A unit's shield gives way",
			volume = 1,
			over = 4,
			make = function(kit)
				local splinters = kit:silence()
				for _ = 1, 6 do
					local tones = kit:body("bell", kit:random(1000, 2200), 0.09, 0.6)
					kit:add(
						splinters,
						kit:ring(kit:shaped(kit:specks(Kit.glide({ 0, 60 }, { 0.8, 2 })), Kit.hit(0.001, 1)), tones),
						1
					)
				end
				local out = kit:mix(
					{ kit:full(kit:low(splinters, 4200)), 0.42 },
					{ Parts.burst(kit, 3400, 600, 0.09, 0.24), 0.5 },
					{ Parts.thump(kit, 200, 75, 0.11, 0.35), 0.5 },
					{
						kit:shaped(kit:fm(Kit.glide({ 0, NOTE.F5 }, { 0.6, NOTE.F3 }), 1.5, 1.4), Kit.hit(0.003, 0.8)),
						0.3,
					}
				)
				return kit:room(kit:low(kit:driven(out, 1.6), 4200, 0.6), 0.45, 0.4)
			end,
		},
	},
}

return family
