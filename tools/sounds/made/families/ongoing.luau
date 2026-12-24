--!strict
-- Rodustry: original file (GPL-3.0).
-- What goes on for a while in a fight and is no beam: fire, water, and turrets that wake.
local Family = require("../Family")
local Kit = require("../Kit")
local Parts = require("../Parts")

local NOTE = Parts.NOTE

local family: Family.Family = {
	title = "Fire, water and what glows",
	loudness = -36,
	within = 4,
	loop = true,
	sounds = {
		loopFire = {
			use = "What burns on the ground, some of it together",
			volume = 0.3,
			over = -3,
			make = function(kit)
				local flutter = kit:life(12, 45)
				local flame = kit:shaped(
					kit:low(kit:noise(), Kit.waver(330, 0.5, flutter), 0.8),
					function(seconds: number): number
						return 0.8 + 0.2 * flutter(seconds)
					end
				)
				local wood = kit:ring(kit:specks(11), kit:body("stone", 880, 0.014, 0.75))
				local air = kit:band(kit:noise(), Kit.waver(850, 0.4, kit:life(4, 15)), 0.7)
				return kit:low(
					kit:mix({ kit:full(flame), 0.9 }, { kit:full(air), 0.28 }, { kit:full(wood), 0.8 }),
					3200,
					0.6
				)
			end,
		},
		loopSpray = {
			use = "Waves and tsunamis: a jet of water, or of what else they are given",
			volume = 0.5,
			over = 1,
			make = function(kit)
				local slow, quick = kit:life(1, 6), kit:life(8, 30)
				local jet = kit:shaped(
					kit:band(kit:noise(), Kit.waver(1050, 0.25, slow), 0.45),
					function(seconds: number): number
						return 0.85 + 0.15 * quick(seconds)
					end
				)
				local drops = Parts.bubbles(kit, 70, 500, 1900, 0.01, 0.035)
				return kit:low(
					kit:mix(
						{ kit:full(jet), 0.8 },
						{ kit:full(kit:low(kit:noise(), 330)), 0.4 },
						{ kit:full(drops), 0.3 }
					),
					3600,
					0.6
				)
			end,
		},
		loopGlow = {
			use = "An afflict while it has power and a target: heat behind glass",
			volume = 0.8,
			over = -1,
			make = function(kit)
				local out = Parts.works(kit, {
					hum = { NOTE.D2, 0.35 },
					over = { 0.7, 0.6, 0.4, 0.35, 0.15, 0.1 },
					air = { 480, 0.4, 0.7, 0.35 },
					low = { 170, 0.5 },
					turn = { 2.9, 0.08 },
					drive = 2,
					top = 2200,
				})
				return kit:add(out, kit:fm(NOTE.A2, 1.5, Kit.waver(1.2, 0.6, kit:life(1, 5))), 0.3)
			end,
		},
		loopMalign = {
			use = "A malign that has woken: what is in it whispers",
			doubt = "whether it whispers, or only hisses",
			volume = 1.3,
			over = 3,
			make = function(kit)
				local out = Parts.works(kit, {
					hum = { NOTE.D2, 0.45 },
					over = { 0.9, 0.4, 0.5, 0.2, 0.2 },
					air = { 700, 0.6, 1.4, 0.3 },
					low = { 150, 0.6 },
					turn = { 3.7, 0.1 },
					drive = 2.4,
					top = 2600,
				})
				local slow = kit:life(1, 4)
				kit:add(out, kit:fm(NOTE.D3 * 0.994, 1.414, Kit.waver(1.4, 0.7, slow)), 0.26)
				-- Three throats that open in turn.
				for _, tone in { 620, 930, 1480 } do
					local mouth = kit:life(3, 13)
					local breath = kit:shaped(kit:band(kit:noise(), tone, 5), function(seconds: number): number
						return math.max(mouth(seconds), 0)
					end)
					kit:add(out, kit:full(breath), 0.32)
				end
				return out
			end,
		},
	},
}

return family
