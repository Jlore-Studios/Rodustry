--!strict
-- Rodustry: original file (GPL-3.0).
-- The interface: small tones in the game's key, that say yes, back, look. And the horn before a wave, which nothing else in
-- the game sounds like.
local Family = require("../Family")
local Kit = require("../Kit")
local Parts = require("../Parts")

local NOTE = Parts.NOTE

local family: Family.Family = {
	title = "Interface and waves",
	loudness = -35,
	within = 9,
	sounds = {
		uiButton = {
			use = "Any button is pressed",
			volume = 1,
			over = -3,
			seconds = 0.16,
			make = function(kit)
				local out = kit:mix(
					{
						kit:shaped(
							kit:tone(Kit.glide({ 0, NOTE.A4 }, { 0.02, NOTE.D5 }), "sine"),
							Kit.hit(0.002, 0.09)
						),
						0.6,
					},
					{ kit:ring(kit:strike(0, 0.002), kit:body("box", NOTE.D5, 0.04, 0.5)), 0.35 },
					{ Parts.thump(kit, 260, 170, 0.02, 0.05), 0.3 }
				)
				return kit:low(out, 3200, 0.6)
			end,
		},
		uiBack = {
			use = "A screen is closed",
			volume = 1,
			over = -3,
			seconds = 0.22,
			make = function(kit)
				local out = kit:mix(
					{
						kit:shaped(
							kit:tone(Kit.glide({ 0, NOTE.D5 }, { 0.05, NOTE.A4 }), "sine"),
							Kit.hit(0.002, 0.14)
						),
						0.6,
					},
					{ kit:ring(kit:strike(0, 0.002), kit:body("box", NOTE.A4, 0.05, 0.5)), 0.35 },
					{ Parts.thump(kit, 230, 130, 0.03, 0.07), 0.3 }
				)
				return kit:low(out, 2800, 0.6)
			end,
		},
		waveSpawn = {
			use = "A wave begins",
			doubt = "whether a horn made of saws sounds of a horn, and whether it wears one out by the fiftieth wave",
			volume = 1,
			over = 8,
			make = function(kit)
				-- Two calls of a deep horn, the second a fourth higher and held: it warns, and doesn't frighten.
				local function horn(notes: { number }, from: number, long: number): Kit.Signal
					local out = kit:silence()
					local shape = Kit.line(
						{ from, 0 },
						{ from + 0.05, 1 },
						{ from + 0.16, 0.8 },
						{ from + long * 0.7, 0.7 },
						{ from + long, 0 }
					)
					for _, note in notes do
						for _, lean in { 0.9965, 1.0035 } do
							local tone = kit:tone(
								Kit.glide({ from, note * lean * 0.97 }, { from + 0.06, note * lean }),
								"saw",
								kit:random(0, 1)
							)
							kit:add(out, tone, 0.5 / #notes)
						end
					end
					local open = Kit.glide(
						{ from, 220 },
						{ from + 0.09, 1500 },
						{ from + long * 0.5, 900 },
						{ from + long, 260 }
					)
					return kit:shaped(kit:low(out, open, 0.9), shape)
				end
				local out = kit:mix(
					{ horn({ NOTE.A2, NOTE.A3 }, 0, 0.62), 0.9 },
					{ horn({ NOTE.D2, NOTE.D3, NOTE.F3, NOTE.A3 }, 0.55, 1.6), 1.15 },
					{ Parts.thump(kit, 95, NOTE.D1, 0.15, 0.7, 0.55), 0.5 }
				)
				return kit:room(kit:driven(out, 1.5), 0.85, 0.45)
			end,
		},
		uiChat = {
			use = "Somebody writes in the chat",
			volume = 1,
			over = -1,
			make = function(kit)
				local out = kit:mix(
					{ kit:shaped(kit:fm(NOTE.D5, 1, Kit.hit(0.002, 0.1)), Kit.hit(0.003, 0.2)), 0.5 },
					{ kit:shaped(kit:fm(NOTE.A5, 1, Kit.hit(0.002, 0.1, 0.075)), Kit.hit(0.003, 0.24, 0.075)), 0.32 }
				)
				return kit:room(kit:low(out, 3200, 0.6), 0.2, 0.3)
			end,
		},
		uiNotify = {
			use = "The game says something at the top of the screen",
			volume = 1,
			over = 2,
			make = function(kit)
				local out = kit:silence()
				for i, tone in { NOTE.A4, NOTE.D5, NOTE.F5 } do
					local at = (i - 1) * 0.11
					kit:add(out, kit:shaped(kit:fm(tone, 2, Kit.hit(0.002, 0.3, at)), Kit.hit(0.004, 0.7, at)), 0.4)
				end
				return kit:room(kit:low(out, 3000, 0.6), 0.5, 0.4)
			end,
		},
		uiUnlock = {
			use = "Something is researched",
			volume = 1,
			over = 3,
			make = function(kit)
				-- A lock, and a chord that opens after it.
				local out = kit:mix(
					{ kit:ring(kit:strike(0, 0.003), kit:body("plate", 520, 0.09, 0.7)), 0.4 },
					{ Parts.thump(kit, 170, 88, 0.05, 0.16), 0.5 }
				)
				for i, tone in { NOTE.D4, NOTE.F4, NOTE.A4, NOTE.D5 } do
					local at = 0.09 + (i - 1) * 0.055
					kit:add(out, kit:shaped(kit:fm(tone, 2, Kit.hit(0.003, 0.5, at)), Kit.hit(0.006, 1, at)), 0.28)
				end
				return kit:room(kit:low(out, 3200, 0.6), 0.6, 0.4)
			end,
		},
		uiFavorite = {
			use = "A block is made a favourite, for which the port plays it an octave higher, or no longer is one: a fifth lower",
			volume = 0.5,
			over = 0,
			seconds = 0.6,
			make = function(kit)
				local out = kit:mix(
					{ kit:shaped(kit:fm(NOTE.A4, 3, Kit.hit(0.001, 0.12)), Kit.hit(0.002, 0.3)), 0.5 },
					{ kit:shaped(kit:tone(NOTE.A5), Kit.hit(0.002, 0.18)), 0.2 }
				)
				return kit:room(kit:low(out, 3000, 0.6), 0.3, 0.35)
			end,
		},
	},
}

return family
