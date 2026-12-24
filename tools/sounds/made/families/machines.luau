--!strict
-- Rodustry: original file (GPL-3.0).
-- Machines, belts and drills, for as long as they run: loops that nobody is to notice, until they stop.
local Family = require("../Family")
local Kit = require("../Kit")
local Parts = require("../Parts")

local NOTE = Parts.NOTE

local family: Family.Family = {
	title = "Machines",
	loudness = -44,
	within = 7,
	loop = true,
	sounds = {
		loopConveyor = {
			use = "Belts that carry something, a hundred on a screen, together",
			volume = 0.15,
			over = -2,
			make = function(kit)
				-- Rubber on rollers: a soft rush, and a patter in it that keeps no time.
				local slow = kit:life(1, 5)
				local rush = kit:band(kit:noise(), Kit.waver(420, 0.25, slow), 0.6)
				local belt = kit:low(kit:noise(), 170, 0.8)
				local patter = kit:ring(
					kit:low(kit:specks(26), 1400),
					{ { 310, 1, 0.05 }, { 470, 0.7, 0.04 }, { 690, 0.4, 0.03 }, { 1120, 0.2, 0.02 } }
				)
				return kit:low(
					kit:mix(
						{ rush, 0.9 },
						{ belt, 1.1 },
						{ kit:full(patter), 0.55 },
						{ Parts.hum(kit, NOTE.A2, { 0.05, 0.04, 0.02 }, 0.5), 0.5 }
					),
					1900,
					0.6
				)
			end,
		},
		loopDrill = {
			use = "Drills, a dozen on a screen together, and cliff crushers",
			volume = 0.2,
			make = function(kit)
				-- A bit that turns in stone, with a motor over it. The stone gives way when it likes.
				local motor = Parts.hum(kit, NOTE.D2, { 0.8, 0.5, 0.45, 0.25, 0.2, 0.1, 0.08 }, 0.25)
				local bite = kit:life(3, 14)
				local turning = kit:turns(9.2)
				local stone = kit:shaped(
					kit:band(kit:noise(), Kit.waver(360, 0.3, kit:life(2, 7)), 0.7),
					function(seconds: number): number
						return 0.62 + 0.2 * bite(seconds) + 0.13 * turning(seconds + 0.012 * bite(seconds))
					end
				)
				local grit = kit:ring(
					kit:shaped(kit:specks(170), function(seconds: number): number
						return 0.6 + 0.4 * bite(seconds)
					end),
					kit:body("stone", 640, 0.022, 0.75)
				)
				return kit:low(
					kit:driven(kit:mix({ motor, 0.22 }, { stone, 1.15 }, { kit:full(grit), 0.35 }), 1.5),
					2200,
					0.6
				)
			end,
		},
		loopSmelter = {
			use = "Smelters, kilns and what else burns inside, some of them together",
			volume = 0.2,
			make = function(kit)
				-- A furnace behind a door.
				local breath = kit:life(1, 6)
				local roar = kit:shaped(
					kit:low(kit:noise(), Kit.waver(260, 0.35, breath), 0.9),
					function(seconds: number): number
						return 0.8 + 0.2 * breath(seconds)
					end
				)
				local draught = kit:band(kit:noise(), Kit.waver(720, 0.3, kit:life(2, 8)), 0.8)
				local sparks = kit:ring(kit:specks(14), { { 900, 1, 0.012 }, { 1450, 0.6, 0.01 }, { 520, 0.8, 0.02 } })
				local hum = Parts.hum(kit, NOTE.D2, { 0.5, 0.4, 0.15, 0.12, 0, 0.04 }, 0.3)
				return kit:low(
					kit:mix({ roar, 1.5 }, { draught, 0.22 }, { kit:full(sparks), 0.2 }, { hum, 0.16 }),
					2000,
					0.6
				)
			end,
		},
		loopBuild = {
			use = "A block being built or taken down, by the player or a unit",
			doubt = "whether its two tones are a pleasant thread or a whine",
			volume = 1,
			over = 7,
			make = function(kit)
				-- A bright, soft thread that puts matter in place, ticking.
				local slow, quick = kit:life(1, 4), kit:life(5, 17)
				local thread = kit:mix(
					{ kit:fm(NOTE.D4, 2, Kit.waver(0.7, 0.6, slow)), 0.35 },
					{ kit:fm(NOTE.A4 * 1.003, 1, Kit.waver(0.5, 0.6, quick), 0.4), 0.2 },
					{ kit:fm(NOTE.D4 * 0.996, 2, 0.4, 0.7), 0.25 }
				)
				local shimmer = kit:shaped(
					kit:band(kit:noise(), Kit.waver(1900, 0.35, quick), 1.4),
					function(seconds: number): number
						return 0.6 + 0.2 * quick(seconds)
					end
				)
				local ticks = kit:ring(kit:specks(15), kit:body("plate", 980, 0.035, 0.65))
				return kit:low(
					kit:mix(
						{ thread, 0.2 },
						{ shimmer, 0.8 },
						{ kit:full(ticks), 0.22 },
						{ kit:low(kit:noise(), 240), 0.8 }
					),
					3400,
					0.6
				)
			end,
		},
		loopMachine = {
			use = "Presses, weavers, mixers and whatever factory has no sound of its own, some of them together",
			volume = 0.12,
			over = 0,
			make = function(kit)
				return Parts.works(kit, {
					hum = { NOTE.D2, 0.35 },
					over = { 0.7, 0.45, 0.3, 0.2, 0.1 },
					air = { 480, 0.3, 0.6, 0.5 },
					low = { 190, 0.55 },
					grains = { 7, 0.5 },
					body = { of = "plate", tone = 430, rings = 0.05, dull = 0.6 },
					turn = { 1.9, 0.16 },
					drive = 1.5,
					top = 1900,
				})
			end,
		},
		loopMachine2 = {
			use = "A larger factory. Nothing plays it yet",
			volume = 0.12,
			over = 1,
			make = function(kit)
				return Parts.works(kit, {
					hum = { NOTE.D2, 0.4 },
					over = { 0.8, 0.5, 0.2, 0.25, 0.1, 0.1 },
					air = { 360, 0.3, 0.6, 0.5 },
					low = { 150, 0.65 },
					grains = { 4, 0.55 },
					body = { of = "bar", tone = 310, rings = 0.09, dull = 0.6 },
					turn = { 1.3, 0.2 },
					drive = 1.7,
					top = 1700,
				})
			end,
		},
		loopMachineSpin = {
			use = "Pyratite and blast mixers: something turns in a drum",
			volume = 0.2,
			over = 0,
			make = function(kit)
				local out = Parts.works(kit, {
					hum = { NOTE.D3, 0.28 },
					over = { 0.7, 0.3, 0.16 },
					air = { 560, 0.5, 0.8, 0.75 },
					low = { 210, 0.4 },
					grains = { 30, 0.45 },
					body = { of = "stone", tone = 620, rings = 0.03, dull = 0.7 },
					turn = { 2.7, 0.4 },
					drive = 1.4,
					top = 2000,
				})
				-- What is in it falls over itself.
				local slosh = kit:shaped(kit:band(kit:noise(), Kit.waver(900, 0.6, kit:life(5, 17)), 1.6), 0.5)
				return kit:add(out, kit:low(slosh, 1800), 0.7)
			end,
		},
		loopGrind = {
			use = "Pulverizers: scrap between two wheels",
			volume = 0.1,
			over = -1,
			make = function(kit)
				return Parts.works(kit, {
					hum = { NOTE.A2, 0.15 },
					over = { 0.6, 0.3, 0.25, 0.1 },
					air = { 700, 0.35, 0.7, 0.55 },
					low = { 200, 0.4 },
					grains = { 260, 1 },
					body = { of = "stone", tone = 760, rings = 0.025, dull = 0.75 },
					turn = { 4.6, 0.17 },
					drive = 1.7,
					top = 2300,
				})
			end,
		},
		loopTech = {
			use = "Phase weavers and synthesizers: threads of light, and quiet",
			volume = 0.1,
			over = -1,
			make = function(kit)
				local out = Parts.works(kit, {
					hum = { NOTE.D3, 0.2 },
					over = { 0.7, 0.25, 0.15, 0.05 },
					air = { 900, 0.4, 1, 0.22 },
					low = { 200, 0.3 },
					turn = { 1.1, 0.1 },
					drive = 1.2,
					top = 2600,
				})
				local slow = kit:life(1, 4)
				local threads = kit:mix(
					{ kit:fm(NOTE.A3, 2, Kit.waver(0.6, 0.8, slow)), 0.5 },
					{ kit:fm(NOTE.D4 * 1.002, 1, Kit.waver(0.4, 0.8, kit:life(2, 7)), 0.3), 0.4 },
					{ kit:tone(NOTE.F4 * 0.998), 0.12 }
				)
				local shuttle = kit:ring(kit:low(kit:specks(5), 2400), kit:body("bell", NOTE.D5, 0.16, 0.45))
				kit:add(out, threads, 0.24)
				return kit:add(out, kit:full(shuttle), 0.3)
			end,
		},
		loopElectricHum = {
			use = "Electrolyzers: current through water",
			volume = 0.15,
			over = -1,
			make = function(kit)
				local out = Parts.works(kit, {
					hum = { NOTE.A2, 0.6 },
					over = { 0.5, 0.6, 0.15, 0.3, 0.08, 0.12 },
					air = { 1300, 0.3, 0.9, 0.14 },
					low = { 240, 0.3 },
					drive = 1.8,
					top = 2400,
				})
				return kit:add(out, kit:full(Parts.bubbles(kit, 22, 420, 1300, 0.02, 0.06)), 0.5)
			end,
		},
		loopExtract = {
			use = "Atmospheric concentrators, oxidizers and cyanogen: air is drawn in; an elude hovers with it too",
			volume = 0.15,
			over = 0,
			make = function(kit)
				local out = Parts.works(kit, {
					hum = { NOTE.A2, 0.12 },
					over = { 0.6, 0.35, 0.15 },
					air = { 620, 0.45, 0.55, 0.7 },
					low = { 230, 0.5 },
					turn = { 0.9, 0.12 },
					drive = 1.3,
					top = 2400,
				})
				local throat = kit:band(kit:noise(), Kit.waver(1250, 0.35, kit:life(1, 6)), 2.2)
				return kit:add(out, kit:full(throat), 0.4)
			end,
		},
		loopHum = {
			use = "Heaters, vents, turbines and thermal generators, some of them together",
			volume = 0.2,
			over = -1,
			make = function(kit)
				return Parts.works(kit, {
					hum = { NOTE.D2, 0.7 },
					over = { 0.9, 0.6, 0.25, 0.25, 0.08, 0.06 },
					air = { 400, 0.25, 0.6, 0.32 },
					low = { 170, 0.5 },
					turn = { 5.3, 0.06 },
					drive = 1.4,
					top = 1600,
				})
			end,
		},
		loopDifferential = {
			use = "Differential generators: a flame and a shaft",
			volume = 0.2,
			over = 1,
			make = function(kit)
				return Parts.works(kit, {
					hum = { NOTE.D2, 0.35 },
					over = { 0.5, 0.6, 0.3, 0.35, 0.2, 0.12, 0.1 },
					air = { 430, 0.35, 0.6, 0.6 },
					low = { 230, 0.7 },
					grains = { 16, 0.4 },
					body = { of = "bar", tone = 540, rings = 0.04, dull = 0.6 },
					turn = { 4.1, 0.14 },
					drive = 2,
					top = 2000,
				})
			end,
		},
		loopThoriumReactor = {
			use = "Thorium reactors: deep, and it counts",
			doubt = "whether its ticks are a counter or a fault in the loudspeaker",
			volume = 0.15,
			over = 3,
			make = function(kit)
				local out = Parts.works(kit, {
					hum = { NOTE.D2, 0.6 },
					over = { 1, 0.55, 0.45, 0.18, 0.16, 0.08 },
					air = { 330, 0.3, 0.6, 0.4 },
					low = { 120, 0.7 },
					turn = { 1.7, 0.08 },
					drive = 2.2,
					top = 1700,
				})
				-- A sour second beside the hum, and a counter's ticks.
				local sour = kit:fm(NOTE.D3 * 1.012, 1.5, Kit.waver(0.8, 0.7, kit:life(1, 4)))
				local ticks = kit:ring(kit:specks(6), { { 1500, 1, 0.012 }, { 2300, 0.5, 0.008 }, { 640, 0.8, 0.015 } })
				kit:add(out, sour, 0.2)
				return kit:add(out, kit:full(ticks), 1.3)
			end,
		},
		loopPulse = {
			use = "Impact reactors: a plasma that swells and sinks in its ring",
			volume = 0.1,
			over = 3,
			make = function(kit)
				local out = Parts.works(kit, {
					hum = { NOTE.D2, 0.4 },
					over = { 0.8, 0.4, 0.4, 0.2, 0.2, 0.1 },
					air = { 420, 0.5, 0.7, 0.5 },
					low = { 150, 0.6 },
					turn = { 2.3, 0.14 },
					drive = 2,
					top = 2200,
				})
				local one, other = kit:turns(0.62), kit:turns(1.04, 0.3)
				local ring = kit:fm(NOTE.A2, 1.5, function(seconds: number): number
					return 1.5 + 0.6 * one(seconds) + 0.5 * other(seconds)
				end)
				return kit:add(out, kit:low(ring, 1500), 0.4)
			end,
		},
		loopFlux = {
			use = "Flux reactors: a beam bent into a circle",
			volume = 0.15,
			over = 3,
			make = function(kit)
				local out = Parts.works(kit, {
					hum = { NOTE.D2, 0.35 },
					over = { 0.6, 0.6, 0.3, 0.35, 0.2 },
					air = { 700, 0.4, 0.8, 0.45 },
					low = { 170, 0.6 },
					turn = { 6.4, 0.1 },
					drive = 2.2,
					top = 2400,
				})
				local saws = kit:mix(
					{ kit:tone(NOTE.A2 * 0.997, "saw", 0.2), 0.5 },
					{ kit:tone(NOTE.A2 * 1.004, "saw", 0.7), 0.5 },
					{ kit:tone(NOTE.D3, "saw", 0.4), 0.3 }
				)
				return kit:add(out, kit:low(saws, Kit.waver(620, 0.6, kit:life(1, 6)), 1.4), 0.6)
			end,
		},
		loopBio = {
			use = "Neoplasia reactors: something grows in there, and breathes",
			doubt = "whether it lives, or is a drain",
			volume = 0.2,
			over = 2,
			make = function(kit)
				local out = Parts.works(kit, {
					hum = { NOTE.D2, 0.25 },
					over = { 0.9, 0.4, 0.1 },
					air = { 260, 0.5, 0.8, 0.6 },
					low = { 130, 0.8 },
					turn = { 0.7, 0.12 },
					drive = 1.8,
					top = 1500,
				})
				local slime = kit:band(kit:specks(240), Kit.waver(520, 0.5, kit:life(2, 9)), 1.2)
				kit:add(out, kit:full(Parts.bubbles(kit, 10, 95, 260, 0.08, 0.22)), 0.8)
				return kit:add(out, kit:full(kit:low(slime, 1500)), 0.45)
			end,
		},
		loopCultivator = {
			use = "Cultivators, a few together: water and spores",
			volume = 0.25,
			over = -1,
			make = function(kit)
				local out = Parts.works(kit, {
					hum = { NOTE.D3, 0.1 },
					over = { 0.7, 0.2, 0.06 },
					air = { 520, 0.3, 0.7, 0.4 },
					low = { 210, 0.5 },
					drive = 1.2,
					top = 1900,
				})
				return kit:add(out, kit:full(Parts.bubbles(kit, 15, 240, 760, 0.04, 0.1)), 0.5)
			end,
		},
		loopCircuit = {
			use = "Overdrive projectors: what is near runs faster",
			volume = 0.13,
			over = 0,
			make = function(kit)
				local out = Parts.works(kit, {
					hum = { NOTE.D3, 0.25 },
					over = { 0.6, 0.3, 0.25, 0.1, 0.08 },
					air = { 1000, 0.4, 1, 0.25 },
					low = { 210, 0.35 },
					turn = { 7.1, 0.12 },
					drive = 1.5,
					top = 2600,
				})
				-- Contacts that open and close, tuned.
				local contacts = kit:low(kit:specks(24), 2200)
				local tones =
					{ { NOTE.D4, 1, 0.09 }, { NOTE.A4, 0.7, 0.08 }, { NOTE.D5, 0.35, 0.06 }, { NOTE.F4, 0.4, 0.07 } }
				return kit:add(out, kit:full(kit:ring(contacts, tones)), 0.45)
			end,
		},
		loopRegen = {
			use = "Mend and regen projectors: warm, and always there",
			volume = 0.45,
			over = -1,
			make = function(kit)
				local out = Parts.works(kit, {
					hum = { NOTE.D3, 0.2 },
					over = { 0.8, 0.12 },
					air = { 760, 0.35, 0.8, 0.18 },
					low = { 200, 0.3 },
					drive = 1.1,
					top = 2000,
				})
				for _, tone in { NOTE.A3, NOTE.D4, NOTE.F3 } do
					local slow = kit:life(1, 4)
					local voice = kit:tone(tone * kit:random(0.998, 1.002), "triangle", kit:random(0, 1))
					kit:add(
						out,
						kit:shaped(voice, function(seconds: number): number
							return 0.6 + 0.4 * slow(seconds)
						end),
						0.2
					)
				end
				return out
			end,
		},
		loopShield = {
			use = "Force projectors, for as long as the shield stands",
			volume = 0.1,
			over = 0,
			make = function(kit)
				local out = Parts.works(kit, {
					hum = { NOTE.D2, 0.35 },
					over = { 0.7, 0.6, 0.45, 0.3, 0.1, 0.1 },
					air = { 1100, 0.5, 1.6, 0.35 },
					low = { 190, 0.35 },
					turn = { 3.2, 0.1 },
					drive = 1.4,
					top = 2400,
				})
				local skin = kit:fm(NOTE.A3, 1.003, Kit.waver(1.1, 0.7, kit:life(1, 5)))
				return kit:add(out, skin, 0.2)
			end,
		},
		loopUnitBuilding = {
			use = "Unit factories, assemblers and reconstructors at work",
			volume = 0.13,
			over = 1,
			make = function(kit)
				local out = Parts.works(kit, {
					hum = { NOTE.D2, 0.25 },
					over = { 0.6, 0.4, 0.35, 0.2, 0.1 },
					air = { 600, 0.35, 0.7, 0.4 },
					low = { 200, 0.45 },
					grains = { 8, 1.2 },
					body = { of = "plate", tone = 610, rings = 0.06, dull = 0.6 },
					turn = { 2.4, 0.12 },
					drive = 1.6,
					top = 2500,
				})
				-- An arm that moves, and a welder.
				local arm = kit:band(kit:tone(Kit.waver(NOTE.A3, 0.5, kit:life(2, 9)), "triangle"), 420, 0.8)
				local reach = kit:life(3, 8)
				kit:add(
					out,
					kit:shaped(arm, function(seconds: number): number
						return math.max(reach(seconds), 0)
					end),
					0.28
				)
				return kit:add(out, kit:low(kit:full(Parts.crackle(kit, 5, 1700, 0.09)), 3000), 0.45)
			end,
		},
		loopMineBeam = {
			use = "Drills that work by a laser, miners in the air, and turrets that spray without a pause",
			volume = 0.6,
			over = 3,
			make = function(kit)
				local out = Parts.works(kit, {
					hum = { NOTE.D3, 0.15 },
					over = { 0.5, 0.35, 0.2, 0.15 },
					air = { 1200, 0.35, 0.8, 0.3 },
					low = { 260, 0.35 },
					grains = { 60, 0.6 },
					body = { of = "stone", tone = 820, rings = 0.02, dull = 0.7 },
					drive = 1.6,
					top = 2700,
				})
				local thread = kit:mix(
					{ kit:fm(NOTE.D4, 1.004, Kit.waver(0.9, 0.6, kit:life(1, 5))), 0.6 },
					{ kit:fm(NOTE.A3, 2, Kit.waver(0.5, 0.6, kit:life(3, 11)), 0.4), 0.5 }
				)
				return kit:add(out, thread, 0.26)
			end,
		},
		loopCutter = {
			use = "A plasma cutter. Nothing plays it yet",
			volume = 0.15,
			over = 1,
			make = function(kit)
				return Parts.works(kit, {
					hum = { NOTE.A2, 0.25 },
					over = { 0.4, 0.4, 0.3, 0.25, 0.2 },
					air = { 1500, 0.3, 0.8, 0.5 },
					low = { 230, 0.4 },
					grains = { 180, 0.6 },
					body = { of = "plate", tone = 980, rings = 0.02, dull = 0.6 },
					drive = 2,
					top = 3000,
				})
			end,
		},
		loopCombustion = {
			use = "A burner. Nothing plays it yet",
			volume = 0.2,
			over = 0,
			make = function(kit)
				return Parts.works(kit, {
					hum = { NOTE.D2, 0.25 },
					over = { 0.6, 0.4, 0.2 },
					air = { 420, 0.45, 0.6, 0.75 },
					low = { 240, 0.85 },
					grains = { 11, 0.5 },
					body = { of = "stone", tone = 560, rings = 0.03, dull = 0.7 },
					turn = { 6.7, 0.1 },
					drive = 1.7,
					top = 1800,
				})
			end,
		},
		loopSteam = {
			use = "A boiler that leaks. Nothing plays it yet",
			volume = 0.2,
			over = 0,
			make = function(kit)
				local out = Parts.works(kit, {
					hum = { NOTE.A2, 0.2 },
					over = { 0.5, 0.3, 0.1 },
					air = { 1100, 0.4, 0.6, 0.6 },
					low = { 200, 0.6 },
					grains = { 5, 0.45 },
					body = { of = "bar", tone = 420, rings = 0.08, dull = 0.6 },
					drive = 1.4,
					top = 2800,
				})
				local leak = kit:life(3, 11)
				local jet = kit:shaped(kit:band(kit:noise(), 2100, 1.2), function(seconds: number): number
					return 0.25 + 0.2 * leak(seconds)
				end)
				return kit:add(out, jet, 0.9)
			end,
		},
		drillCharge = {
			use = "A burst drill gathers itself for the next strike, louder and louder: the port does that",
			volume = 0.3,
			over = 1,
			make = function(kit)
				return Parts.works(kit, {
					hum = { NOTE.A2, 0.4 },
					over = { 0.6, 0.45, 0.35, 0.25, 0.15 },
					air = { 640, 0.3, 0.8, 0.5 },
					low = { 190, 0.55 },
					grains = { 40, 0.5 },
					body = { of = "stone", tone = 540, rings = 0.03, dull = 0.7 },
					turn = { 9.3, 0.18 },
					drive = 2,
					top = 2300,
				})
			end,
		},
	},
}

return family
