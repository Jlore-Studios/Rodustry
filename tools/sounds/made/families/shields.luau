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
	},
}

return family
