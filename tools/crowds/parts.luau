--!strict
-- Rodustry: original file (GPL-3.0).
-- What tools/crowds takes a tick or a frame apart into, and its tables. A part that stands under another, further in, is one of that one's.
local process = require("@lune/process") :: any

local parts = {}

type Part = { name: string, ms: number, calls: number }
type Row = { name: string, deep: number, says: string }

-- A server's tick, as it goes. The names are the profiler's, but for those that split() gives.
local SERVER: { Row } = {
	{ name = "players.act", deep = 0, says = "what the players ask for" },
	{ name = "Logic.update", deep = 0, says = "the game" },
	{ name = "Trigger.update", deep = 1, says = "who listens to an update: paths that nobody follows any more" },
	{ name = "Teams.updateTeamStats", deep = 1, says = "the teams' units, counted and in trees" },
	{ name = "physics", deep = 1, says = "where units and bullets are, for the trees" },
	{ name = "effects", deep = 1, says = "effects" },
	{ name = "all", deep = 1, says = "entities that are no unit, building or bullet" },
	{ name = "units", deep = 1, says = "units" },
	{ name = "AIController.updateTargeting", deep = 2, says = "whom they aim at" },
	{ name = "AIController.updateMovement", deep = 2, says = "where they go" },
	{ name = "CommandAI.updateUnit", deep = 2, says = "those that were sent somewhere, both of it" },
	{ name = "WeaponsComp.update", deep = 2, says = "weapons" },
	{ name = "EntityCollisions.move", deep = 2, says = "moving along the walls" },
	{ name = "EntityCollisions.moveDelta", deep = 3, says = "" },
	{ name = "power", deep = 1, says = "power" },
	{ name = "buildings", deep = 1, says = "buildings" },
	{ name = "TurretBuild.findTarget", deep = 2, says = "whom turrets aim at" },
	{ name = "bullets fly", deep = 1, says = "bullets that fly" },
	{ name = "bullets hit", deep = 1, says = "whom they hit" },
	{ name = "Trigger.afterGameUpdate", deep = 1, says = "ways" },
	{ name = "Pathfinder.run", deep = 2, says = "the fields that all of a team follow" },
	{ name = "NetServer.update", deep = 0, says = "what the players are sent" },
	{ name = "EntityDeltas.write", deep = 1, says = "what is new for each of them" },
	{ name = "AsyncCore.begin", deep = 0, says = "units that push each other" },
	{ name = "PhysicsWorld.update", deep = 1, says = "" },
	{ name = "AvoidanceProcess.process", deep = 1, says = "" },
}

-- Which functions get a clock.
parts.CLOCKED = {} :: { [string]: boolean }
for _, row in SERVER do
	parts.CLOCKED[row.name] = true
end

-- Puts clocks where no function of a module is: around each of Logic's groups, and around who listens to an update.
function parts.split(load: (string) -> any, profiler: any)
	local Logic, Groups = load("src/core/core/Logic"), load("src/core/gen/Groups")
	local Events, EventType = load("src/core/arc/Events"), load("src/core/game/EventType")
	local function clocked(name: string, run: () -> ()): () -> ()
		return profiler:wrap(name, run)
	end
	-- What Logic does without them, to the same order.
	Logic.updateEffects = clocked("effects", function()
		Groups.effect:update()
	end)
	Logic.updateAll = clocked("all", function()
		Groups.all:update()
	end)
	Logic.updateUnits = clocked("units", function()
		Groups.unit:update()
	end)
	Logic.updateGraphs = clocked("power", function()
		Groups.powerGraph:update()
	end)
	Logic.updateBuildings = clocked("buildings", function()
		Groups.build:update()
	end)
	local fly = clocked("bullets fly", function()
		Groups.bullet:update()
	end)
	local hit = clocked("bullets hit", function()
		Groups.bullet:collide()
	end)
	Logic.updateBullets = function()
		fly()
		hit()
	end
	for _, group in { Groups.unit, Groups.bullet } do
		local update = group.updatePhysics
		group.updatePhysics = profiler:wrap("physics", function(self: any)
			update(self)
		end)
	end
	local fire = Events.fire
	local listened = {}
	for _, name in { "update", "afterGameUpdate" } do
		local trigger = EventType.Trigger[name]
		listened[trigger] = profiler:wrap(`Trigger.{name}`, function()
			fire(trigger)
		end)
	end
	Events.fire = function(event: any, ...: any)
		local known = listened[event]
		if known ~= nil then
			known()
		else
			fire(event, ...)
		end
	end
	local players = load("bench/players")
	players.act = profiler:wrap("players.act", players.act)
end

-- What tools/frame's meter printed, or nil if it is something else.
function parts.read(text: string, byFunction: boolean): any?
	local mean, middle, most, longest = string.match(
		text,
		": ([%d.]+) ms a frame, the middle one ([%d.]+), 95 in 100 within ([%d.]+), the longest ([%d.]+)"
	)
	if mean == nil then
		return nil
	end
	local rows: { Part } = {}
	local told: { [string]: number } = {}
	local where = ""
	for line in string.gmatch(text, "[^\n]+") do
		if string.find(line, "with what it calls", 1, true) then
			where = "stages"
		elseif string.find(line, "by own:", 1, true) then
			where = "own"
		elseif string.find(line, "by total:", 1, true) then
			where = "total"
		elseif string.find(line, "what Roblox was told", 1, true) then
			where = "told"
		elseif where == "stages" and not byFunction then
			local name, ms, calls = string.match(line, "^%s+(%S+)%s+([%d.]+)%s+([%d.]+)$")
			if name ~= nil then
				table.insert(rows, { name = name, ms = tonumber(ms) :: number, calls = tonumber(calls) :: number })
			end
		elseif where == "own" and byFunction then
			local own, _, calls, name = string.match(line, "^%s+([%d.]+)%s+([%d.]+)%s+([%d.]+)%s+(%S+)$")
			if name ~= nil then
				table.insert(rows, { name = name, ms = tonumber(own) :: number, calls = tonumber(calls) :: number })
			end
		elseif where == "told" then
			local count, name = string.match(line, "^%s+([%d.]+)%s+(.+)$")
			if count ~= nil then
				told[name] = tonumber(count) :: number
			end
		end
	end
	for name, count in string.gmatch(text, "([%a ]+): (%d+) commands on %d+ sprites") do
		told[`commands of{string.gsub(name, "^%s+", " ")}`] = tonumber(count) :: number
	end
	local units, bullets, seen = string.match(text, "CROWD (%d+) units, (%d+) bullets, (%d+) in view")
	return {
		units = tonumber(units),
		bullets = tonumber(bullets),
		seen = tonumber(seen),
		mean = tonumber(mean),
		middle = tonumber(middle),
		most = tonumber(most),
		longest = tonumber(longest),
		parts = rows,
		told = told,
	}
end

-- By how much something grows with the crowd: the exponent from the first size to the last.
function parts.growth(sizes: { number }, values: { number }): number?
	local first, last = values[1], values[#values]
	if #sizes < 2 or first <= 0 or last <= 0 then
		return nil
	end
	return math.log(last / first) / math.log(sizes[#sizes] / sizes[1])
end

local function line(sizes: { number }, name: string, values: { number }, digits: number, note: string)
	local cells = {}
	for _, value in values do
		table.insert(cells, string.format(`%9.{digits}f`, value))
	end
	local growth = parts.growth(sizes, values)
	print(
		string.format(
			"%-34s %s %7s  %s",
			name,
			table.concat(cells, " "),
			if growth ~= nil then string.format("%.2f", growth) else "",
			note
		)
	)
end

function parts.print(sizes: { number }, runs: { any }, client: boolean, byFunction: boolean, most: number)
	local head = {}
	for _, size in sizes do
		table.insert(head, string.format("%9d", size))
	end
	local what = if client then "a frame" else "a tick"
	print(string.format("%-34s %s %7s", `units, and ms {what}`, table.concat(head, " "), "growth"))
	local function each(name: string, field: string, digits: number)
		local values = {}
		for i, run in runs do
			values[i] = run[field] or 0
		end
		line(sizes, name, values, digits, "")
	end
	each(what, "mean", 2)
	each("  the middle one", "middle", 2)
	each("  95 in 100 within", "most", 2)
	each("  the longest", "longest", 2)
	if not client then
		each("  the longest as they meet", "opening", 2)
	end

	local found: { [string]: { [number]: Part } } = {}
	local names: { string } = {}
	for i, run in runs do
		for _, part in run.parts :: { Part } do
			if found[part.name] == nil then
				found[part.name] = {}
				table.insert(names, part.name)
			end
			local before = found[part.name][i]
			-- One name can be two functions', of a class and of another in the same file.
			found[part.name][i] = if before == nil
				then part
				else { name = part.name, ms = before.ms + part.ms, calls = before.calls + part.calls }
		end
	end
	local function values(name: string, field: string): { number }
		local out = {}
		for i in runs do
			local part: any = found[name] ~= nil and found[name][i] or nil
			out[i] = if part ~= nil then part[field] else 0
		end
		return out
	end
	if byFunction then
		table.sort(names, function(a, b)
			local x, y = values(a, "ms")[#runs], values(b, "ms")[#runs]
			return if x == y then a < b else x > y
		end)
		print("\nby a function's own time. calls: at each size")
		for i = 1, math.min(most, #names) do
			local calls = {}
			for _, count in values(names[i], "calls") do
				table.insert(calls, string.format("%.0f", count))
			end
			line(sizes, names[i], values(names[i], "ms"), 3, table.concat(calls, " "))
		end
		return
	end
	if client then
		for _, name in names do
			line(sizes, name, values(name, "ms"), 2, "")
		end
	else
		local top = {}
		for _, row in SERVER do
			if found[row.name] ~= nil then
				line(sizes, string.rep("  ", row.deep) .. row.name, values(row.name, "ms"), 2, row.says)
				if row.deep == 0 then
					for i, ms in values(row.name, "ms") do
						top[i] = (top[i] or 0) + ms
					end
				end
			end
		end
		local rest = {}
		for i, run in runs do
			rest[i] = math.max(0, run.mean - (top[i] or 0))
		end
		line(sizes, "all else", rest, 2, "")
	end
	print("")
	each("bullets", "bullets", 0)
	if client then
		each("units in view", "seen", 0)
		local told: { [string]: boolean } = {}
		local all = {}
		for _, run in runs do
			for name in run.told do
				if not told[name] then
					told[name] = true
					table.insert(all, name)
				end
			end
		end
		local function count(name: string): { number }
			local out = {}
			for i, run in runs do
				out[i] = run.told[name] or 0
			end
			return out
		end
		table.sort(all, function(a, b)
			local x, y = count(a)[#runs], count(b)[#runs]
			return if x == y then a < b else x > y
		end)
		print("what Roblox was told, a frame:")
		for i = 1, math.min(tonumber(process.env.ROWS) or 12, #all) do
			line(sizes, string.sub(all[i], 1, 34), count(all[i]), 1, "")
		end
	else
		for i, run in runs do
			print(`the world of {sizes[i]} ends as {run.hash}`)
		end
	end
end

return parts
