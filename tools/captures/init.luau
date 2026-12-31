--!strict
-- Rodustry: original file (GPL-3.0).
-- What the fall of a whole base costs a server, as when a sector is captured or a player is out: all that the team has turns derelict in one
-- tick, and one building in five is destroyed within the next six seconds (TeamData.destroyToDerelict).
--
--   lune run tools/captures [--counts 1000,2000,3695,6695] [--ground fields|factory] [--ticks 400] [--way falls|blast] [--as server|none]
--     [--by function] [--falls 100] [--rounds 5] [--from build/before] [--beside build/before]
--
-- For each number of buildings: the fall itself, the rest of its tick, the longest tick after it, all of them, and the world's hash after the last. A
-- player's client has joined, so the packets are made too. Nothing rests (Threads.rest), so each is as long as it is in all. The base is of simple
-- fields (ground.luau), or the bench's factory, 3,695 buildings, with as many belts around it as are missing. `--way blast` has an explosion over all of the base instead. `--by function` says what those ticks did: its clocks make them longer. `--from` takes another checkout inside of this one.
-- `--falls` is Teams.FALLS, with which a base falls over some ticks. `--rounds` does all of it so often, and has the least of each time.
-- `--beside` does each round in another checkout too, in turns, and says that one first: on a machine that others use, no two runs are alike.
local process = require("@lune/process")
local loader = require("../bench/loader")
local Profiler = require("../bench/Profiler")

local options: { [string]: string } = {
	counts = "1000,2000,3695,6695",
	ticks = "400",
	way = "falls",
	ground = "fields",
	as = "server",
	by = "",
	from = "",
	falls = "0",
	beside = "",
	rounds = "1",
	rows = "14",
}
do
	local i = 1
	while i <= #process.args do
		local name = string.match(process.args[i], "^%-%-(%l+)$")
		if name == nil or options[name] == nil then
			print(`captures: no option {process.args[i]}`)
			process.exit(2)
		end
		options[name :: string] = process.args[i + 1]
		i += 2
	end
end
local ticks, rows = assert(tonumber(options.ticks)), assert(tonumber(options.rows))

local function profile(profiler: Profiler.Profiler, title: string)
	profiler:stop()
	local list = table.clone(profiler.rows)
	table.sort(list, function(a, b): boolean
		return a.own > b.own
	end)
	print(`  {title}`)
	for i = 1, math.min(rows, #list) do
		local row = list[i]
		if row.calls > 0 then
			print(
				string.format(
					"%10.1f ms own %10.1f ms in all %10d calls  %s",
					row.own * 1000,
					row.total * 1000,
					row.calls,
					row.name
				)
			)
		end
	end
end

print(
	"buildings   the fall, ms   the rest of its tick   the longest after it   at   all of them   derelict   left   hash"
)
type Result = {
	fall: number,
	first: number,
	longest: number,
	where: number,
	all: number,
	derelict: number,
	left: number,
	hash: string,
}

local function measure(count: number, from: string): Result
	local at = if from == "" then "" else `{from}/`
	local profiler = Profiler.new()
	local load = loader.new(options.as :: any, function(file, value)
		if options.by == "function" then
			profiler:watch(file, value)
		end
	end)
	local function own(path: string): any
		return load(at .. path)
	end
	local Team, Groups, Vars = own("src/core/game/Team"), own("src/core/gen/Groups"), own("src/core/Vars")
	local world: any, team: any
	if options.ground == "factory" then
		local scene = own("bench/scenarios/factory")
		world, team = scene.start(scene.seed), Team.sharded
		for tick = 1, 60 do
			scene.act(world, tick)
			world:step()
		end
		local tiles, belt = Vars.world.tiles, Vars.content:block("conveyor")
		for i = 0, tiles.width * tiles.height - 1 do
			if team:data().buildings.size >= count then
				break
			end
			local tile = tiles:get(i % tiles.width, i // tiles.width)
			if tile.build == nil and not tile:solid() then
				tile:setNet(belt, team, 0)
			end
		end
	else
		local drawn, finish = own("tools/captures/ground").draw(count, "crux")
		world, team = own("src/api").createWorld(drawn), Team.crux
		finish()
	end
	if options.falls ~= "0" then
		own("src/core/game/Teams").FALLS = assert(tonumber(options.falls))
	end
	world:step(30)
	assert(world:join({ id = "ana", name = "Ana", client = true }))
	world:step(5)
	assert(world:apply("ana", { type = "connectConfirm" }))
	world:step(30)
	world:packets("ana")
	if options.by == "function" then
		profiler:start()
	end
	local began = os.clock()
	if options.way == "blast" then
		local width, height = Vars.world:unitWidth(), Vars.world:unitHeight()
		own("src/core/entities/Damage").damage(nil, width / 2, height / 2, math.max(width, height), 1e6, true)
	else
		team:data():destroyToDerelict()
	end
	local fall = os.clock() - began
	if options.by == "function" then
		profile(profiler, `{count} buildings, the fall`)
		for _, row in profiler.rows do
			row.calls, row.own, row.total = 0, 0, 0
		end
		profiler:start()
	end
	began = os.clock()
	world:step()
	local first = os.clock() - began
	local derelict = 0
	for _, build in Groups.build do
		if build.team == Team.derelict then
			derelict += 1
		end
	end
	local longest, where, all = 0, 0, 0
	for tick = 1, ticks do
		began = os.clock()
		world:step()
		world:packets("ana")
		local took = os.clock() - began
		all += took
		if took > longest then
			longest, where = took, tick
		end
	end
	if options.by == "function" then
		profile(profiler, `{count} buildings, {ticks + 1} ticks after it, with the rest of its own`)
	end
	local result = {
		fall = fall,
		first = first,
		longest = longest,
		where = where,
		all = all,
		derelict = derelict,
		left = Groups.build:size(),
		hash = world:hash(),
	}
	world:close()
	return result
end

for _, text in string.split(options.counts, ",") do
	local count = assert(tonumber(text))
	local sides = if options.beside == "" then { options.from } else { options.beside, options.from }
	local best: { [string]: Result } = {}
	for _ = 1, assert(tonumber(options.rounds)) do
		for _, side in sides do
			local next = measure(count, side)
			local least = best[side]
			if least == nil then
				best[side] = next
				continue
			end
			assert(next.hash == least.hash, "another round, another world")
			if next.longest < least.longest then
				least.longest, least.where = next.longest, next.where
			end
			least.fall, least.first = math.min(least.fall, next.fall), math.min(least.first, next.first)
			least.all = math.min(least.all, next.all)
		end
	end
	for _, side in sides do
		local result = best[side]
		print(
			string.format(
				"%9d %14.1f %22.1f %22.1f %4d %13.1f %10d %6d   %s",
				count,
				result.fall * 1000,
				result.first * 1000,
				result.longest * 1000,
				result.where,
				result.all * 1000,
				result.derelict,
				result.left,
				result.hash
			)
		)
	end
end
