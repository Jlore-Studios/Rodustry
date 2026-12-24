--!strict
-- Rodustry: original file (GPL-3.0).
-- Flame: breath without an edge, since one follows the other ten times a second and they have to run together.
local Family = require("../Family")
local Kit = require("../Kit")

local family: Family.Family = {
	title = "Flame",
	loudness = -30.5,
	within = 3,
	sounds = {
		shootFlame = {
			use = "The scorch and the mace, up to ten a second while they burn something",
			doubt = "whether ten a second run together, or flutter",
			volume = 1,
			make = function(kit)
				local breath = kit:band(kit:noise(), Kit.glide({ 0, 420 }, { 0.12, 900 }, { 0.6, 300 }), 0.5)
				local below = kit:low(kit:noise(), 210, 0.9)
				local flutter = kit:low(kit:noise(), 22, 0.7)
				local out = kit:mix({ breath, 1 }, { below, 1.3 })
				for i = 1, kit.n do
					out[i] *= 1 + Kit.soft(flutter[i] * 16) * 0.4
				end
				local shape = Kit.glide({ 0, 0.02 }, { 0.07, 1 }, { 0.2, 0.6 }, { 0.64, 0.004 })
				return kit:low(kit:driven(kit:shaped(out, shape), 1.6), 3000, 0.6)
			end,
		},
		shootFlamePlasma = {
			use = "The oxynoe's green flame, twelve a second",
			volume = 0.9,
			over = 0,
			make = function(kit)
				local breath = kit:band(kit:noise(), Kit.glide({ 0, 520 }, { 0.12, 1100 }, { 0.6, 380 }), 0.7)
				local below = kit:low(kit:noise(), 190, 0.9)
				local glow = kit:fm(Kit.glide({ 0, 196 }, { 0.6, 147 }), 1.5, 1.6)
				local out = kit:mix({ kit:full(breath), 0.8 }, { kit:full(below), 0.6 }, { glow, 0.1 })
				local shape = Kit.glide({ 0, 0.02 }, { 0.07, 1 }, { 0.2, 0.6 }, { 0.64, 0.004 })
				return kit:low(kit:driven(kit:shaped(out, shape), 1.6), 3100, 0.6)
			end,
		},
		shootSublimate = {
			use = "The sublimate's flame of ozone or cyanogen, as long as it burns",
			volume = 1,
			over = 2,
			loop = true,
			make = function(kit)
				-- A gas flame under pressure: a roar with a whistle in it that one hardly hears.
				local slow, quick = kit:life(1, 6), kit:life(9, 40)
				local roar = kit:shaped(
					kit:band(kit:noise(), Kit.waver(620, 0.25, slow), 0.5),
					function(seconds: number): number
						return 0.85 + 0.15 * quick(seconds)
					end
				)
				local whistle = kit:band(kit:noise(), Kit.waver(1900, 0.12, quick), 7)
				return kit:low(
					kit:driven(
						kit:mix(
							{ kit:full(roar), 0.9 },
							{ kit:full(whistle), 0.12 },
							{ kit:full(kit:low(kit:noise(), 180, 0.9)), 0.6 }
						),
						1.6
					),
					3400,
					0.6
				)
			end,
		},
	},
}

return family
