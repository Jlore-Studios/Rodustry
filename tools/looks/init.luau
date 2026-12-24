--!strict
-- Rodustry: original file (GPL-3.0).
-- Who looks for whom, in one of the bench's worlds: how many looks a tick has, by who asks, what they go through, how many
-- find nobody, and of the looks for a target how many find the same as last time.
--
--   lune run tools/looks hex [--ticks 120] [--warm 60]
--
-- A look is a call of Units, BlockIndexer, EntityGroup or QuadTree from anywhere else. Its time has what it calls in it, the
-- asker's own filters too, and is told interpreted, as a client and a server without native code have it. `through` is how many
-- units or buildings a look asks where they are, and `nodes` how many squares of a tree it opens.
local process = require("@lune/process")
local loader = require("../bench/loader")
local pulse: () -> number = loader.new("none")("bench/pulse")

local options: { [string]: number } = { ticks = 120, warm = 60 }
local scenarioName = "hex"
do
	local i = 1
	while i <= #process.args do
		local name = string.match(process.args[i], "^%-%-(%l+)$")
		if name == nil then
			scenarioName = process.args[i]
		else
			i += 1
			assert(options[name], `no option --{name}`)
			options[name] = assert(tonumber(process.args[i]), `--{name} takes a number`)
		end
		i += 1
	end
end

type Row = {
	calls: number,
	ms: number,
	nobody: number,
	through: number,
	nodes: number,
	found: number,
	worst: number,
	now: number,
}
local rows: { [string]: Row } = {}
-- Of who looks for a target: how often it was the same as last time, by who asks.
type Again = { calls: number, ms: number, nobody: number, still: number, same: number, last: { [any]: any } }
local again: { [string]: Again } = {}

local on, depth = false, 0
local nodes, through, found = 0, 0, 0

local function rowOf(name: string): Row
	local row = rows[name]
	if row == nil then
		row = { calls = 0, ms = 0, nobody = 0, through = 0, nodes = 0, found = 0, worst = 0, now = 0 }
		rows[name] = row
	end
	return row
end

-- The first function up the stack that is none of those that only pass a question on.
local OURS =
	{ "tools/looks", "entities/Units.luau", "ai/BlockIndexer.luau", "geom/QuadTree.luau", "entities/EntityGroup.luau" }
local function asker(): string
	for level = 3, 30 do
		local source, name, line = debug.info(level, "snl")
		if source == nil then
			break
		end
		local ours = false
		for _, part in OURS do
			if string.find(source, part, 1, true) ~= nil then
				ours = true
			end
		end
		if not ours and source ~= "[C]" then
			local file = string.match(source, "([%w]+)%.luau") or source
			return `{file}.{if name ~= nil and name ~= "" then name else line}`
		end
	end
	return "?"
end

-- What a tree's walk goes through, as QuadTree's does.
local function walk(tree: any, x: number, y: number, right: number, top: number)
	nodes += 1
	through += tree.objects.size
	if tree.leaf then
		return
	end
	for _, child in { tree.topLeft, tree.topRight, tree.botLeft, tree.botRight } do
		local b = child.bounds
		if child.totalObjects > 0 and b.x < right and b.x + b.width > x and b.y < top and b.y + b.height > y then
			walk(child, x, y, right, top)
		end
	end
end

local spent = 0
local function watch(class: any, kind: string, name: string, returns: boolean)
	local real = class[name]
	if real == nil then
		return
	end
	class[name] = function(...: any): ...any
		if not on then
			return real(...)
		end
		if kind == "tree" then
			local began = os.clock()
			local tree, a, b, c, d, e = ...
			if type(a) == "number" then
				walk(tree, a, b, a + c, b + d)
			else
				walk(tree, a.x, a.y, a.x + a.width, a.y + a.height)
			end
			local _ = e
			spent += os.clock() - began
		end
		if depth > 0 then
			return real(...)
		end
		local who = `{asker()} > {name}`
		nodes, through, found, spent = 0, 0, 0, 0
		depth = 1
		local began = os.clock()
		local out = table.pack(real(...))
		local took = (os.clock() - began - spent) * 1000
		depth = 0
		local row = rowOf(who)
		row.calls += 1
		row.ms += took
		row.now += took
		row.through += through
		row.nodes += nodes
		if returns and (out[1] == nil or out[1] == false or (type(out[1]) == "table" and out[1].size == 0)) then
			row.nobody += 1
		end
		return table.unpack(out, 1, out.n)
	end
end

-- Who looks for a target, by what it is known: the method, and what of its arguments and of itself says who.
local function look(class: any, name: string, label: string, key: (...any) -> any, result: ((...any) -> any)?)
	local real = class[name]
	class[name] = function(...: any): ...any
		if not on then
			return real(...)
		end
		local began = os.clock()
		local out = table.pack(real(...))
		local took = (os.clock() - began) * 1000
		local row = again[label]
		if row == nil then
			row = { calls = 0, ms = 0, nobody = 0, still = 0, same = 0, last = {} }
			again[label] = row
		end
		local who = key(...)
		local target = if result ~= nil then result(...) else out[1]
		if target == nil then
			target = false
		end
		row.calls += 1
		row.ms += took
		if target == false then
			row.nobody += 1
			if row.last[who] == false then
				row.still += 1
			end
		elseif row.last[who] == target then
			row.same += 1
		end
		row.last[who] = target
		return table.unpack(out, 1, out.n)
	end
end

local function place(_self: any, unit: any, x: number, y: number): any
	-- a weapon of a unit: its mounts are at places of their own around it, that turn with it
	return `{unit.id}/{math.round(math.sqrt((x - unit.x) ^ 2 + (y - unit.y) ^ 2))}/{x > unit.x}`
end

local load = loader.new("none", function(file: string, value: any)
	if file == "src/core/entities/Units.luau" then
		for _, name in
			{
				"closestTarget",
				"bestTarget",
				"closestEnemy",
				"bestEnemy",
				"closest",
				"closestOverlap",
				"findDamagedTile",
			}
		do
			watch(value, "units", name, true)
		end
		for _, name in
			{ "findAllyTile", "findEnemyTile", "closestBuilding", "nearEnemy", "nearbyCheck", "any", "anyEntities" }
		do
			watch(value, "units", name, true)
		end
		for _, name in { "nearby", "nearbyEnemies", "nearbyBuildings", "count" } do
			watch(value, "units", name, false)
		end
	elseif file == "src/core/ai/BlockIndexer.luau" then
		for _, name in { "findEnemyTile", "findTile", "eachBlock", "findClosestFlag" } do
			watch(value, "indexer", name, true)
		end
		watch(value, "indexer", "allBuildings", false)
		watch(value, "indexer", "getEnemy", true)
	elseif file == "src/core/entities/EntityGroup.luau" then
		watch(value, "group", "intersect", true)
		watch(value, "group", "intersectBoolf", true)
	elseif file == "src/core/arc/math/geom/QuadTree.luau" then
		watch(value, "tree", "intersect", false)
		watch(value, "tree", "intersectBoolf", true)
		watch(value, "tree", "any", true)
	elseif file == "src/core/world/blocks/defense/turrets/Turret.luau" then
		look(value.TurretBuild, "findTarget", "turrets", function(self: any): any
			return self
		end, function(self: any): any
			return self.target
		end)
	elseif file == "src/core/type/Weapon.luau" then
		look(value, "findTarget", "weapons that aim by themselves", place)
	elseif file == "src/core/entities/units/AIController.luau" then
		look(value, "target", "units, each weapon and the unit itself", function(self: any, x: number, y: number): any
			return place(self, self.unit, x, y)
		end)
	end
end)

local scenario = load(`bench/scenarios/{scenarioName}`)
local world = scenario.start(scenario.seed)
load("src/api").settleClasses()
for tick = 1, options.warm do
	scenario.act(world, tick)
	world:step()
end
on = true
local sum, pulses = 0, {}
for tick = options.warm + 1, options.warm + options.ticks do
	scenario.act(world, tick)
	local began = os.clock()
	world:step()
	sum += (os.clock() - began) * 1000
	for _, row in rows do
		row.worst = math.max(row.worst, row.now)
		row.now = 0
	end
	if tick % 5 == 0 then
		table.insert(pulses, pulse())
	end
end
on = false
table.sort(pulses)

local names = {}
local all = 0
for name, row in rows do
	table.insert(names, name)
	all += row.ms
end
table.sort(names, function(a, b)
	return rows[a].ms > rows[b].ms
end)
local n = options.ticks
print(
	string.format(
		"%s, ticks %d to %d, %d units: a tick %.2f ms with the counting in it, looks %.2f of them. A pulse %.2f ms",
		scenarioName,
		options.warm + 1,
		options.warm + n,
		world:status().units,
		sum / n,
		all / n,
		pulses[#pulses // 2 + 1]
	)
)
print("  ms a tick   worst   looks   us each   nobody %   through   nodes")
for i, name in names do
	if i > 30 then
		break
	end
	local row = rows[name]
	print(
		string.format(
			"%11.3f %7.2f %7.1f %9.1f %10.0f %9.1f %7.1f  %s",
			row.ms / n,
			row.worst,
			row.calls / n,
			row.ms / row.calls * 1000,
			row.nobody / row.calls * 100,
			row.through / row.calls,
			row.nodes / row.calls,
			name
		)
	)
end
print("\nLooks for a target, of 100: nobody, nobody again, the same one again")
for name, row in again do
	print(
		string.format(
			"%11.3f ms, %6.1f looks a tick: %3.0f %3.0f %3.0f  %s",
			row.ms / n,
			row.calls / n,
			row.nobody / row.calls * 100,
			row.still / row.calls * 100,
			row.same / row.calls * 100,
			name
		)
	)
end
scenario.stop(world)
