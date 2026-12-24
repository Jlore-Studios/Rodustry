--!strict
-- Rodustry: original file (GPL-3.0).
-- What it costs to draw a fight's effects, in this checkout and in another one inside of it, frame by frame in turn:
--
--   lune run tools/frame/effects build/before
--
-- They are those that a client drew in tools/play/fight.txt, as many of each as it had in a frame on average, each somewhere in its
-- life, into a draw list. In a whole frame (tools/frame/pair.sh) they are some 8 in 100 of the time, so what changes there is lost
-- among the rest, but the longest frames have five times as many. A minute at most, interpreted, good to 1 in 100.
local process = require("@lune/process")

local loader = require("../../bench/loader")

local FRAMES, WARM = 500, 20
-- Ticks between two frames that draw the world, at 20 frames a second.
local STEP = 6
-- dynamicExplosion's rotation is how strong it is.
local STRENGTH = 2
local MIX = {
	{ "artilleryTrail", 15 },
	{ "hitBulletSmall", 10 },
	{ "burning", 7 },
	{ "melting", 7 },
	{ "casing1", 7 },
	{ "shootSmallSmoke", 7 },
	{ "hitLaser", 7 },
	{ "shootSmall", 6 },
	{ "fallSmoke", 4 },
	{ "hitLiquid", 4 },
	{ "dynamicExplosion", 4 },
	{ "shootSmallFlame", 2 },
	{ "casing2", 2 },
	{ "podLandDust", 2 },
	{ "blastExplosion", 1 },
	{ "hitBulletColor", 1 },
	{ "hitFlameSmall", 1 },
}

type Side = { times: { number }, commands: number, frame: (n: number) -> () }

local function new(folder: string): Side
	local loadAt = loader.new("none")
	local function load(path: string): any
		return loadAt(folder .. path)
	end
	local Vars = load("src/core/Vars")
	Vars.content = Vars.content or load("src/core/core/ContentLoader").new()
	Vars.content:createBaseContent()
	local list = load("tests/drawn").setupRenderer()
	local lights = Vars.renderer.lights
	local Fx = load("src/core/content/Fx")
	local color = load("src/core/arc/graphics/Color").valueOf("ffaa55")

	local side: Side
	side = {
		times = table.create(#MIX, 0),
		commands = 0,
		frame = function(n: number)
			list:begin()
			for i, one in MIX do
				local name, count = one[1] :: string, one[2] :: number
				local effect = Fx[name]
				local began = os.clock()
				for k = 1, count do
					local age = n * STEP + k * 7
					local id = i * 100000 + k * 5000 + age // effect.lifetime
					local rotation = if name == "dynamicExplosion" then STRENGTH else k * 40
					effect:render(id, color, age % effect.lifetime, effect.lifetime, rotation, k * 20, i * 9, nil)
				end
				side.times[i] += os.clock() - began
			end
			list:finish()
			side.commands = list.count
			lights.lights:clear()
			lights.circleIndex = 0
		end,
	}
	return side
end

local folder = process.args[1]
if folder == nil then
	print("which other checkout? lune run tools/frame/effects build/before")
	process.exit(1)
end
local before, now = new(`{string.gsub(folder, "/$", "")}/`), new("")
for n = 1, WARM + FRAMES do
	if n % 2 == 0 then
		before.frame(n)
		now.frame(n)
	else
		now.frame(n)
		before.frame(n)
	end
	if n == WARM then
		before.times, now.times = table.create(#MIX, 0), table.create(#MIX, 0)
	end
end
local was, is = 0, 0
for i, one in MIX do
	was += before.times[i]
	is += now.times[i]
	local each = 1e6 / FRAMES / (one[2] :: number)
	print(string.format("  %-18s %6.1f us, was %6.1f", one[1] :: string, now.times[i] * each, before.times[i] * each))
end
print(
	string.format(
		"a frame's effects: %.3f ms, was %.3f: %.3f of the time",
		is / FRAMES * 1000,
		was / FRAMES * 1000,
		is / was
	)
)
if now.commands ~= before.commands then
	print(`ANOTHER PICTURE: {now.commands} commands, was {before.commands}`)
	process.exit(1)
end
