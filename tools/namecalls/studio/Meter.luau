--!strict
-- Rodustry: original file (GPL-3.0).
-- What tools/namecalls puts in the place of the client's calls of Roblox's methods: it makes them, and prints every ten seconds what they took. Two
-- looks at the clock are in each time, some 0.2 us. What waits (a remote's answer, an image from the net) isn't timed.
--# selene: allow(undefined_variable)
local SECONDS, ROWS = 10, 25

type Row = { name: string, calls: number, seconds: number, longest: number, what: string?, count: number }

local rows: { [string]: { [string]: Row } } = {}
local frames, script = 0, false

local function print10()
	local list: { Row }, calls, seconds = {}, 0, 0
	for _, methods in rows do
		for _, row in methods do
			if row.calls > 0 then
				table.insert(list, table.clone(row))
				calls += row.calls
				seconds += row.seconds
				row.calls, row.seconds, row.longest, row.count = 0, 0, 0, 0
			end
		end
	end
	table.sort(list, function(a, b)
		return if a.seconds ~= b.seconds then a.seconds > b.seconds else a.name < b.name
	end)
	local n = math.max(frames, 1)
	frames = 0
	local lines = {
		string.format("CALLS %.1f a frame, %.3f ms, over %d frames", calls / n, seconds / n * 1000, n),
		"  ms a frame  calls a frame  us each  longest us  what",
	}
	for i = 1, math.min(ROWS, #list) do
		local row = list[i]
		table.insert(
			lines,
			string.format(
				"  %10.4f  %13.2f  %7.1f  %10.0f  %s%s",
				row.seconds / n * 1000,
				row.calls / n,
				row.seconds / row.calls * 1e6,
				row.longest * 1e6,
				row.name,
				if row.what ~= nil then string.format(", %.0f %s a call", row.count / row.calls, row.what) else ""
			)
		)
	end
	print(table.concat(lines, "\n"))
end

local function start()
	script = true
	game:GetService("RunService").RenderStepped:Connect(function()
		frames += 1
	end)
	task.spawn(function()
		while true do
			task.wait(SECONDS)
			print10()
		end
	end)
end

local function done(row: Row, began: number, ...: any): ...any
	local took = os.clock() - began
	row.calls += 1
	row.seconds += took
	row.longest = math.max(row.longest, took)
	return ...
end

return function(at: any, method: string, line: string, ...: any): ...any
	if not script then
		start()
	end
	if
		string.find(method, "Async$") ~= nil
		or string.find(method, "^Wait") ~= nil
		or string.find(method, "^Invoke") ~= nil
	then
		return at[method](at, ...)
	end
	local methods = rows[line]
	if methods == nil then
		methods = {}
		rows[line] = methods
	end
	local row = methods[method]
	if row == nil then
		row = { name = `{method}, {line}`, calls = 0, seconds = 0, longest = 0, what = nil, count = 0 }
		methods[method] = row
	end
	if method == "BulkMoveTo" then
		row.what, row.count = "parts", row.count + #(...)
	elseif method == "WritePixelsBuffer" then
		local size = select(2, ...)
		row.what, row.count = "pixels", row.count + size.X * size.Y
	end
	return done(row, os.clock(), at[method](at, ...))
end
