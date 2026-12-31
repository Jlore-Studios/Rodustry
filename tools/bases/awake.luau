--!strict
-- Rodustry: original file (GPL-3.0).
-- What is awake on a client in a sector with a large base, by kind and by how far it is from the view (docs/lanes/horizon.md):
--
--   lune run tools/bases/awake [--sector serpulo-27] [--frames 120] [--length 1] [--rows 24] [--factory 14] [--fight 100]
--
-- One world, whose buildings and power graphs are updated as a client's are, interpreted, from three views one after another: at the
-- core and over the most crowded place, both as wide as a small window shows, and there again as wide as a large one does with the view
-- drawn out. It prints how many of them have an update in a frame and what those take, by distance in tiles from the view's edge, how many
-- stand there, and how many of those are live (src/view/Horizon.luau). And how many are walked past in a frame, and how many are asked whether they
-- have an update. With --factory it has so many rows of full belts, routers and turrets on either side of the core as well, as a player's own base, and only the view at the core. With --fight so many
-- units fight at the most crowded place, the only view then, as pair has it.
-- It hears nothing of a server. The counts are the same in every run, the times are not.
local process = require("@lune/process")
local landing = require("./landing")
local loader = require("../../bench/loader")
local scene = require("./scene")

local options: { [string]: string } =
	{ sector = "serpulo-27", frames = "120", length = "1", rows = "24", factory = "0", fight = "0" }
do
	local i = 1
	while i <= #process.args do
		local name = string.match(process.args[i], "^%-%-(%l+)$")
		if name == nil or options[name] == nil then
			print(`awake: no option {process.args[i]}`)
			process.exit(2)
		end
		options[name :: string] = process.args[i + 1]
		i += 2
	end
end
local function number(name: string): number
	return assert(tonumber(options[name]), `--{name} takes a number`)
end
local frames, length, rows = number("frames"), number("length"), number("rows")

-- In tiles from the edge of the view.
local BANDS = { 0, 10, 20, 40, 80, math.huge }
local NAMES = { "in view", "to 10", "to 20", "to 40", "to 80", "beyond" }

local load = loader.new("none")
local host = load("tests/hostcampaign")

type Rect = { left: number, right: number, bottom: number, top: number }

host.closing(function()
	landing.open(load("src/core/ui/dialogs/PlanetDialog"))
	local world = host.create({ campaign = { sector = landing.sector(options.sector) } })
	load("src/api").settleClasses()
	local Groups, Vars, Core = load("src/core/gen/Groups"), load("src/core/Vars"), load("src/core/arc/Core")
	local Time, Idle = load("src/core/arc/util/Time"), load("src/core/entities/Idle")
	local Threads = load("src/core/arc/util/Threads")
	local Turrets, PowerGraphs = load("src/view/Turrets"), load("src/view/PowerGraphs")
	local builds = Groups.build
	if number("factory") > 0 then
		local Blocks = load("src/core/content/Blocks")
		local team = Vars.state.rules.defaultTeam
		local at, half, rowsOf = team:core(), 2 * number("factory") + 1, number("factory")
		local copper = Vars.content:item("copper")
		local function put(x: number, y: number, block: any, config: any?)
			local tile = Vars.world:tile(at:tileX() + x, at:tileY() + y)
			if tile == nil or (math.abs(x) <= 3 and math.abs(y) <= 3) then
				return
			end
			tile:setNet(block, team, 0)
			if config ~= nil and tile.build ~= nil then
				tile.build:configureAny(config)
			end
		end
		for row = -rowsOf, rowsOf, 2 do
			put(-half - 1, row, Blocks.itemSource, copper)
			put(half + 1, row, Blocks.itemVoid)
			for x = -half, half do
				put(x, row, if row % 4 == 0 then Blocks.titaniumConveyor else Blocks.conveyor)
				if x % 6 == 0 then
					put(x, row + 1, Blocks.router)
				elseif x % 2 == 0 then
					put(x, row + 1, Blocks.titaniumWall)
				end
			end
		end
		for x = -half + 1, half - 1, 4 do
			put(x, rowsOf + 4, Blocks.duo)
			put(x, -rowsOf - 3, Blocks.hail)
		end
	end
	world:step(70 * length, length)

	if number("fight") > 0 then
		scene(load, number("fight"))
		world:step(60, length)
	end

	local camera, net = Core.camera, Vars.net
	local core = Vars.state.rules.defaultTeam:core()
	local coreX, coreY = core.x, core.y
	Core.camera = load("src/core/arc/graphics/Camera").new()
	net.client = function(): boolean
		return true
	end
	Idle.wakeAll()

	local drawn = false
	local graphs = 0
	local function frame()
		drawn = not drawn
		Time.delta = length
		Time.update()
		Vars.state.updateId += 1
		local began = os.clock()
		PowerGraphs.update()
		graphs += os.clock() - began
		Turrets.update(not drawn)
	end

	-- Plays so many frames, each `by` units further to the right, and prints how long the usual ones and the long ones were. Returns ms in all.
	local function timed(count: number, by: number?): number
		local took, whole = {}, 0
		for i = 1, count do
			Core.camera.position.x += by or 0
			local start = os.clock()
			frame()
			took[i] = (os.clock() - start) * 1000
			whole += took[i]
		end
		table.sort(took)
		print(
			string.format(
				"  %d frames of %.2f ms, the middle one %.2f, 95 in 100 within %.2f, the longest %.2f",
				count,
				whole / count,
				took[math.ceil(count / 2)],
				took[math.ceil(count * 0.95)],
				took[count]
			)
		)
		return whole
	end

	local function look(name: string, x: number, y: number, width: number, height: number)
		Core.camera:resize(width * 8, height * 8)
		Core.camera.position:set(x, y)
		local view: Rect = {
			left = x - width * 4,
			right = x + width * 4,
			bottom = y - height * 4,
			top = y + height * 4,
		}
		local function band(build: any): number
			local half = build.block.size * 4
			local away = math.max(
				view.left - build.x - half,
				build.x - half - view.right,
				view.bottom - build.y - half,
				build.y - half - view.top
			) / 8
			for i, most in BANDS do
				if away <= most then
					return i
				end
			end
			return #BANDS
		end
		print(string.format("\n%s: %d by %d tiles at %d, %d", name, width, height, x // 8, y // 8))
		-- until those that can have come to rest
		for _ = 1, 160 // length do
			frame()
		end

		-- without a clock around each update, which costs too
		local whole = timed(frames)

		type Row = { name: string, counts: { number }, times: { number }, all: number, took: number }
		local found: { [string]: Row } = {}
		local total: Row = { name = "all", counts = table.create(6, 0), times = table.create(6, 0), all = 0, took = 0 }
		local wrapped: { [any]: any } = {}
		for _, build in builds do
			local class = getmetatable(build)
			if wrapped[class] == nil then
				local update = class.update
				wrapped[class] = rawget(class, "update") or false
				class.update = function(self: any)
					local began = os.clock()
					update(self)
					local took = (os.clock() - began) * 1000
					local at, kind = band(self), self.block.name
					local row = found[kind]
					if row == nil then
						row =
							{ name = kind, counts = table.create(6, 0), times = table.create(6, 0), all = 0, took = 0 }
						found[kind] = row
					end
					for _, one in { row, total } do
						one.counts[at] += 1
						one.times[at] += took
						one.all += 1
						one.took += took
					end
				end
			end
		end
		graphs = 0
		local asked, walked = 0, 0
		-- Turrets' filter calls it once for each that it is asked for
		Threads.setSlice(function()
			asked += 1
		end)
		for _ = 1, frames do
			frame()
			walked += #(builds.idle.only or builds.array.items)
		end
		Threads.setSlice(nil)
		for class, update in wrapped do
			class.update = update or nil
		end

		local standing = table.create(6, 0)
		for _, build in builds do
			standing[band(build)] += 1
		end
		local function line(title: string, values: { number }, form: string, last: string)
			local text = string.format("  %-22s", title)
			for _, value in values do
				text ..= string.format(form, value)
			end
			print(text .. last)
		end
		local head = string.format("  %-22s", "updates a frame")
		for _, one in NAMES do
			head ..= string.format("%9s", one)
		end
		print(`{head}      all       ms`)
		local sorted: { Row } = {}
		for _, row in found do
			table.insert(sorted, row)
		end
		table.sort(sorted, function(a, b): boolean
			return if a.all == b.all then a.name < b.name else a.all > b.all
		end)
		local function each(values: { number }): { number }
			local out = {}
			for i, value in values do
				out[i] = value / frames
			end
			return out
		end
		for i = 1, math.min(rows, #sorted) do
			local row = sorted[i]
			line(row.name, each(row.counts), "%9.1f", string.format("%9.1f%9.2f", row.all / frames, row.took / frames))
		end
		line("all", each(total.counts), "%9.1f", string.format("%9.1f%9.2f", total.all / frames, total.took / frames))
		line("ms", each(total.times), "%9.2f", "")
		line("standing", standing, "%9d", "")
		local updates, power = total.took / frames, graphs / frames * 1000
		print(
			string.format(
				"  a frame %.2f ms: the updates %.2f, the power graphs %.2f, to ask and pass over the others %.2f",
				whole / frames,
				updates,
				power,
				whole / frames - updates - power
			)
		)
		print(string.format("  a frame walks past %.0f and asks for %.1f", walked / frames, asked / frames))

		local idle = builds.idle
		if idle.only ~= nil then
			local live = table.create(6, 0)
			for _, place in idle.only do
				live[band(builds.array.items[place])] += 1
			end
			line("live", live, "%9d", string.format("%9d", #idle.only))
		end
	end

	-- Where most stand, by squares of eight tiles.
	local function crowded(width: number, height: number): (number, number)
		local squares: { [number]: number } = {}
		for _, build in builds do
			local key = (build.x // 64) * 1000 + build.y // 64
			squares[key] = (squares[key] or 0) + 1
		end
		local most, bestX, bestY = -1, 0, 0
		for sx = 0, Vars.world:width() // 8 - width // 8 do
			for sy = 0, Vars.world:height() // 8 - height // 8 do
				local sum = 0
				for ix = sx, sx + width // 8 - 1 do
					for iy = sy, sy + height // 8 - 1 do
						sum += squares[ix * 1000 + iy] or 0
					end
				end
				if sum > most then
					most, bestX, bestY = sum, (sx + width // 16) * 64, (sy + height // 16) * 64
				end
			end
		end
		return bestX, bestY
	end

	print(`{options.sector}, {builds:size()} buildings that are updated, {length} ticks a frame`)
	local fights = number("fight") > 0
	look(
		if fights then "the fight" else "at the core",
		if fights then 4160 else coreX,
		if fights then 432 else coreY,
		60,
		34
	)
	if fights or number("factory") > 0 then
		Core.camera, net.client = camera, nil
		world:close()
		return
	end
	local x, y = crowded(60, 34)
	look("the most crowded place", x, y, 60, 34)
	x, y = crowded(160, 90)
	look("drawn out over it", x, y, 160, 90)

	print("\na flight over it, a tile a frame")
	Core.camera:resize(480, 272)
	Core.camera.position:set(800, y)
	timed(400, 8)

	Core.camera, net.client = camera, nil
	world:close()
end)()
