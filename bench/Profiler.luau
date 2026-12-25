--!strict
-- Rodustry: original file (GPL-3.0).
-- Where the time goes, by function: how often each is called, its own time, and its time with what it calls. Lune has no
-- profiler, so this puts a clock around every function that a module returns, before any other module sees it.
--
-- A module's local functions count for whoever calls them, and so do those of src/core/java (Num's), which are frozen. The
-- clock itself takes about 0.3 us a call, which can be three times the tick it measures. start() finds out how much, and
-- every time is without it, as well as that can be told: prove a gain with the bench itself.
--
-- With of = "memory", a row's own and total are KB allocated instead of seconds. The collector frees some meanwhile, which
-- hides a part of what is allocated.
local Profiler = {}
Profiler.__index = Profiler

export type Row = { name: string, calls: number, own: number, total: number, depth: number }

export type Profiler = typeof(setmetatable(
	{} :: {
		rows: { Row },
		on: boolean,
		clock: () -> number,
		-- What a wrapped call costs besides the function's own work: what its own two readings catch of it, and what they
		-- don't, which its caller's do.
		within: number,
		around: number,
		-- Each function's own to its wrapped one, and the modules that were watched.
		wrapped: { [any]: any },
		modules: { any },
		of: "time" | "memory",
		-- Who hears of each call that is over: its row, when it began, its time and its own time (tools/frame/spikes).
		heard: ((row: Row, started: number, took: number, own: number) -> ())?,
	},
	Profiler
))

-- now is another clock than os.clock.
function Profiler.new(of: ("time" | "memory")?, now: (() -> number)?): Profiler
	local clock = if of == "memory"
		then function(): number
			return collectgarbage("count")
		end
		else now or os.clock
	return setmetatable({
		rows = {},
		on = false,
		clock = clock,
		within = 0,
		around = 0,
		wrapped = {},
		modules = {},
		of = of or "time" :: any,
		heard = nil :: any,
	}, Profiler)
end

-- By depth, for the calls that run: what the calls inside took, and what the profiler's own work in them took.
local inside: { number } = table.create(256, 0)
local spent: { number } = table.create(256, 0)
local top = 0

function Profiler.wrap(self: Profiler, name: string, fn: (...any) -> ...any): (...any) -> ...any
	local row: Row = { name = name, calls = 0, own = 0, total = 0, depth = 0 }
	table.insert(self.rows, row)
	local clock = self.clock

	local function done(level: number, started: number, ...: any): ...any
		local took = math.max(clock() - started - self.within - spent[level], 0)
		local own = math.max(took - inside[level], 0)
		row.calls += 1
		row.own += own
		row.depth -= 1
		if row.depth == 0 then
			row.total += took
		end
		top = level - 1
		if top > 0 then
			inside[top] += took
			spent[top] += spent[level] + self.within + self.around
		end
		if self.heard ~= nil then
			self.heard(row, started, took, own)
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
		spent[level] = 0
		row.depth += 1
		return done(level, clock(), fn(...))
	end
end

-- What the loader calls with each module. With only, a function gets a clock if its name, "Logic.update", is in that.
function Profiler.watch(self: Profiler, file: string, module: any, only: { [string]: boolean }?)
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
				if only == nil or only[`{prefix}.{name}`] then
					local clocked = self:wrap(`{prefix}.{name}`, value)
					self.wrapped[value] = clocked
					holder[name] = clocked
				end
			elseif type(value) == "table" and depth < 1 and rawget(value, "__index") ~= nil then
				-- A nested class: Conveyor.ConveyorBuild.
				wrapAll(if name == "buildClass" then `{short}Build` else name, value, depth + 1)
			end
		end
	end
	wrapAll(short, module, 0)
	table.insert(self.modules, module)
end

-- A module may keep another's function to know it by, as QuadTree.sized does HitboxComp's hitbox, and took it before that had its
-- clock. Without this the two would no longer be the same, and a profile would show the long way round where the game goes the short one.
-- Neighbors has them as keys.
local function mend(self: Profiler)
	local function each(holder: any, deeper: boolean)
		local keys: { any } = {}
		for name in next, holder do
			if type(name) == "function" and self.wrapped[name] ~= nil then
				table.insert(keys, name)
			end
		end
		for _, key in keys do
			holder[self.wrapped[key]] = holder[key]
		end
		for name, value in next, holder do
			if type(value) == "function" and self.wrapped[value] ~= nil then
				holder[name] = self.wrapped[value]
			elseif deeper and type(value) == "table" and getmetatable(value) == nil and not table.isfrozen(value) then
				each(value, false)
			end
		end
	end
	for _, module in self.modules do
		each(module, true)
	end
end

-- Finds out what a wrapped call costs, from many of a function that does nothing.
local function calibrate(self: Profiler)
	local CALLS = 200000
	local probe = Profiler.new("time", self.clock)
	probe.on = true
	local function nothing(value: any): any
		return value
	end
	local wrapped = probe:wrap("nothing", nothing)
	local function loop(fn: (any) -> any): number
		local started = os.clock()
		for i = 1, CALLS do
			fn(i)
		end
		return os.clock() - started
	end
	local plain, whole = math.huge, math.huge
	local within = math.huge
	for _ = 1, 5 do
		probe.rows[1].own = 0
		plain = math.min(plain, loop(nothing))
		whole = math.min(whole, loop(wrapped))
		within = math.min(within, probe.rows[1].own)
	end
	self.within = within / CALLS
	self.around = math.max(whole - plain - within, 0) / CALLS
end

function Profiler.start(self: Profiler)
	mend(self)
	if self.of == "time" and self.within == 0 then
		calibrate(self)
	end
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
