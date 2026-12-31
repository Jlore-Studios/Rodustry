--!strict
-- Rodustry: original file (GPL-3.0).
-- What a player sees, held to what upstream's renderer would show (docs/lanes/sight.md): each scene (scenes.luau) is a world and a camera that
-- the client draws as it does, with all that it kept and every short way it has, and then once more from nothing with none of them. What
-- differs by more than a shade or a pixel is told, with what is there, and drawn: build/sight/<scene>-<check>.png has the client's on the
-- left.
--
--   lune run tools/sight                 every scene
--   lune run tools/sight blocks units    those whose names begin so
--   PICTURES=1 lune run tools/sight ...  draws what is the same, too
--   SIZE=640x360 lune run tools/sight .. as large as that, as on a phone
--
-- It needs upstream's sprites for the true pictures (sh tools/sprites/run.sh). Without them each sprite is made up.
local fs = require("@lune/fs")
local process = require("@lune/process")

local Eye = require("@self/Eye")
local Images = require("@self/images")
local compare = require("@self/compare")
local paint = require("@self/paint")
local scenes = require("@self/scenes")

local FOLDER = "build/sight"
local MOST = tonumber(process.env.MOST) or 6
local WIDE, HIGH = string.match(process.env.SIZE or "", "^(%d+)x(%d+)$")
assert(process.env.SIZE == nil or WIDE ~= nil, "SIZE is a width and a height, as 640x360")

fs.writeDir(FOLDER)
local names = {}
for name in scenes do
	local wanted = #process.args == 0
	for _, start in process.args do
		wanted = wanted or string.sub(name, 1, #start) == start
	end
	if wanted then
		table.insert(names, name)
	end
end
table.sort(names)

local looks, wrong, late = 0, 0, 0
for _, name in names do
	local scene = scenes[name]
	local options = {
		width = tonumber(WIDE) or scene.width or 1600,
		height = tonumber(HIGH) or scene.height or 900,
		real = Images.packed(),
		map = scene.map,
		rules = scene.rules,
		settings = scene.settings,
		units = scene.units,
		seconds = scene.seconds,
		blank = scene.blank,
	}
	local began = os.clock()
	local eye = Eye.new(options)
	-- The most that sheets showed in one look: a scene is worth little for what it never has.
	local sheets = { bodies = 0, legs = 0, crowds = 0, effects = 0, plates = 0, lines = 0, rows = 0 }
	local function note(kind: string, shown: { [any]: any }?)
		local count = 0
		for _ in shown or {} do
			count += 1
		end
		sheets[kind] = math.max(sheets[kind], count)
	end
	local function check(what: string, settles: number?)
		local patches, kept, plain = eye:patches(MOST, settles)
		note("bodies", eye.bodied)
		note("legs", eye.legged)
		note("crowds", eye.joined)
		note("effects", eye.burst)
		note("plates", eye.plated)
		note("lines", eye.lined)
		note("rows", eye.rowed)
		looks += 1
		if #patches > 0 then
			local stays = true
			print(
				`{name}, {what}{if settles == 0
					then ` (the world was {if eye.stage.rests then "left" else "drawn"})`
					else ""}: {#patches} patches differ`
			)
			print(compare.text(patches, MOST))
			if settles ~= nil then
				local later = eye:patches(MOST)
				if #later == 0 then
					stays = false
					print("  gone some frames later")
				else
					print(`  THERE FOR GOOD, {#later} patches some frames later:`)
					print(compare.text(later, MOST))
				end
			end
			if stays then
				wrong += 1
			else
				late += 1
			end
		end
		if #patches > 0 then
			-- The first of them, larger.
			local first = patches[1]
			local x = math.floor((first.x - eye.x) * eye.scale + options.width / 2)
			local y = math.floor((eye.y - first.y) * eye.scale + options.height / 2)
			fs.writeFile(
				`{FOLDER}/{name}-{string.gsub(what, "[^%w]+", "-")}-near.png`,
				paint.png(paint.crop(kept.picture, x, y, 100, 6), paint.crop(plain.picture, x, y, 100, 6))
			)
		end
		if #patches > 0 or process.env.PICTURES ~= nil then
			fs.writeFile(
				`{FOLDER}/{name}-{string.gsub(what, "[^%w]+", "-")}.png`,
				paint.png(kept.picture, plain.picture)
			)
		end
	end
	local ok, fault = xpcall(scene.run, debug.traceback, eye, check)
	eye:close()
	if not ok then
		wrong += 1
		print(`{name} failed: {fault}`)
	end
	print(
		string.format(
			"%s: %.1f s, with up to %d bodies, %d legs, %d units of crowds and %d effects from sheets, %d sprites in images of blocks, %d lines of belts and %d belts with rows of items",
			name,
			os.clock() - began,
			sheets.bodies,
			sheets.legs,
			sheets.crowds,
			sheets.effects,
			sheets.plates,
			sheets.lines,
			sheets.rows
		)
	)
end
print(`{looks} looks, {wrong} with something that differs, {late} with something that was only late`)
process.exit(if wrong > 0 then 1 else 0)
