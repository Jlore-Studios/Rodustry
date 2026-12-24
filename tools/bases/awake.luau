--!strict
-- Rodustry: original file (GPL-3.0).
-- What is awake on a client in a sector with a large base, by kind and by how far it is from the view (docs/lanes/horizon.md):
--
--   lune run tools/bases/awake [--sector serpulo-27] [--frames 60] [--length 1] [--rows 24]
--
-- One world, whose buildings and power graphs are updated as a client's are, interpreted, from three views one after another: at the
-- core and over the most crowded place, both as wide as a small window shows, and there again as wide as a large one does with the view
-- drawn out. It prints how many of them have an update in a frame and what those take, by distance in tiles from the view's edge. Then
-- what leads into the view or out of it: how many buildings hand items or liquids to one another in one piece with something in view.
-- It hears nothing of a server. The counts are the same in every run, the times are not.
local process = require("@lune/process")
local landing = require("./landing")
local loader = require("../../bench/loader")

local options: { [string]: string } = { sector = "serpulo-27", frames = "60", length = "1", rows = "24" }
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
	local Turrets, PowerGraphs = load("src/view/Turrets"), load("src/view/PowerGraphs")
	local BlockGroup = load("src/core/world/meta/BlockGroup")
	local builds = Groups.build
	world:step(70 * length, length)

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

	-- Whose items or liquids come from it, or go to it, in one piece: over the proximity, and over bridges.
	local function carries(build: any): boolean
		local block = build.block
		return not block.sync
			and (block.group == BlockGroup.transportation or block.group == BlockGroup.liquids)
			and block.update
	end
	local function links(build: any, visit: (any) -> ())
		local near = build.proximity
		for i = 1, near.size do
			visit(near.items[i])
		end
		if type(build.link) == "number" and build.link ~= -1 then
			visit(Vars.world:build(build.link))
		end
		if build.incoming ~= nil and build.incoming.size ~= nil then
			for i = 0, build.incoming.size - 1 do
				visit(Vars.world:build(build.incoming:get(i)))
			end
		end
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
		-- until those that can have come to rest
		for _ = 1, 160 // length do
			frame()
		end

		-- without a clock around each update, which costs too
		local start = os.clock()
		for _ = 1, frames do
			frame()
		end
		local whole = (os.clock() - start) * 1000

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
		for _ = 1, frames do
			frame()
		end
		for class, update in wrapped do
			class.update = update or nil
		end

		local standing = table.create(6, 0)
		for _, build in builds do
			standing[band(build)] += 1
		end
		print(string.format("\n%s: %d by %d tiles at %d, %d", name, width, height, x // 8, y // 8))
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

		-- What is in one piece with the view, by how many steps away
		local steps: { [any]: number } = {}
		local queue: { any } = {}
		for _, build in builds do
			if band(build) == 1 then
				steps[build] = 0
				table.insert(queue, build)
			end
		end
		local inside = #queue
		local reached = { [10] = 0, [30] = 0, [100] = 0, [1e9] = 0 }
		local ends, at = 0, 1
		while at <= #queue do
			local build = queue[at]
			at += 1
			local step = steps[build]
			for most in reached do
				if step > 0 and step <= most then
					reached[most] += 1
				end
			end
			if not carries(build) then
				ends += if step > 0 then 1 else 0
				continue
			end
			links(build, function(other: any)
				if other ~= nil and other.block.update and steps[other] == nil then
					steps[other] = step + 1
					table.insert(queue, other)
				end
			end)
		end
		print(
			`  in one piece with the {inside} in view: {reached[10]} within 10 steps, {reached[30]} within 30, {reached[100]} within 100, `
				.. `{reached[1e9]} in all, {ends} of them no carriers`
		)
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
	look("at the core", coreX, coreY, 60, 34)
	local x, y = crowded(60, 34)
	look("the most crowded place", x, y, 60, 34)
	x, y = crowded(160, 90)
	look("drawn out over it", x, y, 160, 90)

	Core.camera, net.client = camera, nil
	world:close()
end)()
