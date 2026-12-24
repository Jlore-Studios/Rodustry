--!strict
--!native
--!optimize 2
-- Rodustry: original file (GPL-3.0).
-- Three moments of the game, thirty seconds each, mixed as the port mixes them: at the volumes and pitches that its content
-- asks for, as often as its guns reload, quieter with the distance (Sound.calcFalloff: whole within 16 tiles of the middle
-- of the screen, then with its square), to the side that it is on, and no sound twice within 16 milliseconds.
--
-- A sound that isn't made is left out.
local Kit = require("./Kit")

local Scenes = {}

Scenes.SECONDS = 30

local RATE = Kit.RATE

-- Where something is: tiles from the middle of the screen, to the right and up.
type Place = { number }

-- The screen's half width, in tiles.
local HALF = 32

export type Stage = {
	kit: Kit.Kit,
	-- One sound, once.
	play: (name: string, at: number, place: Place, volume: number?, pitch: number?) -> (),
	-- One again and again, every so many seconds, at a pitch between two.
	fire: (
		name: string,
		from: number,
		to: number,
		every: number,
		place: Place,
		low: number,
		high: number,
		volume: number?
	) -> (),
	-- A loop, which comes up and goes away within a third of a second.
	loop: (name: string, from: number, to: number, place: Place, volume: number) -> (),
}

export type Scene = { file: string, title: string, about: string, script: (stage: Stage) -> () }

local list: { Scene } = {
	{
		file = "quiet",
		title = "A quiet base",
		about = "Drills, belts and smelters run. The player lays a row of belts and a turret, daggers walk past, a unit is done.",
		script = function(stage)
			local play, fire, loop = stage.play, stage.fire, stage.loop
			loop("loopConveyor", 0, 30, { 0, 0 }, 0.16)
			loop("loopDrill", 0, 30, { -8, 4 }, 0.2)
			loop("loopSmelter", 0, 30, { 9, -3 }, 0.21)
			loop("loopUnitBuilding", 0, 19.5, { 14, 5 }, 0.09)
			loop("wind", 0, 30, { 0, 0 }, 0.25)
			-- The player opens a menu and picks a belt.
			play("uiButton", 1.5, { 0, 0 })
			play("uiButton", 2.3, { 0, 0 })
			loop("loopBuild", 3, 9, { 4, 0 }, 1)
			for i = 0, 11 do
				play("blockPlace1", 3.4 + i * 0.42, { 2 + i, 0 }, 1, 1 + i / 30 * 1.9)
			end
			play("uiButton", 9.8, { 0, 0 })
			loop("loopBuild", 10.4, 13.2, { 6, 3 }, 1)
			play("blockPlace2", 13.2, { 6, 3 })
			play("click", 14.1, { 6, 3 })
			play("rockBreak", 15, { 3, 6 })
			play("blockBreak1", 15.8, { 3, 5 }, 1, 1)
			play("blockBreak1", 16.2, { 4, 5 }, 1, 0.987)
			play("blockBreak2", 16.7, { 5, 5 }, 1, 0.973)
			-- Two daggers and a mace on their round.
			for i = 0, 2 do
				for step = 0, 24 do
					play(
						"mechStepSmall",
						8 + i * 0.21 + step * 0.52,
						{ -26 + step * 1.6 + i * 2, -8 },
						0.45,
						stage.kit:random(0.9, 1.1)
					)
				end
			end
			play("unitCreate", 19.5, { 14, 5 })
			play("door", 22, { -5, -2 })
			play("uiNotify", 23.5, { 0, 0 })
			loop("loopMineBeam", 21, 28, { -6, 7 }, 0.6)
			play("uiButton", 25, { 0, 0 })
			play("uiBack", 26.6, { 0, 0 })
			fire("blockHeal", 20.5, 27, 1.7, { 8, 2 }, 0.9, 1.1, 0.9)
		end,
	},
	{
		file = "wave",
		title = "A wave",
		about = "The horn, then daggers and flares against duos, hails, a scatter, a salvo and an arc. A few blocks are lost.",
		script = function(stage)
			local play, fire, loop = stage.play, stage.fire, stage.loop
			local kit = stage.kit
			loop("loopConveyor", 0, 30, { 0, 0 }, 0.16)
			loop("loopDrill", 0, 30, { -8, 4 }, 0.2)
			loop("loopSmelter", 0, 30, { 9, -3 }, 0.21)
			play("waveSpawn", 1, { 0, 0 })
			for i = 0, 5 do
				for step = 0, 40 do
					play(
						"mechStepSmall",
						4 + i * 0.13 + step * 0.52,
						{ 34 - step * 0.5, -6 + i * 2 },
						0.4,
						kit:random(0.9, 1.1)
					)
				end
			end
			-- The turrets.
			for i = 0, 5 do
				fire("shootDuo", 7 + i * 0.09, 25 - i * 0.6, 0.333, { 4 + i, -5 + i * 2 }, 0.9, 1.1)
			end
			for i = 0, 1 do
				fire("shootArtillerySmall", 7.5 + i * 0.4, 24, 1, { 2, -2 + i * 3 }, 0.9, 1.1)
				fire("explosionArtillery", 8.4 + i * 0.4, 25, 1, { 17 + i, i }, 0.9, 1.1)
			end
			fire("shootArc", 10, 22, 0.583, { 7, 2 }, 0.9, 1.1)
			fire("shootFlame", 14, 21, 0.1, { 8, -3 }, 0.9, 1.1)
			for burst = 0, 13 do
				for shot = 0, 3 do
					play("shootSalvo", 11 + burst * 0.85 + shot * 0.05, { 5, 6 }, 1, kit:random(0.9, 1.1))
				end
			end
			-- The daggers and the novas shoot back.
			for i = 0, 5 do
				fire("shoot", 9 + i * 0.17, 23 - i * 2, 0.433, { 16 + i, -6 + i * 2 }, 0.8, 1)
			end
			fire("shootLaser", 9.4, 22, 0.5, { 18, 3 }, 0.8, 1)
			-- Flares, and what the scatter does about them.
			loop("loopThruster", 11, 20, { 6, 8 }, 0.2)
			fire("shootScatter", 11, 19.5, 0.3, { 1, 5 }, 0.9, 1.1)
			fire("shoot", 12, 19, 0.6, { 5, 9 }, 0.8, 1)
			for _, at in { 14.2, 17.1, 19.8 } do
				play("unitExplode1", at, { 6, 9 }, 0.7)
				play("wreckFall", at + 0.7, { 7, 6 }, 0.7)
			end
			for _, at in { 13.5, 16.2, 18.9, 20.7, 22.4, 24.6 } do
				play("unitExplode1", at, { 15, kit:random(-6, 6) })
			end
			play("blockExplode1", 15.3, { 9, 0 }, 1, 1.05)
			play("blockExplode1Alt", 17.8, { 9, 1 }, 1, 0.95)
			play("blockExplode2", 19.2, { 9, 3 })
			fire("shootAlpha", 9, 24, 0.283, { 0, 0 }, 0.8, 1)
			play("blockRepair", 26.8, { 9, 0 }, 1, 1)
			play("blockRepair", 27.4, { 9, 1 }, 1, 1.06)
			loop("loopBuild", 26.2, 29, { 9, 1 }, 1)
			play("blockPlace2", 28.9, { 9, 3 })
		end,
	},
	{
		file = "boss",
		title = "A boss",
		about = "A scepter and what comes with it, against a late base: ripples, cyclones, lancers, a meltdown. It dies at 25 seconds.",
		script = function(stage)
			local play, fire, loop = stage.play, stage.fire, stage.loop
			local kit = stage.kit
			loop("loopConveyor", 0, 30, { 0, 0 }, 0.16)
			loop("loopSmelter", 0, 30, { 9, -3 }, 0.21)
			loop("loopThoriumReactor", 0, 30, { -9, -6 }, 0.11)
			loop("loopShield", 0, 23, { 4, 0 }, 0.1)
			for step = 0, 24 do
				play("mechStep", 0.4 + step * 0.98, { 30 - step * 0.6, 0 }, 0.35, kit:random(0.8, 1))
			end
			for i = 0, 3 do
				for step = 0, 40 do
					play(
						"mechStepSmall",
						1 + i * 0.13 + step * 0.52,
						{ 34 - step * 0.5, -6 + i * 4 },
						0.5,
						kit:random(0.7, 0.9)
					)
				end
			end
			-- It shoots.
			fire("shootScepter", 6, 25, 0.75, { 20, 0 }, 0.8, 1, 0.95)
			fire("shootScepterSecondary", 6.2, 25, 0.2, { 20, 1 }, 0.8, 1)
			fire("shieldHit", 6.4, 22.9, 0.13, { 9, 0 }, 0.9, 1.1, 0.12)
			play("shieldBreak", 23, { 4, 0 })
			for i = 0, 1 do
				fire("shootArtillery", 7 + i * 0.5, 22, 1, { 22, -5 + i * 10 }, 0.8, 1)
				fire("explosionArtillery", 8 + i * 0.5, 23, 1, { 8, -5 + i * 10 }, 0.9, 1.1)
			end
			-- The base does too.
			for i = 0, 1 do
				fire("shootRipple", 5 + i, 24.5, 2, { 1, -6 + i * 9 }, 0.9, 1.1)
				for volley = 0, 8 do
					for shell = 0, 3 do
						play(
							"explosionArtillery",
							6.1 + i + volley * 2 + shell * 0.06,
							{ 19, kit:random(-3, 3) },
							1,
							kit:random(0.9, 1.1)
						)
					end
				end
			end
			fire("shootCyclone", 7, 25, 0.167, { 5, 4 }, 0.9, 1.1)
			fire("explosion", 7.3, 25, 0.21, { 18, 1 }, 0.9, 1.1, 0.8)
			for i = 0, 1 do
				fire("chargeLancer", 6 + i * 0.6, 24, 1.34, { 6, -3 - i * 2 }, 0.9, 1.1)
				fire("shootLancer", 6.67 + i * 0.6, 24.6, 1.34, { 6, -3 - i * 2 }, 0.9, 1.1)
			end
			for _, at in { 10, 17.5 } do
				play("shootMeltdown", at, { 2, 1 })
				loop("beamMeltdown", at, at + 3.8, { 2, 1 }, 2)
			end
			fire("shootMissile", 8, 24, 0.29, { 3, 7 }, 0.9, 1.1)
			play("blockExplode2", 12, { 9, 2 })
			play("blockExplode2Alt", 14.6, { 9, -2 })
			play("blockExplode3", 19, { 8, 0 })
			play("blockExplodeFlammable", 21, { 9, 1 })
			play("unitExplode2", 13.2, { 18, 4 })
			play("unitExplode2", 18.3, { 18, -4 })
			-- And dies.
			play("unitExplode3", 25, { 15, 0 })
			play("uiNotify", 28.5, { 0, 0 })
		end,
	},
}
Scenes.list = list

export type Mixed = { left: { number }, right: { number }, missing: { string } }

-- Mixes a scene from the samples that `samples` gives by name, or nil for one that isn't made.
function Scenes.mix(scene: Scene, samples: (name: string) -> { number }?): Mixed
	local n = Scenes.SECONDS * RATE
	local left, right = table.create(n, 0), table.create(n, 0)
	local kit = Kit.new("scene " .. scene.file, 1, false)
	local missing, known, last = {}, {}, {}

	-- The sound's samples with a volume and a pitch, from a second on; for a loop until another, else once.
	local function put(name: string, at: number, place: Place, volume: number, pitch: number, untilSecond: number?)
		local signal = samples(name)
		if signal == nil then
			if not known[name] then
				known[name] = true
				table.insert(missing, name)
			end
			return
		end
		local square = place[1] * place[1] + place[2] * place[2]
		local size = volume * math.min(250 / math.max(square, 1), 1)
		if size < 0.005 and untilSecond == nil then
			return
		end
		local pan = math.clamp(place[1] / HALF, -0.9, 0.9)
		local toLeft = size * Kit.sine((1 - pan) / 8) * 1.4142135623730951
		local toRight = size * Kit.sine((1 + pan) / 8) * 1.4142135623730951
		local long = #signal
		local from = math.floor(at * RATE)
		local to = if untilSecond ~= nil
			then math.min(math.floor(untilSecond * RATE), n)
			else math.min(from + math.floor((long - 2) / pitch), n)
		local fade = RATE / 3
		for i = from, to - 1 do
			local where = (i - from) * pitch
			local whole = math.floor(where)
			local t = where - whole
			local a, b
			if untilSecond ~= nil then
				a, b = signal[whole % long + 1], signal[(whole + 1) % long + 1]
			else
				a, b = signal[whole + 1], signal[whole + 2]
			end
			local value = a + (b - a) * t
			if untilSecond ~= nil then
				value *= math.min((i - from) / fade, (to - i) / fade, 1)
			end
			left[i + 1] += value * toLeft
			right[i + 1] += value * toRight
		end
	end

	type Event = { name: string, at: number, place: Place, volume: number, pitch: number, order: number }
	local events: { Event } = {}
	local function play(name: string, at: number, place: Place, volume: number?, pitch: number?)
		table.insert(events, {
			name = name,
			at = at,
			place = place,
			volume = volume or 1,
			pitch = pitch or 1,
			order = #events,
		})
	end
	scene.script({
		kit = kit,
		play = play,
		fire = function(name, from, to, every, place, low, high, volume)
			local at = from
			while at < to do
				play(name, at, place, volume, kit:random(low, high))
				at += every
			end
		end,
		loop = function(name, from, to, place, volume)
			put(name, from, place, volume, 1, to)
		end,
	})
	table.sort(events, function(a, b)
		return if a.at ~= b.at then a.at < b.at else a.order < b.order
	end)
	for _, event in events do
		-- As Sound.play does: one within 16 milliseconds of the one before isn't played.
		local before = last[event.name]
		if (before == nil or event.at - before >= 0.016) and event.at < Scenes.SECONDS then
			last[event.name] = event.at
			put(event.name, event.at, event.place, event.volume, event.pitch)
		end
	end
	table.sort(missing)
	return { left = left, right = right, missing = missing }
end

return Scenes
