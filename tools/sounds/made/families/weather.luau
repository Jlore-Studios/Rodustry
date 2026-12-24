--!strict
-- Rodustry: original file (GPL-3.0).
-- Weather: under everything, for minutes. It may come and go, since that is what wind does.
local Family = require("../Family")
local Kit = require("../Kit")
local Parts = require("../Parts")

local family: Family.Family = {
	title = "Weather",
	loudness = -47,
	within = 4,
	loop = true,
	swing = 12,
	sounds = {
		rain = {
			use = "Rain, everywhere at once",
			volume = 0.25,
			over = 1,
			make = function(kit)
				local slow = kit:life(1, 6)
				local far = kit:shaped(
					kit:band(kit:noise(), Kit.waver(900, 0.2, slow), 0.4),
					function(seconds: number): number
						return 0.9 + 0.1 * slow(seconds)
					end
				)
				-- Near by, on plates and in puddles.
				local plates = kit:ring(kit:low(kit:specks(130), 3000), kit:body("plate", 720, 0.022, 0.6))
				local puddles = Parts.bubbles(kit, 45, 450, 1700, 0.012, 0.04)
				return kit:low(
					kit:mix({ kit:full(far), 0.8 }, { kit:full(plates), 0.5 }, { kit:full(puddles), 0.5 }),
					3800,
					0.6
				)
			end,
		},
		wind = {
			use = "Sandstorms and spore storms",
			volume = 0.75,
			over = 0,
			make = function(kit)
				local gust = kit:life(1, 6)
				local body = kit:shaped(
					kit:low(kit:noise(), Kit.waver(320, 0.6, gust), 0.8),
					function(seconds: number): number
						return 0.75 + 0.25 * gust(seconds)
					end
				)
				local edge = kit:shaped(
					kit:band(kit:noise(), Kit.waver(560, 0.55, gust), 1.3),
					function(seconds: number): number
						return 0.6 + 0.4 * gust(seconds)
					end
				)
				local sand = kit:band(kit:noise(), Kit.waver(1700, 0.3, kit:life(2, 9)), 0.8)
				return kit:low(
					kit:mix({ kit:full(body), 0.8 }, { kit:full(edge), 0.5 }, { kit:full(sand), 0.12 }),
					3000,
					0.6
				)
			end,
		},
		wind2 = {
			use = "A long wind. Nothing plays it yet",
			volume = 0.75,
			over = -1,
			make = function(kit)
				local gust = kit:life(1, 12)
				local body = kit:shaped(
					kit:low(kit:noise(), Kit.waver(250, 0.6, gust), 0.8),
					function(seconds: number): number
						return 0.75 + 0.25 * gust(seconds)
					end
				)
				local edge = kit:shaped(
					kit:band(kit:noise(), Kit.waver(430, 0.55, gust), 1.3),
					function(seconds: number): number
						return 0.6 + 0.4 * gust(seconds)
					end
				)
				local sand = kit:band(kit:noise(), Kit.waver(1300, 0.3, kit:life(2, 9)), 0.8)
				return kit:low(
					kit:mix({ kit:full(body), 0.8 }, { kit:full(edge), 0.5 }, { kit:full(sand), 0.12 }),
					3000,
					0.6
				)
			end,
		},
		wind3 = {
			use = "A short wind. Nothing plays it yet",
			volume = 0.75,
			over = 0,
			make = function(kit)
				local gust = kit:life(1, 5)
				local body = kit:shaped(
					kit:low(kit:noise(), Kit.waver(360, 0.6, gust), 0.8),
					function(seconds: number): number
						return 0.75 + 0.25 * gust(seconds)
					end
				)
				local edge = kit:shaped(
					kit:band(kit:noise(), Kit.waver(680, 0.55, gust), 1.3),
					function(seconds: number): number
						return 0.6 + 0.4 * gust(seconds)
					end
				)
				local sand = kit:band(kit:noise(), Kit.waver(1900, 0.3, kit:life(2, 9)), 0.8)
				return kit:low(
					kit:mix({ kit:full(body), 0.8 }, { kit:full(edge), 0.5 }, { kit:full(sand), 0.12 }),
					3000,
					0.6
				)
			end,
		},
		windHowl = {
			use = "Snow: the port lets it come and go by chance, from next to nothing to its whole",
			doubt = "whether it howls, or whistles",
			volume = 0.5,
			over = -1,
			make = function(kit)
				local gust = kit:life(2, 13)
				local out = kit:shaped(
					kit:full(kit:low(kit:noise(), Kit.waver(300, 0.5, gust), 0.8)),
					function(seconds: number): number
						return 0.5 + 0.12 * gust(seconds)
					end
				)
				-- It howls round three corners.
				for _, tone in { 330, 480, 650 } do
					local own = kit:life(3, 17)
					local howl = kit:band(kit:noise(), Kit.waver(tone, 0.45, own), 9)
					local loud = kit:shaped(howl, function(seconds: number): number
						return 0.4 + 0.22 * own(seconds) + 0.08 * gust(seconds)
					end)
					kit:add(out, kit:full(loud), 0.65)
				end
				return kit:low(out, 2400, 0.6)
			end,
		},
	},
}

return family
