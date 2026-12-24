--!strict
-- Rodustry: original file (GPL-3.0).
-- Steps: a foot on the ground, and what moves it. Dozens walk at once, so they stay below everything that matters.
local Family = require("../Family")
local Kit = require("../Kit")
local Parts = require("../Parts")

local family: Family.Family = {
	title = "Steps",
	loudness = -37,
	within = 5,
	sounds = {
		mechStepSmall = {
			use = "The steps of daggers, maces, novas and other small mechs",
			volume = 0.45,
			make = function(kit)
				local foot = Parts.knock(kit, {
					thump = { 125, 62, 0.05, 0.14 },
					body = { of = "box", tone = 235, rings = 0.06, dull = 0.6 },
					ringing = 0.35,
					touch = 0.012,
					dust = 0.35,
					settle = 0.08,
					top = 1900,
					at = 0.05,
				})
				-- The knee, before it.
				local motor = kit:band(kit:tone(Kit.glide({ 0, 190 }, { 0.12, 330 }), "triangle"), 520, 0.8)
				kit:add(foot, kit:shaped(motor, Kit.line({ 0, 0 }, { 0.03, 1 }, { 0.09, 0.7 }, { 0.15, 0 })), 0.16)
				return kit:room(foot, 0.15, 0.25)
			end,
		},
	},
}

return family
