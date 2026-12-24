--!strict
-- Rodustry: original file (GPL-3.0).
-- Missiles as they leave: a pop and a rush of air.
local Family = require("../Family")
local Parts = require("../Parts")

local family: Family.Family = {
	title = "Missiles",
	loudness = -26,
	within = 4,
	sounds = {
		shootMissile = {
			use = "The swarmer, which sends them off in rows, and large aircraft",
			doubt = "whether the rush is a rocket or only wind",
			volume = 1,
			over = -1.5,
			make = function(kit)
				return Parts.rocket(kit, {
					pop = 0.55,
					rush = { 700, 1500, 420 },
					peak = 0.07,
					fall = 0.95,
					burn = 260,
					roar = 0.7,
					top = 3800,
				})
			end,
		},
	},
}

return family
