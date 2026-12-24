--!strict
-- Rodustry: original file (GPL-3.0).
-- Heavy guns: a thump that one feels, a charge that takes its time, and a yard that answers. Never mistaken for a small one.
local Family = require("../Family")
local Parts = require("../Parts")

local family: Family.Family = {
	title = "Heavy guns",
	loudness = -23.5,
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
					drive = 2.2,
					top = 2600,
					room = { 0.4, 0.4 },
				})
			end,
		},
	},
}

return family
