--!strict
-- Rodustry: original file (GPL-3.0).
-- Lasers and plasma, by the shot: a tone that falls. The small ones are heard as often as small guns, and are as soft.
local Family = require("../Family")
local Parts = require("../Parts")

local family: Family.Family = {
	title = "Lasers",
	loudness = -26,
	within = 4,
	sounds = {
		shootLaser = {
			use = "Novas, megas and other units with small lasers, twice a second from each",
			volume = 1,
			over = -2.5,
			make = function(kit)
				return Parts.laser(kit, {
					tone = { 1250, 260, 0.13, 0.24 },
					ratio = 1.5,
					index = 1.6,
					hiss = 0.35,
					from = 3000,
					thump = { 190, 90, 0.05, 0.11 },
					weight = 0.35,
					top = 3600,
				})
			end,
		},
	},
}

return family
