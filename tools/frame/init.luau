--!strict
-- Rodustry: original file (GPL-3.0).
-- What a busy frame costs the client: `lune run tools/frame [units a side]`. It runs tests/roblox/busyworld and shows it
-- through SpriteFrame, with a backend that only counts, and prints how long each part of a frame takes and how many
-- sprites there are. Lune runs Luau without native code, as Roblox does unless a module asks for it. What Roblox itself
-- spends on the parts isn't in it.
local process = require("@lune/process")

local busyworld = require("../tests/roblox/busyworld")
local Host = require("../tests/roblox/host")
local CacheLayer = require("../src/core/graphics/CacheLayer")
local Color: any = require("../src/core/arc/graphics/Color")
local Floors = require("../roblox/client/render/Floors")
local Shaders: any = require("../src/core/graphics/Shaders")
local SpriteFrame = require("../roblox/client/render/SpriteFrame")
local Vars: any = require("../src/core/Vars")

local FRAMES = 60

local count = tonumber(process.args[1]) or 60
local told: { [string]: number } = {}
local function tell(name: string, n: number)
	told[name] = (told[name] or 0) + n
end
local alive, shown = 0, 0
local backend: any = {
	create = function(): any
		tell("created", 1)
		alive += 1
		return { shown = false }
	end,
	setSize = function()
		tell("sizes", 1)
	end,
	setFlip = function()
		tell("flips", 1)
	end,
	setPart = function()
		tell("parts", 1)
	end,
	setColor = function()
		tell("colors", 1)
	end,
	move = function(_: any, sprites: { any }, _placements: { number }, n: number)
		tell("moves", n)
		for i = 1, n do
			if not sprites[i].shown then
				sprites[i].shown = true
				shown += 1
			end
		end
	end,
	hide = function(_: any, sprite: any)
		tell("hidden", 1)
		sprite.shown = false
		shown -= 1
	end,
	destroy = function(_: any, sprite: any)
		tell("destroyed", 1)
		alive -= 1
		if sprite.shown then
			shown -= 1
		end
	end,
}

local WIDTH, HEIGHT, SCALE = 1920, 1080, 4
local busy = busyworld.new(count, WIDTH, HEIGHT)
-- Chunks are images, each on one part.
local function baker(): any
	local baked = {}
	return {
		bake = function(_: any, chunk: any): (boolean, boolean)
			if not baked[chunk] then
				baked[chunk] = true
				shown += 1
				alive += 1
			end
			tell("baked", 1)
			return true, false
		end,
		place = function() end,
		rest = function() end,
		drop = function(_: any, chunk: any)
			if baked[chunk] then
				baked[chunk] = nil
				shown -= 1
				alive -= 1
			end
		end,
	}
end
local floors = Floors.new(baker(), baker(), {
	walls = CacheLayer.walls,
	size = function(): (number, number)
		return Vars.world:width(), Vars.world:height()
	end,
	limit = 24,
})
-- The lights' picture, without the writing of it into an image.
local host = Host.new()
host.services.AssetService = {
	CreateEditableImage = function(_: any, options: any): any
		return { Size = options.Size, WritePixelsBuffer = function() end }
	end,
}
local lights = host.load("roblox/client/render/Lights").new(2)
local sprites = SpriteFrame.new(backend, {
	floors = floors,
	shift = 4,
	images = {
		begin = function(_: any, buffer: any): any
			return if buffer:getWidth() == WIDTH then "screen" else "skip"
		end,
		find = function(): any
			return nil
		end,
	} :: any,
	fades = { [Shaders.shield] = 0.18 },
	lights = lights,
})

local function frame(x: number, y: number): (number, number, number)
	local start = os.clock()
	busyworld.frame(busy, x, y, SCALE)
	local drawn = os.clock()
	local commands = busy.list.count
	sprites:show(
		busy.list,
		x - WIDTH / SCALE / 2,
		y - HEIGHT / SCALE / 2,
		x + WIDTH / SCALE / 2,
		y + HEIGHT / SCALE / 2,
		SCALE
	)
	floors:finish(x - WIDTH / SCALE / 2, y - HEIGHT / SCALE / 2, x + WIDTH / SCALE / 2, y + HEIGHT / SCALE / 2)
	local finish = os.clock()
	busy.list:begin()
	return drawn - start, finish - drawn, commands
end

local function row(name: string, frames: number, run: (i: number) -> (number, number, number))
	table.clear(told)
	local draw, show, commands, worst = 0, 0, 0, 0
	for i = 1, frames do
		local a, b, c = run(i)
		draw += a
		show += b
		commands += c
		worst = math.max(worst, a + b)
	end
	local parts = {}
	for _, key in { "created", "destroyed", "moves", "hidden", "sizes", "flips", "parts", "colors", "baked" } do
		table.insert(parts, `{key} {string.format("%.1f", (told[key] or 0) / frames)}`)
	end
	print(
		string.format(
			"%-22s draw %5.2f ms  show %5.2f ms  worst %6.2f ms  %5d commands  %5d parts (%d made)  %s",
			name,
			draw / frames * 1000,
			show / frames * 1000,
			worst * 1000,
			commands // frames,
			shown,
			alive,
			table.concat(parts, ", ")
		)
	)
end

local X, Y = 60 * 8, 36 * 8
for _ = 1, 60 do
	busyworld.step(busy)
end
row("the first", 1, function()
	return frame(X, Y)
end)
row("standing still", FRAMES, function()
	return frame(X, Y)
end)
row("the game runs", FRAMES, function()
	busyworld.step(busy)
	return frame(X, Y)
end)
row("the camera moves too", FRAMES, function(i)
	busyworld.step(busy)
	return frame(X - i * 4, Y)
end)
-- Nearly black, with every light on.
Vars.state.rules.lighting = true
Vars.state.rules.ambientLight = Color.new(0.01, 0.01, 0.04, 0.99)
row("in the dark", FRAMES, function(i)
	busyworld.step(busy)
	return frame(X - 240 + i * 4, Y)
end)
if process.args[2] == "looks" then
	local function looks(name: string, of: any)
		local lines = {}
		for _, pool in of.order do
			if #pool.slots > 50 then
				table.insert(lines, `{pool.look.image or pool.look.kind} {pool.used}/{#pool.slots}`)
			end
		end
		print(name, table.concat(lines, ", "))
	end
	looks("frame", sprites)
	for _, key in sprites.keptOrder do
		looks(tostring(key), sprites.kept[key].frame)
	end
end
busy.close()
