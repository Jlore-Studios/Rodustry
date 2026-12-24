--!strict
-- Rodustry: original file (GPL-3.0).
-- Placing, breaking and mending blocks. The port plays them up to twice a second, and from one to the next at another pitch
-- (ConstructBlock.calcPitch), so each has a clear, short tone in it that can climb.
local Family = require("../Family")
local Kit = require("../Kit")
local Parts = require("../Parts")

local NOTE = Parts.NOTE

local family: Family.Family = {
	title = "Blocks",
	loudness = -29,
	within = 5,
	sounds = {
		blockPlace1 = {
			use = "A small block is built",
			volume = 1,
			over = -1,
			make = function(kit)
				return kit:room(
					Parts.knock(kit, {
						thump = { 260, NOTE.D3, 0.03, 0.1 },
						body = { of = "box", tone = NOTE.D4, rings = 0.11, dull = 0.55 },
						ringing = 0.6,
						touch = 0.004,
						dust = 0.12,
						settle = 0.05,
						top = 3300,
					}),
					0.15,
					0.3
				)
			end,
		},
		blockPlace2 = {
			use = "A block of two tiles is built",
			volume = 1,
			make = function(kit)
				local out = Parts.knock(kit, {
					thump = { 210, NOTE.A2, 0.04, 0.15 },
					body = { of = "box", tone = NOTE.A3, rings = 0.15, dull = 0.6 },
					ringing = 0.6,
					touch = 0.005,
					dust = 0.2,
					settle = 0.08,
					top = 3000,
				})
				return kit:room(out, 0.2, 0.3)
			end,
		},
		blockPlace3 = {
			use = "A larger block is built",
			volume = 1,
			over = 1,
			make = function(kit)
				local out = Parts.knock(kit, {
					thump = { 160, NOTE.D2, 0.07, 0.3 },
					body = { of = "box", tone = NOTE.D3, rings = 0.24, dull = 0.82 },
					ringing = 0.6,
					touch = 0.008,
					dust = 0.3,
					settle = 0.16,
					top = 2700,
				})
				-- A latch falls after it.
				kit:add(out, kit:ring(kit:strike(0.13, 0.004), kit:body("plate", 620, 0.06, 0.6)), 0.08)
				return kit:room(kit:driven(out, 1.4), 0.3, 0.35)
			end,
		},
		blockBreak1 = {
			use = "A small block is taken down",
			volume = 1,
			over = -1,
			make = function(kit)
				local out = Parts.knock(kit, {
					thump = { 190, 105, 0.05, 0.11 },
					body = { of = "stone", tone = 330, rings = 0.07, dull = 0.7 },
					ringing = 0.5,
					touch = 0.01,
					dust = 0.55,
					settle = 0.34,
					top = 3000,
				})
				return kit:room(out, 0.2, 0.35)
			end,
		},
		blockBreak2 = {
			use = "A block of two tiles is taken down",
			volume = 1,
			make = function(kit)
				local out = Parts.knock(kit, {
					thump = { 160, 80, 0.07, 0.17 },
					body = { of = "stone", tone = 240, rings = 0.1, dull = 0.72 },
					ringing = 0.5,
					touch = 0.014,
					dust = 0.6,
					settle = 0.45,
					top = 2800,
				})
				return kit:room(out, 0.25, 0.35)
			end,
		},
		blockBreak3 = {
			use = "A larger block is taken down",
			volume = 1,
			over = 1,
			make = function(kit)
				local out = Parts.knock(kit, {
					thump = { 135, 58, 0.1, 0.3 },
					body = { of = "stone", tone = 165, rings = 0.16, dull = 0.75 },
					ringing = 0.5,
					touch = 0.02,
					dust = 0.6,
					settle = 0.55,
					top = 2600,
				})
				kit:add(out, kit:ring(kit:strike(0.16, 0.02), kit:body("stone", 235, 0.09, 0.7)), 0.25)
				return kit:room(kit:driven(out, 1.4), 0.35, 0.35)
			end,
		},
		blockRepair = {
			use = "A block that was destroyed is built again",
			volume = 1,
			over = -2,
			make = function(kit)
				local out = Parts.knock(kit, {
					thump = { 240, NOTE.D3, 0.03, 0.08 },
					body = { of = "box", tone = NOTE.A4, rings = 0.09, dull = 0.5 },
					ringing = 0.45,
					touch = 0.004,
					top = 3400,
				})
				kit:add(
					out,
					kit:shaped(kit:fm(NOTE.D5, 1, Kit.hit(0.002, 0.15, 0.06), 0), Kit.hit(0.012, 0.28, 0.06)),
					0.22
				)
				return kit:room(out, 0.2, 0.3)
			end,
		},
		rockBreak = {
			use = "A boulder is cleared away",
			volume = 1,
			make = function(kit)
				local out = Parts.knock(kit, {
					thump = { 170, 95, 0.04, 0.09 },
					body = { of = "stone", tone = 520, rings = 0.05, dull = 0.8 },
					ringing = 0.6,
					touch = 0.006,
					dust = 0.8,
					settle = 0.17,
					top = 3600,
				})
				return kit:room(out, 0.1, 0.25)
			end,
		},
		click = {
			use = "A block is set to something else, a switch is thrown",
			volume = 1,
			over = -3,
			seconds = 0.12,
			make = function(kit)
				return kit:low(
					kit:mix(
						{ kit:ring(kit:strike(0, 0.0015), kit:body("plate", 1150, 0.035, 0.6)), 0.6 },
						{ kit:ring(kit:strike(0.032, 0.0015), kit:body("plate", 860, 0.04, 0.6)), 0.8 },
						{ Parts.thump(kit, 300, 170, 0.02, 0.05), 0.3 }
					),
					3600,
					0.6
				)
			end,
		},
		blockRotate = {
			use = "A block is turned",
			volume = 1,
			over = -3,
			make = function(kit)
				return kit:room(
					kit:low(
						kit:mix(
							{ kit:ring(kit:strike(0, 0.002), kit:body("box", NOTE.A4, 0.05, 0.6)), 0.6 },
							{ kit:ring(kit:strike(0.055, 0.003), kit:body("box", NOTE.D4, 0.07, 0.6)), 0.8 },
							{ Parts.thump(kit, 240, 130, 0.03, 0.08, 0.055), 0.4 }
						),
						3000,
						0.6
					),
					0.1,
					0.25
				)
			end,
		},
		door = {
			use = "A door opens or shuts",
			volume = 1,
			over = -1,
			make = function(kit)
				-- It slides, and is stopped.
				local slide = kit:band(kit:noise(), Kit.glide({ 0, 420 }, { 0.3, 900 }), 1.1)
				local motor = kit:low(kit:tone(Kit.glide({ 0, 82 }, { 0.12, 118 }, { 0.36, 110 }), "saw"), 600, 0.8)
				local shape = Kit.line({ 0, 0 }, { 0.05, 1 }, { 0.32, 0.8 }, { 0.37, 0 })
				local out = kit:mix({ kit:full(kit:shaped(slide, shape)), 0.35 }, { kit:shaped(motor, shape), 0.25 }, {
					Parts.knock(kit, {
						thump = { 150, 66, 0.06, 0.22 },
						body = { of = "plate", tone = 235, rings = 0.18, dull = 0.7 },
						ringing = 0.6,
						touch = 0.006,
						top = 3000,
						at = 0.35,
					}),
					0.9,
				})
				return kit:room(out, 0.35, 0.35)
			end,
		},
		plantBreak = {
			use = "Spores and other plants are cleared away",
			volume = 1,
			over = -1,
			make = function(kit)
				local leaves = kit:shaped(
					kit:band(kit:specks(Kit.glide({ 0, 4200 }, { 0.3, 300 })), 1700, 0.7),
					Kit.hit(0.01, 0.3)
				)
				local out = kit:mix(
					{ kit:full(leaves), 0.7 },
					{ Parts.burst(kit, 900, 300, 0.1, 0.16), 0.4 },
					{ Parts.thump(kit, 190, 110, 0.04, 0.08), 0.35 }
				)
				return kit:low(out, 3400, 0.6)
			end,
		},
		payloadPickup = {
			use = "A unit or a crane lifts a block or a unit",
			volume = 1,
			over = 0,
			make = function(kit)
				local lift = kit:band(kit:noise(), Kit.glide({ 0, 400 }, { 0.3, 1100 }), 1)
				local out = kit:mix(
					{ kit:ring(kit:strike(0, 0.006), kit:body("plate", 262, 0.13, 0.7)), 0.7 },
					{ Parts.thump(kit, 120, 175, 0.12, 0.2), 0.6 },
					{ kit:full(kit:shaped(lift, Kit.hit(0.05, 0.34))), 0.3 }
				)
				return kit:room(kit:low(out, 2800, 0.6), 0.25, 0.35)
			end,
		},
		payloadDrop1 = {
			use = "Something small is set down",
			volume = 1,
			over = 0,
			make = function(kit)
				local out = Parts.knock(kit, {
					thump = { 165, 74, 0.07, 0.24 },
					body = { of = "box", tone = 196, rings = 0.16, dull = 0.75 },
					ringing = 0.6,
					touch = 0.009,
					dust = 0.3,
					settle = 0.3,
					top = 3000,
				})
				return kit:room(kit:driven(out, 1.6), 0.3, 0.35)
			end,
		},
		payloadDrop2 = {
			use = "Something of two tiles is set down",
			volume = 1,
			over = 1,
			make = function(kit)
				local out = Parts.knock(kit, {
					thump = { 145, 62, 0.09, 0.32 },
					body = { of = "box", tone = 155, rings = 0.22, dull = 0.75 },
					ringing = 0.6,
					touch = 0.009,
					dust = 0.4,
					settle = 0.4,
					top = 2900,
				})
				return kit:room(kit:driven(out, 1.6), 0.35, 0.35)
			end,
		},
		payloadDrop3 = {
			use = "Something large is set down",
			volume = 1,
			over = 2.5,
			make = function(kit)
				local out = Parts.knock(kit, {
					thump = { 125, 48, 0.12, 0.5 },
					body = { of = "box", tone = 118, rings = 0.34, dull = 0.75 },
					ringing = 0.6,
					touch = 0.009,
					dust = 0.5,
					settle = 0.65,
					top = 2800,
				})
				return kit:room(kit:driven(out, 1.6), 0.45, 0.35)
			end,
		},
	},
}

return family
