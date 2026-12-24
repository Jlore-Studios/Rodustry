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
	within = 4,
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
	},
}

return family
