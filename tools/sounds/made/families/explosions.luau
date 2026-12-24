--!strict
-- Rodustry: original file (GPL-3.0).
-- Explosions, by size: a small one is a knock with dust, a large one a wall that rolls away over the ground.
local Family = require("../Family")
local Parts = require("../Parts")

local family: Family.Family = {
	title = "Explosions",
	loudness = -21,
	within = 7,
	sounds = {
		explosion = {
			use = "Where a missile or a bomb hits, many a second in a fight",
			volume = 1,
			over = -2.5,
			make = function(kit)
				return Parts.blast(kit, { size = 0.22, fall = 0.8, crack = 0.8, debris = 0.7 })
			end,
		},
		explosionArtillery = {
			use = "Where a shell comes down",
			volume = 1,
			over = -2,
			make = function(kit)
				return Parts.blast(
					kit,
					{ size = 0.2, fall = 0.72, crack = 0.55, ground = 1.35, debris = 1.2, pitch = 700 }
				)
			end,
		},
		blockExplode1 = {
			use = "A small block is destroyed (one of two, by chance)",
			volume = 1,
			over = -2.5,
			make = function(kit)
				return Parts.blast(kit, { size = 0.16, fall = 0.75, debris = 1.5, of = "plate", pitch = 620 })
			end,
		},
		blockExplode1Alt = {
			use = "The other of the two",
			volume = 1,
			over = -2.5,
			make = function(kit)
				return Parts.blast(
					kit,
					{ size = 0.2, fall = 0.82, crack = 0.8, debris = 1.5, of = "plate", pitch = 500 }
				)
			end,
		},
		blockExplode2 = {
			use = "A block of two tiles is destroyed (one of two, by chance)",
			volume = 1,
			over = -1,
			make = function(kit)
				return Parts.blast(kit, { size = 0.38, fall = 1.2, debris = 1.4, of = "plate", pitch = 430 })
			end,
		},
		blockExplode2Alt = {
			use = "The other of the two",
			volume = 1,
			over = -1,
			make = function(kit)
				return Parts.blast(
					kit,
					{ size = 0.42, fall = 1.35, crack = 0.8, debris = 1.4, of = "plate", pitch = 360 }
				)
			end,
		},
		unitExplode1 = {
			use = "A small unit dies",
			volume = 1,
			over = -2.5,
			make = function(kit)
				return Parts.blast(kit, { size = 0.2, fall = 0.75, crack = 1.2, debris = 1, of = "bar", pitch = 900 })
			end,
		},
		unitExplode2 = {
			use = "A unit of middling size dies",
			volume = 1,
			over = 0,
			make = function(kit)
				return Parts.blast(kit, { size = 0.5, fall = 1.7, crack = 1.1, debris = 1.1, of = "bar", pitch = 560 })
			end,
		},
		wreckFall = {
			use = "What is left of an aircraft hits the ground",
			volume = 1,
			over = -4,
			make = function(kit)
				local out = Parts.knock(kit, {
					thump = { 130, 48, 0.12, 0.45 },
					body = { of = "plate", tone = 210, rings = 0.35, dull = 0.8 },
					ringing = 0.55,
					touch = 0.012,
					dust = 0.5,
					settle = 0.45,
					top = 3200,
				})
				-- It turns over once.
				kit:add(
					out,
					Parts.knock(kit, {
						thump = { 110, 55, 0.08, 0.25 },
						body = { of = "plate", tone = 265, rings = 0.25, dull = 0.8 },
						ringing = 0.55,
						touch = 0.01,
						dust = 0.3,
						settle = 0.3,
						top = 2800,
						at = 0.24,
					}),
					0.45
				)
				return kit:room(kit:driven(out, 1.8), 0.4, 0.35)
			end,
		},
	},
}

return family
