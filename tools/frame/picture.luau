--!strict
-- Rodustry: original file (GPL-3.0).
-- What a client's units cost to draw and to show, interpreted, against the code before a change: lune run tools/frame/picture [build/before]
-- [--mix crowd] [--frames 200] [--rows 40]
--
-- They stand in a grid and walk where they are, so that every picture has as many in view: --mix crowd has 200 like those of
-- tools/play/throng.txt, some 160 of them in view, and --mix fight 60 like those of tools/play/fight.txt. A third of them shoot, two in five
-- are hurt and one in ten was hit just now. A SpriteFrame shows them on PartBackend's parts, with light stand-ins for Roblox's objects. Both
-- checkouts take turns, picture by picture. In a whole frame (tools/frame/pair.sh) most of a gain is lost among the rest, and units walk out of
-- view. It prints what Roblox was told, which is the same in every run. Without another checkout, --rows has what each function takes.
local fs = require("@lune/fs")
local process = require("@lune/process")

local Profiler = require("../../bench/Profiler")
local checkout = require("./checkout")
local side = require("./side")
local standins = require("./standins")
local stats = require("../../bench/stats")

type Mix = { kinds: { string }, count: number, across: number, apart: number, scale: number }

local MIXES: { [string]: Mix } = {
	crowd = {
		-- stylua: ignore
		kinds = {
			"mace", "nova", "mace", "atrax", "mace", "dagger", "nova", "mace", "fortress", "mace", "nova", "dagger", "mace", "atrax", "mace",
			"nova", "fortress",
		},
		count = 200,
		across = 20,
		apart = 21,
		scale = 3,
	},
	fight = {
		kinds = { "dagger", "nova", "mace", "dagger", "atrax", "dagger", "fortress", "nova" },
		count = 60,
		across = 10,
		apart = 34,
		scale = 3,
	},
}

local WARM = 150
-- Ticks between two pictures.
local STEP = 3
local WIDTH, HEIGHT = 911, 416
local X, Y = 360, 280

local folder: string? = nil
local options: { [string]: string } = { mix = "crowd", frames = "200", rows = "0" }
do
	local i = 1
	while i <= #process.args do
		local name = string.match(process.args[i], "^%-%-(%l+)$")
		if name == nil then
			folder = process.args[i]
		else
			i += 1
			assert(options[name], `no option --{name}`)
			options[name] = process.args[i]
		end
		i += 1
	end
end
local FRAMES, ROWS = assert(tonumber(options.frames)), assert(tonumber(options.rows))
local MIX = assert(MIXES[options.mix], `no mix {options.mix}`)

type Side = { drew: { number }, showed: { number }, seen: number, frame: (n: number) -> () }

-- Something of the nth that doesn't go by chance, so both checkouts have the same.
local function part(n: number): number
	return n * 0.6180339887 % 1
end

local told: { [string]: number } = {}

local function new(at: string, profiler: Profiler.Profiler?): Side
	local client = side("none", at, if at == "" then nil else checkout(at, process.args), function(file, module)
		if profiler ~= nil then
			profiler:watch(file, module)
		end
	end, function(name, count)
		told[name] = (told[name] or 0) + count
	end)
	local load = client.load
	local busyworld = load("tests/roblox/busyworld")
	local busy = busyworld.new(0, WIDTH, HEIGHT)
	busyworld.look(X, Y, MIX.scale)
	local Core, Vars = load("src/core/arc/Core"), load("src/core/Vars")
	local Draw, Time = load("src/core/arc/graphics/g2d/Draw"), load("src/core/arc/util/Time")
	local Groups, Threads = load("src/core/gen/Groups"), load("src/core/arc/util/Threads")
	-- Upstream's: what isn't found is the error's.
	Core.atlas.error = Vars.content:unit("dagger").outlineRegion
	Draw.sclField = 1 / 4
	Vars.state.rules.lighting = false
	local list = busy.list
	local works: { () -> () } = {}
	Threads.setBeside(function(run: () -> ())
		table.insert(works, run)
	end)
	load("src/view/DrawList").sees = load("src/view/Reach").sees

	local world = load("tests/roblox/host").new()
	world.services.AssetService = {
		CreateEditableImage = function(_: any, given: any): any
			return standins.image(given.Size)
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
	local view = world
		.load("roblox/client/render/WorldView")
		.new(assets, standins.Instance.new("Folder"), function() end)
	-- The sheets' images are what they are in a game, of white pixels.
	local sheets = load("src/view/Sheets").new(function(region: any, ready: (any) -> ())
		local width = math.max(1, math.round(math.abs(region.u2 - region.u) * region.texture.width))
		local height = math.max(1, math.round(math.abs(region.v2 - region.v) * region.texture.height))
		local data = buffer.create(width * height * 4)
		-- Nothing at its corners, as most have it.
		for row = 0, height - 1 do
			local far = math.sqrt(1 - ((row + 0.5) / height * 2 - 1) ^ 2) * width / 2
			local from, to = math.floor(width / 2 - far), math.ceil(width / 2 + far)
			buffer.fill(data, (row * width + from) * 4, 255, (to - from) * 4)
		end
		ready({ data = data, width = width, height = height })
	end, function(width: number, height: number, _pixels: buffer, ready: (any) -> ())
		ready({ Size = standins.Vector2.new(width, height), content = "sheet" })
	end)
	local strides, bodies = load("src/view/Strides").new(sheets), load("src/view/Bodies").new(sheets)
	list.pictures = load("src/view/Pictures").new()
	list.pictures.strides, list.pictures.bodies = strides, bodies
	if list.filed ~= nil then
		list.filed = true
	end

	local crux = load("src/core/game/Team").crux
	local units: { any } = {}
	local down = math.ceil(MIX.count / MIX.across)
	for i = 0, MIX.count - 1 do
		local unit = Vars.content:unit(MIX.kinds[i % #MIX.kinds + 1]):spawn(
			crux,
			X + (i % MIX.across - (MIX.across - 1) / 2) * MIX.apart,
			Y + (i // MIX.across - (down - 1) / 2) * MIX.apart
		)
		unit:updateLastPosition()
		unit.elevation = 0
		if part(i * 3) < 0.4 then
			unit.health = unit.maxHealth * (0.2 + part(i) * 0.7)
		end
		units[i + 1] = unit
	end
	-- As Renderer.draw does, or as a client has it (Pictures.group).
	local pictures = load("src/view/Pictures")
	local function drawEntity(entity: any)
		if list:own(entity) then
			entity:draw()
			list:own(nil)
		end
	end
	local self: Side
	self = {
		drew = {},
		showed = {},
		seen = 0,
		frame = function(n: number)
			Time.time = n * STEP
			for i, unit in units do
				local along = n * STEP + i * 7
				unit.x += math.cos(along / 40) * 0.4
				unit.y += math.sin(along / 40) * 0.4
				unit.rotation = 180 + math.sin(along / 60) * 20
				if unit.walkTime ~= nil then
					unit.walkTime, unit.baseRotation = along * unit.type.speed, unit.rotation
				end
				if unit.legs ~= nil then
					unit.totalLength, unit.baseRotation = along * unit.type.speed, unit.rotation
				end
				unit.hitTime = if (n + i) % 10 == 0 then 0.6 else 0
				if part(i * 5) < 0.33 then
					for _, mount in unit.mounts do
						mount.recoil = math.max(0, 1 - along % 30 / 20)
					end
				end
			end
			local began = os.clock()
			strides:begin()
			bodies:begin()
			Core.batch = list
			list:begin()
			list:setSort(true)
			if pictures.group ~= nil then
				pictures.group(Groups.draw, drawEntity)
			else
				Groups.draw:draw(drawEntity)
			end
			Draw.reset()
			Draw.flush()
			list:setSort(false)
			list:finish()
			local drawn = os.clock()
			local halfX, halfY = WIDTH / MIX.scale / 2, HEIGHT / MIX.scale / 2
			view.sprites:show(list, X - halfX, Y - halfY, X + halfX, Y + halfY, MIX.scale)
			table.insert(self.drew, drawn - began)
			table.insert(self.showed, os.clock() - drawn)
			self.seen = list.owned
			for _, run in works do
				run()
			end
			table.clear(works)
		end,
	}
	return self
end

local profiler = if ROWS > 0 then Profiler.new() else nil
local sides: { Side } = { new("", profiler) }
if folder ~= nil then
	assert(fs.isDir(`{folder}/src/core`), "picture takes the folder of another checkout, inside of this one")
	table.insert(sides, new(`{string.gsub(folder, "/$", "")}/`))
end
local tells: { { [string]: number } } = { {}, {} }
local function frame(n: number, which: number)
	table.clear(told)
	table.clear(standins.told)
	sides[which].frame(n)
	for _, all in { told, standins.told } do
		for name, count in all do
			tells[which][name] = (tells[which][name] or 0) + count
		end
	end
end
for n = 1, WARM + FRAMES do
	if n == WARM + 1 then
		for _, one in sides do
			table.clear(one.drew)
			table.clear(one.showed)
		end
		tells = { {}, {} }
		if profiler ~= nil then
			profiler:start()
		end
	end
	for i = 1, #sides do
		frame(n, (n + i) % #sides + 1)
	end
end
if profiler ~= nil then
	profiler:stop()
	for _, by in { "own", "total" } do
		print(`by {by}, us a picture: own, total, calls`)
		for _, line in profiler:top(by :: any, ROWS) do
			print(
				string.format(
					"%8.1f %8.1f %8.1f  %s",
					line.own / FRAMES * 1e6,
					line.total / FRAMES * 1e6,
					line.calls / FRAMES,
					line.name
				)
			)
		end
	end
end

-- The middle one's, in ms.
local function middle(times: { number }): number
	return stats.percentile(times, 0.5) * 1000
end
local function row(name: string, is: number, was: number?)
	print(
		if was == nil
			then string.format("  %-26s %9.3f", name, is)
			else string.format("  %-26s %9.3f  was %9.3f  %6.3f", name, is, was, if was > 0 then is / was else 1)
	)
end
local now, before = sides[1], sides[2] :: Side?
print(`a picture of {now.seen} units{if before ~= nil then `, was {before.seen}` else ""}, in ms:`)
row("drawing", middle(now.drew), if before ~= nil then middle(before.drew) else nil)
row("showing", middle(now.showed), if before ~= nil then middle(before.showed) else nil)
row(
	"both",
	middle(now.drew) + middle(now.showed),
	if before ~= nil then middle(before.drew) + middle(before.showed) else nil
)
row(
	"us a unit",
	(middle(now.drew) + middle(now.showed)) * 1000 / now.seen,
	if before ~= nil then (middle(before.drew) + middle(before.showed)) * 1000 / before.seen else nil
)
print("a picture:")
local names = {}
for name in tells[1] do
	table.insert(names, name)
end
for name in tells[2] do
	if tells[1][name] == nil then
		table.insert(names, name)
	end
end
table.sort(names)
for _, name in names do
	row(name, (tells[1][name] or 0) / FRAMES, if before ~= nil then (tells[2][name] or 0) / FRAMES else nil)
end
