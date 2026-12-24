--!strict
-- Rodustry: original file (GPL-3.0).
-- How even a client's frames are to look at, for tools/play/client's measure: where each unit was shown in each frame of Roblox's, and
-- the camera, beside where it should have been.
--
--   evenness.begin()
--   evenness.frame(seconds, sprites, own, eye, behind)   what is on the screen now, so many seconds after the last frame. behind: how
--                                                late that is shown, in seconds, if anything is
--   evenness.truth(places)                       where the server has the units now, by id
--   evenness.finish(pixels)                      prints it. pixels: how many a world unit is
--
-- Even: a unit that goes at one speed is on a line over the time, however long each frame took. So this is how far each is from the
-- line that is nearest to where it was WINDOW seconds before and after. What waits in one frame and leaps in the next is off it.
-- Late: how far it is from where the server has it just then. The snapshots' way and upstream's own gliding are in that too.
local stats = require("../../bench/stats")

local evenness = {}

local WINDOW = 0.15

type Track = { t: { number }, x: { number }, y: { number } }

local tracks: { [string]: Track } = {}
local now = 0
local last: { [string]: { number } } = {}
local late: { number } = {}
local listening = false
-- How late it was shown in each frame, and in how many of them it waited for the game's next places.
local behinds: { number } = {}
local waits = 0

function evenness.begin()
	tracks, late, last, now, listening = {}, {}, {}, 0, true
	behinds, waits = {}, 0
end

local function put(name: string, x: number, y: number)
	local track = tracks[name]
	if track == nil then
		track = { t = {}, x = {}, y = {} }
		tracks[name] = track
	end
	table.insert(track.t, now)
	table.insert(track.x, x)
	table.insert(track.y, y)
	last[name] = { x, y }
end

-- sprites is the world's SpriteFrame, which knows where it shows what each entity owns.
function evenness.frame(seconds: number, sprites: any, own: any, eye: { number }?, behind: number?)
	if not listening then
		return
	end
	now += seconds
	if behind ~= nil then
		if #behinds > 0 and behind > behinds[#behinds] + 0.001 then
			waits += 1
		end
		table.insert(behinds, behind)
	end
	table.clear(last)
	local seen: { [any]: boolean } = {}
	for n = 1, sprites.entityCount do
		local entity = sprites.entities[n]
		if entity.type == nil or entity.type.weapons == nil or seen[entity] then
			continue
		end
		seen[entity] = true
		put(if entity == own then "own" else tostring(entity.id), sprites.entityX[n], sprites.entityY[n])
	end
	if eye ~= nil then
		put("eye", eye[1], eye[2])
	end
end

function evenness.truth(places: { [string]: { number } })
	for name, place in places do
		local shown = last[name]
		if shown ~= nil then
			table.insert(late, math.sqrt((shown[1] - place[1]) ^ 2 + (shown[2] - place[2]) ^ 2))
		end
	end
end

-- How far each place of a track is from the line through those around it.
local function off(track: Track, into: { number })
	local t = track.t
	local from, to = 1, 0
	for i = 1, #t do
		while to < #t and t[to + 1] <= t[i] + WINDOW + 1e-6 do
			to += 1
		end
		while t[from] < t[i] - WINDOW - 1e-6 do
			from += 1
		end
		if t[i] - t[1] < WINDOW - 1e-6 or t[#t] - t[i] < WINDOW - 1e-6 or to - from < 2 then
			continue
		end
		local count = to - from + 1
		local mt, mx, my = 0, 0, 0
		for j = from, to do
			mt, mx, my = mt + t[j] / count, mx + track.x[j] / count, my + track.y[j] / count
		end
		local tt, tx, ty = 0, 0, 0
		for j = from, to do
			local dt = t[j] - mt
			tt, tx, ty = tt + dt * dt, tx + dt * (track.x[j] - mx), ty + dt * (track.y[j] - my)
		end
		local dt = t[i] - mt
		table.insert(into, math.sqrt((track.x[i] - mx - tx / tt * dt) ^ 2 + (track.y[i] - my - ty / tt * dt) ^ 2))
	end
end

local function say(name: string, offs: { number }, pixels: number)
	if #offs == 0 then
		return
	end
	print(
		string.format(
			"  %s: %.3f px on average, 95 in 100 within %.2f, 99 within %.2f, the most %.2f",
			name,
			stats.mean(offs) * pixels,
			stats.percentile(offs, 0.95) * pixels,
			stats.percentile(offs, 0.99) * pixels,
			stats.percentile(offs, 1) * pixels
		)
	)
end

function evenness.finish(pixels: number)
	listening = false
	local others, own, eye = {}, {}, {}
	-- How far each kind went in a second, to compare with.
	local went = { others = { 0, 0 }, own = { 0, 0 }, eye = { 0, 0 } }
	for name, track in tracks do
		local kind = if name == "own" or name == "eye" then name else "others"
		for i = 2, #track.t do
			went[kind][1] += math.sqrt((track.x[i] - track.x[i - 1]) ^ 2 + (track.y[i] - track.y[i - 1]) ^ 2)
		end
		went[kind][2] += track.t[#track.t] - track.t[1]
		off(track, if name == "own" then own elseif name == "eye" then eye else others)
	end
	local function speed(kind: string): string
		return string.format("%.0f px a second", went[kind][1] / math.max(went[kind][2], 1e-6) * pixels)
	end
	say(`units ({speed("others")}) off an even way`, others, pixels)
	say(`the player's own unit ({speed("own")})`, own, pixels)
	say(`the camera ({speed("eye")})`, eye, pixels)
	if #behinds > 0 then
		print(
			string.format(
				"  shown %.0f ms late on average, the most %.0f, and it waited in %d of %d frames",
				stats.mean(behinds) * 1000,
				stats.percentile(behinds, 1) * 1000,
				waits,
				#behinds
			)
		)
	end
	say("units from where the server has them", late, pixels)
end

return evenness
