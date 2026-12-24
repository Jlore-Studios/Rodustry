--!strict
-- Rodustry: original file (GPL-3.0).
-- Explosions, by size: a small one is a knock with dust, a large one a wall that rolls away over the ground.
local Family = require("../Family")
local Kit = require("../Kit")
local Parts = require("../Parts")

local family: Family.Family = {
	title = "Explosions",
	loudness = -24,
	within = 7,
	sounds = {
		explosion = {
			use = "Where a missile or a bomb hits, many a second in a fight",
			volume = 1,
			over = -2.5,
			make = function(kit)
				return Parts.blast(kit, { size = 0.22, fall = 0.8, crack = 0.8, debris = 0.7 })
			end,
		},
		explosionArtillery = {
			use = "Where a shell comes down",
			volume = 1,
			over = -2,
			make = function(kit)
				return Parts.blast(
					kit,
					{ size = 0.2, fall = 0.72, crack = 0.55, ground = 1.35, debris = 1.2, pitch = 700 }
				)
			end,
		},
		blockExplode1 = {
			use = "A small block is destroyed (one of two, by chance)",
			volume = 1,
			over = -2.5,
			make = function(kit)
				return Parts.blast(kit, { size = 0.16, fall = 0.75, debris = 1.5, of = "plate", pitch = 620 })
			end,
		},
		blockExplode1Alt = {
			use = "The other of the two",
			volume = 1,
			over = -2.5,
			make = function(kit)
				return Parts.blast(
					kit,
					{ size = 0.2, fall = 0.82, crack = 0.8, debris = 1.5, of = "plate", pitch = 500 }
				)
			end,
		},
		blockExplode2 = {
			use = "A block of two tiles is destroyed (one of two, by chance)",
			volume = 1,
			over = -1,
			make = function(kit)
				return Parts.blast(kit, { size = 0.38, fall = 1.2, debris = 1.4, of = "plate", pitch = 430 })
			end,
		},
		blockExplode2Alt = {
			use = "The other of the two",
			volume = 1,
			over = -1,
			make = function(kit)
				return Parts.blast(
					kit,
					{ size = 0.42, fall = 1.35, crack = 0.8, debris = 1.4, of = "plate", pitch = 360 }
				)
			end,
		},
		unitExplode1 = {
			use = "A small unit dies",
			volume = 1,
			over = -2.5,
			make = function(kit)
				return Parts.blast(kit, { size = 0.2, fall = 0.75, crack = 1.2, debris = 1, of = "bar", pitch = 900 })
			end,
		},
		unitExplode2 = {
			use = "A unit of middling size dies",
			volume = 1,
			over = 0,
			make = function(kit)
				return Parts.blast(kit, { size = 0.5, fall = 1.7, crack = 1.1, debris = 1.1, of = "bar", pitch = 560 })
			end,
		},
		wreckFall = {
			use = "What is left of an aircraft hits the ground",
			volume = 1,
			over = -4,
			make = function(kit)
				local out = Parts.knock(kit, {
					thump = { 130, 48, 0.12, 0.45 },
					body = { of = "plate", tone = 210, rings = 0.35, dull = 0.8 },
					ringing = 0.55,
					touch = 0.012,
					dust = 0.5,
					settle = 0.45,
					top = 3200,
				})
				-- It turns over once.
				kit:add(
					out,
					Parts.knock(kit, {
						thump = { 110, 55, 0.08, 0.25 },
						body = { of = "plate", tone = 265, rings = 0.25, dull = 0.8 },
						ringing = 0.55,
						touch = 0.01,
						dust = 0.3,
						settle = 0.3,
						top = 2800,
						at = 0.24,
					}),
					0.45
				)
				return kit:room(kit:driven(out, 1.8), 0.4, 0.35)
			end,
		},
		blockExplode3 = {
			use = "A block of three tiles or more is destroyed",
			volume = 1,
			over = 1,
			make = function(kit)
				return Parts.blast(kit, { size = 0.62, fall = 2, debris = 1.4, of = "plate", pitch = 280 })
			end,
		},
		blockExplodeWall = {
			use = "A large wall is destroyed",
			volume = 1,
			over = -1.5,
			make = function(kit)
				return Parts.blast(
					kit,
					{ size = 0.3, fall = 0.95, crack = 0.6, ground = 1.2, debris = 2, of = "stone", pitch = 420 }
				)
			end,
		},
		blockExplodeExplosiveAlt = {
			use = "What a destroyed block held goes up: blast compound (one of two, by chance; upstream's other may be used)",
			volume = 1,
			over = 3,
			make = function(kit)
				local out =
					Parts.blast(kit, { size = 0.8, fall = 3, crack = 1.1, debris = 1.2, of = "plate", pitch = 300 })
				-- A second one, that the first has set off.
				local second = Parts.blast(kit, { size = 0.45, fall = 1.4, debris = 0.8, of = "plate", pitch = 420 })
				return kit:add(out, second, 0.5, 0.21)
			end,
		},
		blockExplodeFlammable = {
			use = "What a destroyed block held burns: coal, spores, oil",
			volume = 1,
			over = 1,
			make = function(kit)
				local out =
					Parts.blast(kit, { size = 0.5, fall = 1.4, crack = 0.5, debris = 0.6, of = "plate", pitch = 380 })
				-- A ball of fire that opens after it.
				local fire = kit:band(kit:noise(), Kit.glide({ 0, 260 }, { 0.35, 780 }, { 2, 200 }), 0.6)
				local flutter = kit:low(kit:noise(), 17, 0.7)
				for i = 1, kit.n do
					fire[i] *= 1 + Kit.soft(flutter[i] * 20) * 0.45
				end
				local shape = Kit.glide({ 0, 0.03 }, { 0.28, 1 }, { 1, 0.35 }, { 2.2, 0.002 })
				return kit:add(out, kit:full(kit:shaped(fire, shape)), 0.6)
			end,
		},
		blockExplodeElectric = {
			use = "What a destroyed block held discharges: a battery, a node",
			volume = 1,
			over = 1,
			make = function(kit)
				local out = Parts.blast(kit, { size = 0.45, fall = 1.5, debris = 0.5, of = "plate", pitch = 520 })
				local sparks = Parts.crackle(kit, 48, Kit.glide({ 0, 2900 }, { 2, 1200 }), 0.06)
				return kit:add(out, kit:full(kit:shaped(sparks, Kit.hit(0.004, 2.1))), 0.5)
			end,
		},
		blockExplodeElectricBig = {
			use = "A great deal of power discharges",
			volume = 1,
			over = 4,
			make = function(kit)
				local out =
					Parts.blast(kit, { size = 0.78, fall = 2.2, crack = 1.2, debris = 0.5, of = "plate", pitch = 420 })
				local sparks = Parts.crackle(kit, 60, Kit.glide({ 0, 2600 }, { 2.4, 900 }), 0.08)
				return kit:add(out, kit:full(kit:shaped(sparks, Kit.hit(0.004, 2.4))), 0.5)
			end,
		},
		explosionDull = {
			use = "Where shells of the vanquish and the walkers of Erekir land; the precept's own gun",
			volume = 1,
			over = -0.5,
			make = function(kit)
				return Parts.blast(kit, { size = 0.42, fall = 1.3, crack = 0.15, ground = 1.3, debris = 0.5 })
			end,
		},
		explosionTitan = {
			use = "Where the titan's shell comes down",
			volume = 1,
			over = 2,
			make = function(kit)
				return Parts.blast(
					kit,
					{ size = 0.55, fall = 1.35, crack = 0.8, ground = 1.2, debris = 1.2, pitch = 480 }
				)
			end,
		},
		explosionMissile = {
			use = "The scathe's missile hits",
			volume = 1,
			over = 4,
			make = function(kit)
				return Parts.blast(kit, { size = 0.68, fall = 1.5, crack = 1.2, debris = 1, of = "bar", pitch = 420 })
			end,
		},
		explosionObviate = {
			use = "The obviate's own gun, which throws a ball that bursts into lightning",
			volume = 1,
			over = 1,
			make = function(kit)
				local out = Parts.blast(kit, { size = 0.5, fall = 1.6, crack = 0.4, debris = 0 })
				local glow = kit:fm(Kit.glide({ 0, 260 }, { 0.9, 70 }), 1.5, 2.4)
				return kit:add(out, kit:shaped(glow, Kit.hit(0.004, 1.5)), 0.35)
			end,
		},
		explosionCrawler = {
			use = "A crawler blows itself up",
			volume = 0.4,
			over = -1.5,
			make = function(kit)
				return Parts.blast(kit, { size = 0.34, fall = 1.1, crack = 1.1, debris = 1, of = "stone", pitch = 760 })
			end,
		},
		explosionArtilleryShock = {
			use = "Where a shell of the arkyid or a ball of the obviate lands, and throws lightning",
			volume = 1,
			over = -0.5,
			make = function(kit)
				local out = Parts.blast(kit, { size = 0.32, fall = 1, crack = 0.6, debris = 0.4 })
				local sparks = Parts.crackle(kit, 60, Kit.glide({ 0, 2400 }, { 1, 1100 }), 0.045)
				return kit:add(out, kit:full(kit:shaped(sparks, Kit.hit(0.004, 1.05))), 0.42)
			end,
		},
		explosionArtilleryShockBig = {
			use = "Where the toxopid's great shell lands",
			volume = 1,
			over = 3,
			make = function(kit)
				local out = Parts.blast(kit, { size = 0.6, fall = 1.7, crack = 0.8, debris = 0.6 })
				local sparks = Parts.crackle(kit, 55, Kit.glide({ 0, 2200 }, { 1.6, 900 }), 0.07)
				return kit:add(out, kit:full(kit:shaped(sparks, Kit.hit(0.004, 1.7))), 0.42)
			end,
		},
		explosionPlasmaSmall = {
			use = "Where the retusa's torpedo goes off, and small plasma",
			volume = 1,
			over = -1,
			make = function(kit)
				local out = Parts.blast(kit, { size = 0.3, fall = 1, crack = 0.5, debris = 0 })
				local glow = kit:fm(Kit.glide({ 0, 520 }, { 0.6, 130 }), 1.5, 2.2)
				return kit:add(out, kit:shaped(glow, Kit.hit(0.004, 1.1)), 0.32)
			end,
		},
		explosionCleroi = {
			use = "Where the cleroi's bolt goes out",
			volume = 1,
			over = -4,
			make = function(kit)
				local out = Parts.blast(kit, { size = 0.12, fall = 0.6, crack = 0.5, debris = 0 })
				local glow = kit:fm(Kit.glide({ 0, 640 }, { 0.35, 196 }), 1.5, 1.8)
				return kit:add(out, kit:shaped(glow, Kit.hit(0.004, 0.55)), 0.3)
			end,
		},
		explosionQuad = {
			use = "Where the quad's ball of plasma lands, which mends as it breaks",
			volume = 0.9,
			over = 1,
			make = function(kit)
				local out = Parts.blast(kit, { size = 0.46, fall = 1.15, crack = 0.4, debris = 0 })
				local glow = kit:fm(Kit.glide({ 0, 440 }, { 0.7, 98 }), 1, 2)
				return kit:add(out, kit:shaped(glow, Kit.hit(0.004, 1.15)), 0.4)
			end,
		},
		explosionAfflict = {
			use = "Where the afflict's ball of plasma bursts",
			volume = 1,
			over = 0.5,
			make = function(kit)
				local out = Parts.blast(kit, { size = 0.45, fall = 1.35, crack = 0.4, debris = 0 })
				local glow = kit:fm(Kit.glide({ 0, 310 }, { 0.8, 65 }), 1.41, 3)
				return kit:add(out, kit:shaped(glow, Kit.hit(0.004, 1.4)), 0.4)
			end,
		},
		explosionNavanax = {
			use = "Where the navanax's shot stops machines",
			volume = 1,
			over = 2,
			make = function(kit)
				local out = Parts.blast(kit, { size = 0.55, fall = 1.4, crack = 0.6, debris = 0 })
				local glow = kit:fm(Kit.glide({ 0, 780 }, { 0.9, 62 }), 1.41, 3.4)
				kit:add(out, kit:shaped(glow, Kit.hit(0.004, 1.3)), 0.32)
				local sparks = Parts.crackle(kit, 42, 1700, 0.07)
				return kit:add(out, kit:full(kit:shaped(sparks, Kit.hit(0.05, 1.6))), 0.3)
			end,
		},
		shockBullet = {
			use = "A bolt of the scepter goes out in lightning",
			volume = 1,
			over = -4,
			make = function(kit)
				local needles = Parts.crackle(kit, 70, Kit.glide({ 0, 2700 }, { 0.5, 1300 }), 0.035)
				local out = kit:mix(
					{ kit:full(kit:shaped(needles, Kit.hit(0.002, 0.6))), 0.6 },
					{ Parts.burst(kit, 2200, 400, 0.07, 0.2), 0.5 },
					{ Parts.thump(kit, 170, 70, 0.07, 0.2), 0.5 }
				)
				return kit:room(kit:low(kit:driven(out, 2), 3800, 0.6), 0.25, 0.4)
			end,
		},
		unitExplode3 = {
			use = "A great unit dies",
			volume = 1,
			over = 5,
			make = function(kit)
				local out =
					Parts.blast(kit, { size = 0.8, fall = 3, crack = 1.2, debris = 1.3, of = "bar", pitch = 330 })
				-- Its belly follows.
				local second =
					Parts.blast(kit, { size = 0.55, fall = 1.9, crack = 0.8, debris = 1, of = "plate", pitch = 300 })
				return kit:add(out, second, 0.6, 0.34)
			end,
		},
		wreckFallBig = {
			use = "What is left of a large aircraft hits the ground",
			volume = 1,
			over = -1,
			make = function(kit)
				local out = Parts.knock(kit, {
					thump = { 105, 36, 0.18, 0.7 },
					body = { of = "plate", tone = 128, rings = 0.6, dull = 0.82 },
					ringing = 0.55,
					touch = 0.02,
					dust = 0.6,
					settle = 0.8,
					top = 3000,
				})
				kit:add(
					out,
					Parts.knock(kit, {
						thump = { 90, 42, 0.12, 0.4 },
						body = { of = "plate", tone = 171, rings = 0.4, dull = 0.82 },
						ringing = 0.55,
						touch = 0.016,
						dust = 0.4,
						settle = 0.5,
						top = 2800,
						at = 0.37,
					}),
					0.5
				)
				return kit:room(kit:driven(out, 2.2), 0.65, 0.4)
			end,
		},
		explosionReactor = {
			use = "A thorium reactor goes up: the whole base hears it",
			doubt = "whether it is the greatest thing in the game, and still not noise",
			volume = 1,
			over = 7,
			make = function(kit)
				local out = Parts.blast(kit, { size = 1, fall = 6, crack = 1.3, debris = 1, of = "plate", pitch = 210 })
				-- The ground goes on for as long as the cloud climbs.
				local cloud = kit:low(kit:noise(), Kit.glide({ 0, 90 }, { 1.2, 330 }, { 7, 70 }), 0.8)
				local roll = kit:low(kit:noise(), 5, 0.7)
				for i = 1, kit.n do
					cloud[i] *= 1 + Kit.soft(roll[i] * 40) * 0.4
				end
				local shape = Kit.glide({ 0, 0.02 }, { 0.9, 1 }, { 3, 0.4 }, { 7.3, 0.001 })
				return kit:add(out, kit:full(kit:shaped(cloud, shape)), 0.55)
			end,
		},
		explosionReactor2 = {
			use = "An impact reactor or a flux reactor goes up",
			volume = 1,
			over = 6,
			make = function(kit)
				local out =
					Parts.blast(kit, { size = 0.92, fall = 3, crack = 1.2, debris = 0.6, of = "plate", pitch = 260 })
				local glow = kit:fm(Kit.glide({ 0, 240 }, { 1.6, 41 }), 1.41, 3.5)
				return kit:add(out, kit:shaped(glow, Kit.hit(0.004, 2.8)), 0.4)
			end,
		},
		explosionReactorNeoplasm = {
			use = "A neoplasia reactor bursts, and what grew in it spreads",
			volume = 1,
			over = 5,
			make = function(kit)
				local out = Parts.blast(kit, { size = 0.85, fall = 2.8, crack = 0.5, ground = 1.2, debris = 0 })
				-- Wet: it falls in lumps.
				local lumps = kit:silence()
				for _ = 1, 26 do
					local at = 0.12 + kit:random(0, 1) * kit:random(0, 1) * 2.9
					local tone = kit:random(110, 300)
					local lump = kit:tone(Kit.glide({ at, tone * 1.6 }, { at + 0.07, tone * 0.8 }))
					kit:add(lumps, kit:shaped(lump, Kit.hit(0.006, kit:random(0.08, 0.16), at)), kit:random(0.2, 0.7))
				end
				local slime = kit:band(kit:specks(Kit.glide({ 0, 900 }, { 3, 40 })), 640, 1.4)
				return kit:mix(
					{ out, 1 },
					{ kit:room(lumps, 0.6, 0.4), 0.3 },
					{ kit:full(kit:shaped(slime, Kit.hit(0.1, 3))), 0.3 }
				)
			end,
		},
		explosionCore = {
			use = "A core is lost",
			volume = 1.6,
			over = 6.5,
			make = function(kit)
				local out =
					Parts.blast(kit, { size = 0.95, fall = 4, crack = 1.3, debris = 1.5, of = "plate", pitch = 230 })
				-- Two more behind it, and its beams give way.
				kit:add(
					out,
					Parts.blast(kit, { size = 0.6, fall = 2, debris = 1.2, of = "plate", pitch = 330 }),
					0.6,
					0.42
				)
				kit:add(
					out,
					Parts.blast(kit, { size = 0.7, fall = 2.4, debris = 1, of = "plate", pitch = 260 }),
					0.55,
					0.95
				)
				local beams = kit:ring(
					kit:shaped(kit:specks(9), Kit.line({ 0.3, 0 }, { 0.7, 1 }, { 3.6, 0 })),
					kit:body("bar", 74, 0.8, 0.75)
				)
				return kit:add(out, kit:full(kit:low(beams, 1500)), 0.25)
			end,
		},
	},
}

return family
