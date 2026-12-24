--!strict
-- Rodustry: original file (GPL-3.0).
-- Engines and tracks: what moves a unit, for as long as it moves. The port plays them higher and louder the faster it is.
local Family = require("../Family")
local Kit = require("../Kit")
local Parts = require("../Parts")

local NOTE = Parts.NOTE

local family: Family.Family = {
	title = "Engines",
	loudness = -38,
	within = 5,
	loop = true,
	sounds = {
		loopThruster = {
			use = "Flares and horizons in flight, from a third as high to half as high again",
			doubt = "whether a flock of flares is jets, or a waterfall",
			volume = 0.4,
			over = 0,
			make = function(kit)
				local out = Parts.works(kit, {
					hum = { NOTE.D3, 0.16 },
					over = { 0.6, 0.3, 0.3, 0.15 },
					air = { 620, 0.35, 0.55, 0.8 },
					low = { 260, 0.6 },
					drive = 1.8,
					top = 3000,
				})
				local flame = kit:shaped(kit:band(kit:noise(), 1500, 0.8), Kit.waver(0.5, 0.5, kit:life(9, 40)))
				return kit:add(out, kit:full(flame), 0.2)
			end,
		},
		loopHover = {
			use = "Antumbras, eclipses, quads and octs, wherever they are: tons held up by air",
			volume = 0.5,
			over = 2,
			make = function(kit)
				return Parts.works(kit, {
					hum = { NOTE.D2, 0.6 },
					over = { 0.8, 0.5, 0.35, 0.25, 0.12, 0.1 },
					air = { 340, 0.3, 0.6, 0.6 },
					low = { 140, 0.7 },
					turn = { 7.7, 0.15 },
					drive = 2,
					top = 1900,
				})
			end,
		},
		loopHover2 = {
			use = "A lighter hover. Nothing plays it yet",
			volume = 0.5,
			over = 0,
			make = function(kit)
				return Parts.works(kit, {
					hum = { NOTE.A2, 0.5 },
					over = { 0.7, 0.4, 0.3, 0.15 },
					air = { 520, 0.3, 0.6, 0.6 },
					low = { 190, 0.55 },
					turn = { 11.3, 0.15 },
					drive = 1.8,
					top = 2200,
				})
			end,
		},
		loopMissileTrail = {
			use = "A guided missile on its way",
			volume = 0.6,
			over = 2,
			make = function(kit)
				local out = Parts.works(kit, {
					hum = { NOTE.A2, 0.12 },
					over = { 0.5, 0.4, 0.2 },
					air = { 900, 0.4, 0.6, 0.8 },
					low = { 280, 0.7 },
					drive = 2,
					top = 3400,
				})
				local flutter = kit:life(20, 70)
				return kit:shaped(out, function(seconds: number): number
					return 0.88 + 0.12 * flutter(seconds)
				end)
			end,
		},
		shipMove = {
			use = "Boats under way: rissos, minkes, brydes and the naval support",
			volume = 0.55,
			over = 0,
			make = function(kit)
				local out = Parts.works(kit, {
					hum = { NOTE.D2, 0.4 },
					over = { 0.6, 0.5, 0.3, 0.2, 0.1 },
					air = { 380, 0.3, 0.6, 0.35 },
					low = { 210, 0.5 },
					turn = { 9.1, 0.1 },
					drive = 1.6,
					top = 2300,
				})
				-- The wash along the hull.
				local swell = kit:life(2, 9)
				local wash = kit:shaped(
					kit:band(kit:noise(), Kit.waver(760, 0.5, swell), 0.7),
					function(seconds: number): number
						return 0.75 + 0.25 * swell(seconds + 0.1)
					end
				)
				kit:add(out, kit:full(wash), 0.8)
				return kit:add(out, kit:full(Parts.bubbles(kit, 14, 260, 800, 0.03, 0.09)), 0.4)
			end,
		},
		shipMoveBig = {
			use = "Ships under way: seis, omuras, aegires, navanaxes",
			volume = 1,
			over = 3,
			make = function(kit)
				local out = Parts.works(kit, {
					hum = { NOTE.D2, 0.45 },
					over = { 0.9, 0.5, 0.4, 0.2, 0.12 },
					air = { 300, 0.3, 0.6, 0.4 },
					low = { 140, 0.75 },
					turn = { 4.7, 0.13 },
					drive = 2,
					top = 1900,
				})
				-- The wash along the hull.
				local swell = kit:life(2, 9)
				local wash = kit:shaped(
					kit:band(kit:noise(), Kit.waver(520, 0.5, swell), 0.7),
					function(seconds: number): number
						return 0.75 + 0.25 * swell(seconds + 0.1)
					end
				)
				kit:add(out, kit:full(wash), 0.75)
				return kit:add(out, kit:full(Parts.bubbles(kit, 8, 130, 420, 0.06, 0.16)), 0.45)
			end,
		},
		tankMoveSmall = {
			use = "A stell's tracks",
			volume = 0.5,
			over = -1,
			make = function(kit)
				return Parts.works(kit, {
					hum = { NOTE.A2, 0.3 },
					over = { 0.6, 0.4, 0.3, 0.2 },
					air = { 560, 0.3, 0.7, 0.35 },
					low = { 220, 0.5 },
					grains = { 70, 1.2 },
					body = { of = "plate", tone = 520, rings = 0.035, dull = 0.6 },
					turn = { 7.3, 0.38 },
					drive = 1.8,
					top = 2400,
				})
			end,
		},
		tankMove = {
			use = "The tracks of a locus and a precept",
			volume = 0.5,
			over = 1,
			make = function(kit)
				return Parts.works(kit, {
					hum = { NOTE.D2, 0.3 },
					over = { 0.6, 0.6, 0.4, 0.3, 0.15 },
					air = { 430, 0.3, 0.7, 0.35 },
					low = { 180, 0.65 },
					grains = { 55, 1.2 },
					body = { of = "plate", tone = 360, rings = 0.05, dull = 0.65 },
					turn = { 5.9, 0.38 },
					drive = 2.2,
					top = 2200,
				})
			end,
		},
		tankMoveHeavy = {
			use = "The tracks of a vanquish and a conquer: sixty tons",
			doubt = "whether links of a track are in it, or only gravel",
			volume = 0.5,
			over = 3,
			make = function(kit)
				return Parts.works(kit, {
					hum = { NOTE.D2, 0.3 },
					over = { 1, 0.6, 0.5, 0.3, 0.2 },
					air = { 320, 0.3, 0.7, 0.35 },
					low = { 130, 0.9 },
					grains = { 38, 1.2 },
					body = { of = "plate", tone = 230, rings = 0.08, dull = 0.7 },
					turn = { 4.3, 0.38 },
					drive = 2.6,
					top = 1900,
				})
			end,
		},
	},
}

return family
