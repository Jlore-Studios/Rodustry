--!strict
-- Rodustry: original file (GPL-3.0).
-- What a client's effects cost to draw and to show, against the code before a change: lune run tools/frame/effects build/before [fight or
-- base] [frames]
--
-- They are those that a client drew in tools/play/fight.txt, or in tools/bases/fight.txt (sector 27 under attack), as many of each as a
-- picture had on average (SPARKS=1, sparks.luau). Each is somewhere in its life and ages from picture to picture, and one that ends begins
-- anew elsewhere. A SpriteFrame shows them on PartBackend's parts, with light stand-ins for Roblox's objects, interpreted, and both
-- checkouts take turns. In a whole frame (tools/frame/pair.sh) most of a gain is lost among the rest. It takes some seconds, is good to
-- 1 in 100, and prints what Roblox was told, which is the same in every run.
local process = require("@lune/process")

local side = require("./side")
local checkout = require("./checkout")
local standins = require("./standins")

local WARM = 20
-- Ticks between two pictures, at 20 frames a second.
local STEP = 6
local WIDTH, HEIGHT, SCALE = 911, 416, 3
-- dynamicExplosion's rotation is how strong it is, and that of what trails is how wide. Others have a direction there.
local ROTATIONS = { dynamicExplosion = 2, artilleryTrail = 4, missileTrail = 2, unitLandSmall = 1 }
local MIXES = require("./effectsmix")

local folder = process.args[1]
local MIX = MIXES[process.args[2] or "base"]
local FRAMES = tonumber(process.args[3]) or 200
if folder == nil or MIX == nil then
	print("which other checkout, and which mix? lune run tools/frame/effects build/before base")
	process.exit(1)
end

type Side = {
	times: { number },
	drew: number,
	showed: number,
	commands: number,
	works: number,
	worked: number,
	longest: number,
	frame: (n: number) -> (),
}

-- The nth of a kind's place and age don't go by chance, so both checkouts have the same.
local function part(n: number): number
	return n * 0.6180339887 % 1
end

local told: { [string]: number } = {}

local function new(at: string): Side
	local client = side(
		"none",
		at,
		if at == "" then nil else checkout(at, process.args),
		function() end,
		function(name, count)
			told[name] = (told[name] or 0) + count
		end
	)
	local load = client.load
	local Core, Vars = load("src/core/arc/Core"), load("src/core/Vars")
	Vars.content = Vars.content or load("src/core/core/ContentLoader").new()
	Vars.content:createBaseContent()
	local list = load("tests/drawn").setupRenderer()
	-- As in both scenes. Lights would be in a list of their own.
	Vars.renderer.drawLight, Vars.state.rules.lighting = false, false
	Core.atlas = load("src/view/Sprites").atlas()
	local Fx = load("src/core/content/Fx")
	local color = load("src/core/arc/graphics/Color").valueOf("ffaa55")
	local Seq, Vec2 = load("src/core/arc/struct/Seq"), load("src/core/arc/math/geom/Vec2")
	local world = load("tests/roblox/host").new()
	world.services.AssetService = {
		CreateEditableImage = function(_: any, options: any): any
			return standins.image(options.Size)
		end,
		CreateDataModelContentAsync = function(_: any, content: any): (any, any)
			return standins.Enum.CreateContentResult.Success, content
		end,
	}
	-- What counts takes its place (side.luau).
	function world.workspace.BulkMoveTo() end
	local assets = {
		version = 1,
		names = {},
		get = function(_: any, name: string): any
			local region = Core.atlas:find(name)
			return { image = name, width = region.width, height = region.height }
		end,
		skinned = function(): any
			return nil
		end,
	}
	local folderOf = standins.Instance.new("Folder")
	-- Its options are the game's own.
	local view = world.load("roblox/client/render/WorldView").new(assets, folderOf, function() end)
	local sprites = view.sprites
	list.bursts = view.bursts
	-- What runs beside the frames, as making sheets does, has its own time.
	local works: { () -> () } = {}
	load("src/core/arc/util/Threads").setBeside(function(run: () -> ())
		table.insert(works, run)
	end)
	local entities: { any } = {}
	local bolt = Seq.new()
	for i = 0, 9 do
		bolt:add(Vec2.new(i * 8, (i % 3) * 4))
	end

	local kinds = {}
	for i, one in MIX do
		local name, count = one[1] :: string, one[2] :: number
		kinds[i] = { effect = assert(Fx[name], name), count = count, turn = (ROTATIONS :: any)[name] }
	end
	local left, bottom = -WIDTH / SCALE / 2, -HEIGHT / SCALE / 2
	local self: Side
	self = {
		times = table.create(#MIX, 0),
		drew = 0,
		showed = 0,
		commands = 0,
		works = 0,
		worked = 0,
		longest = 0,
		frame = function(n: number)
			local began = os.clock()
			list:begin()
			list:setSort(true)
			local entity = 0
			for i, one in kinds do
				local effect = one.effect
				local from = os.clock()
				-- As many as there are on average: one for the rest, in some of the pictures.
				local count = one.count // 1
				if (n * (one.count % 1)) % 1 < one.count % 1 then
					count += 1
				end
				for k = 1, count do
					local age = n * STEP + part(i * 31 + k) * effect.lifetime
					local life = age // effect.lifetime
					local id = i * 100000 + k * 5000 + life
					entity += 1
					local state = entities[entity]
					if state == nil then
						state = { color = color }
						entities[entity] = state
					end
					state.effect, state.id, state.time, state.lifetime =
						effect, id, age % effect.lifetime, effect.lifetime
					state.rotation = one.turn or part(id) * 360
					state.x, state.y =
						left + part(id * 3 + 1) * WIDTH / SCALE, bottom + part(id * 7 + 2) * HEIGHT / SCALE
					-- As the game does (EntityGroup.draw, EffectStateComp.draw).
					if list:own(state) then
						effect:render(
							id,
							color,
							state.time,
							state.lifetime,
							state.rotation,
							state.x,
							state.y,
							if effect == Fx.lightning then bolt else nil
						)
					end
				end
				self.times[i] += os.clock() - from
			end
			list:own(nil)
			list:setSort(false)
			list:finish()
			local drawn = os.clock()
			sprites:show(list, left, bottom, -left, -bottom, SCALE)
			self.commands += list.count
			self.drew += drawn - began
			self.showed += os.clock() - drawn
			for _, run in works do
				local since = os.clock()
				run()
				local took = os.clock() - since
				self.works += 1
				self.worked += took
				self.longest = math.max(self.longest, took)
			end
			table.clear(works)
		end,
	}
	return self
end

local function clear(one: Side)
	one.times, one.drew, one.showed, one.commands = table.create(#MIX, 0), 0, 0, 0
end

local before, now = new(`{string.gsub(folder, "/$", "")}/`), new("")
local tells: { { [string]: number } } = { {}, {} }
local function frame(n: number, which: number)
	table.clear(told)
	table.clear(standins.told);
	(if which == 1 then before else now).frame(n)
	for _, all in { told, standins.told } do
		for name, count in all do
			tells[which][name] = (tells[which][name] or 0) + count
		end
	end
end
for n = 1, WARM + FRAMES do
	if n == WARM + 1 then
		clear(before)
		clear(now)
		tells = { {}, {} }
	end
	frame(n, 1 + n % 2)
	frame(n, 2 - n % 2)
end

local function row(name: string, is: number, was: number)
	print(string.format("  %-26s %9.3f  was %9.3f  %6.3f", name, is, was, if was > 0 then is / was else 1))
end
print("microseconds to draw one, without what shows it:")
for i, one in MIX do
	local each = 1e6 / FRAMES / (one[2] :: number)
	row(one[1] :: string, now.times[i] * each, before.times[i] * each)
end
print("a picture, in ms:")
local each = 1000 / FRAMES
row("drawing", now.drew * each, before.drew * each)
row("showing", now.showed * each, before.showed * each)
row("both", (now.drew + now.showed) * each, (before.drew + before.showed) * each)
print(
	string.format(
		"beside the frames: %d works, %.0f ms, the longest %.0f; was %d, %.0f",
		now.works,
		now.worked * 1000,
		now.longest * 1000,
		before.works,
		before.worked * 1000
	)
)
print("a picture:")
row("commands", now.commands / FRAMES, before.commands / FRAMES)
local names = {}
for name in tells[1] do
	table.insert(names, name)
end
for name in tells[2] do
	if tells[1][name] == nil then
		table.insert(names, name)
	end
end
table.sort(names, function(a, b)
	local one, other = tells[1][a] or 0, tells[1][b] or 0
	return if one ~= other then one > other else a < b
end)
for _, name in names do
	row(name, (tells[2][name] or 0) / FRAMES, (tells[1][name] or 0) / FRAMES)
end
