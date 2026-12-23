--!strict
-- Rodustry: original file (GPL-3.0).
-- Where the time goes, by function: how often each is called, its own time, and its time with what it calls. Lune has no
-- profiler, so this puts a clock around every function that a module returns, before any other module sees it.
--
-- A module's local functions count for whoever calls them, and so does a function that a frozen table holds. The clock
-- itself takes time, about 0.3 us a call, most of which counts for the caller: read a function that makes many small
-- calls with that in mind, and prove every gain with the bench itself.
local Profiler = {}
Profiler.__index = Profiler

export type Row = { name: string, calls: number, own: number, total: number, depth: number }

export type Profiler = typeof(setmetatable(
	{} :: {
		rows: { Row },
		on: boolean,
	},
	Profiler
))

local clock = os.clock

function Profiler.new(): Profiler
	return setmetatable({ rows = {}, on = false }, Profiler)
end

-- The time that calls inside the running ones took, by depth.
local inside: { number } = table.create(256, 0)
local top = 0

function Profiler.wrap(self: Profiler, name: string, fn: (...any) -> ...any): (...any) -> ...any
	local row: Row = { name = name, calls = 0, own = 0, total = 0, depth = 0 }
	table.insert(self.rows, row)

	local function done(level: number, started: number, ...: any): ...any
		local took = clock() - started
		row.calls += 1
		row.own += took - inside[level]
		row.depth -= 1
		if row.depth == 0 then
			row.total += took
		end
		top = level - 1
		if top > 0 then
			inside[top] += took
		end
		return ...
	end

	return function(...: any): ...any
		if not self.on then
			return fn(...)
		end
		top += 1
		local level = top
		inside[level] = 0
		row.depth += 1
		return done(level, clock(), fn(...))
	end
end

-- What the loader calls with each module.
function Profiler.watch(self: Profiler, file: string, module: any)
	if type(module) ~= "table" or table.isfrozen(module) or string.sub(file, 1, 6) == "bench/" then
		return
	end
	local short = string.match(file, "([^/]+)%.luau$") or file
	local seen: { [any]: boolean } = {}
	local function wrapAll(prefix: string, holder: any, depth: number)
		if seen[holder] or table.isfrozen(holder) then
			return
		end
		seen[holder] = true
		local names: { string } = {}
		for name, value in next, holder do
			if type(name) == "string" and (type(value) == "function" or type(value) == "table") then
				table.insert(names, name)
			end
		end
		for _, name in names do
			local value = rawget(holder, name)
			-- A function of another module, copied here, has its clock already.
			if type(value) == "function" and debug.info(value, "s") == debug.info(1, "s") then
				continue
			elseif type(value) == "function" and debug.info(value, "s") ~= "[C]" then
				holder[name] = self:wrap(`{prefix}.{name}`, value)
			elseif type(value) == "table" and depth < 1 and rawget(value, "__index") ~= nil then
				-- A nested class: Conveyor.ConveyorBuild.
				wrapAll(if name == "buildClass" then `{short}Build` else name, value, depth + 1)
			end
		end
	end
	wrapAll(short, module, 0)
end

function Profiler.start(self: Profiler)
	for _, row in self.rows do
		row.calls, row.own, row.total, row.depth = 0, 0, 0, 0
	end
	top = 0
	self.on = true
end

function Profiler.stop(self: Profiler)
	self.on = false
end

-- The functions that took the most, by their own time or in total.
function Profiler.top(self: Profiler, by: "own" | "total", count: number): { Row }
	local sorted = table.clone(self.rows)
	table.sort(sorted, function(a: any, b: any)
		if a[by] ~= b[by] then
			return a[by] > b[by]
		end
		return a.name < b.name
	end)
	return table.move(sorted, 1, math.min(count, #sorted), 1, {})
end

return Profiler
