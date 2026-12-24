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
	},
}

return family
