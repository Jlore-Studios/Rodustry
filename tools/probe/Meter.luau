--!strict
-- Rodustry: original file (GPL-3.0).
-- Times what Roblox itself has to do for a scene, for tools/probe's probes. It tries ways one after the other, and in each
-- frame an empty loop takes the place of the game's script: what a way's own step takes counts toward the loop's LOOP ms, so
-- a frame differs from the empty scene's only by Roblox's work.
--
--   Meter.run(name, ways, options) -> { rows = { Row }, text = string }
--
-- A way makes its scene in a folder and may return a step, which each frame calls. The empty scene is timed before the first
-- way, after every EVERY and at the end, and a way's `more` is what its frame takes over the empty ones around it.
--# selene: allow(undefined_variable)
local Lighting = game:GetService("Lighting")
local RunService = game:GetService("RunService")
local Stats = game:GetService("Stats")

local Meter = {}

-- What our script took of a frame in the fight on 2026-12-24, in ms.
local LOOP = 18
-- How long a way stands before it is timed, and is timed, in seconds. And how long the scene is empty after it.
local SETTLE, SECONDS, AFTER = 1.5, 3, 0.4
local EVERY = 4
-- By how much the empty scenes of a run may differ, in ms, before its text says so.
local DRIFT = 1

export type Way = {
	name: string,
	-- Makes the scene. May yield. The second function takes away what isn't in the folder.
	-- A step that returns true did what isn't to be timed.
	make: (folder: Folder) -> (((frame: number) -> ...any)?, (() -> ())?),
}

export type Options = { loop: number?, seconds: number?, settle: number?, look: (() -> ())? }

export type Row = {
	way: string,
	-- All in ms: the mean frame, the ones that 90 and 99 in 100 are within, what it is over an empty scene's, what the step
	-- took of the loop, and what Roblox says that drawing took of the processor and of the graphics card.
	frame: number,
	p90: number,
	p99: number,
	more: number,
	step: number,
	cpu: number,
	gpu: number,
	-- Calls to the graphics card for the world, and for what guis show in it.
	draws: number,
	guiDraws: number,
	parts: number,
	failed: string?,
}

-- The game's camera (roblox/client/render/CameraRig and roblox/shared/Space): straight down from 400 studs, seeing HIGH studs
-- from the top of the screen to its bottom. A tile is 0.4 studs, and north is -Z.
Meter.HIGH = 10
Meter.TILE = 0.4
Meter.LEVEL = 0.03

function Meter.stage()
	local camera = workspace.CurrentCamera
	camera.CameraType = Enum.CameraType.Scriptable
	camera.FieldOfViewMode = Enum.FieldOfViewMode.Vertical
	camera.FieldOfView = math.deg(2 * math.atan(Meter.HIGH / 2 / 400))
	camera.CFrame =
		CFrame.fromMatrix(Vector3.new(0, 400, 0), Vector3.new(1, 0, 0), Vector3.new(0, 0, -1), Vector3.new(0, 1, 0))
	Lighting.Ambient = Color3.new(1, 1, 1)
	Lighting.OutdoorAmbient = Color3.new(1, 1, 1)
	Lighting.Brightness = 0
	if workspace:FindFirstChild("ProbeGround") == nil then
		local ground = Instance.new("Part")
		ground.Name = "ProbeGround"
		ground.Anchored = true
		ground.CanCollide, ground.CanTouch, ground.CanQuery, ground.CastShadow = false, false, false, false
		ground.Color = Color3.new(0.1, 0.1, 0.12)
		ground.Size = Vector3.new(2048, 0.05, 2048)
		ground.CFrame = CFrame.new(0, -1, 0)
		ground.Parent = workspace
	end
end

local function stat(name: string): number
	local ok, value = pcall(function(): any
		return (Stats :: any)[name]
	end)
	return if ok and type(value) == "number" then value else 0
end

type Sums = { cpu: number, gpu: number, draws: number, guiDraws: number, step: number }

local function time(step: ((frame: number) -> ...any)?, loop: number, seconds: number): ({ number }, Sums, string?)
	local frames: { number } = {}
	local sums: Sums = { cpu = 0, gpu = 0, draws = 0, guiDraws = 0, step = 0 }
	local last: number? = nil
	local count, failed = 0, nil :: string?
	-- How many frames from now on aren't timed.
	local skip = 0
	local began = os.clock()
	local connection = RunService.PreRender:Connect(function()
		local start = os.clock()
		if last ~= nil and skip > 0 then
			skip -= 1
		elseif last ~= nil then
			table.insert(frames, (start - last) * 1000)
			-- Roblox has these in seconds.
			sums.cpu += stat("RenderCPUFrameTime") * 1000
			sums.gpu += stat("RenderGPUFrameTime") * 1000
			sums.draws += stat("SceneDrawcallCount")
			sums.guiDraws += stat("UI3DDrawcallCount")
		end
		last = start
		count += 1
		if step ~= nil and failed == nil then
			local ok, why: any = pcall(step :: any, count)
			if ok and why == true then
				skip = 2
			end
			if not ok then
				failed = tostring(why)
			end
			sums.step += (os.clock() - start) * 1000
		end
		local ms = 0
		while ms < loop do
			ms = (os.clock() - start) * 1000
		end
	end)
	while os.clock() - began < seconds do
		task.wait()
	end
	connection:Disconnect()
	return frames, sums, failed
end

local function rowOf(
	name: string,
	step: ((frame: number) -> ...any)?,
	loop: number,
	seconds: number,
	folder: Folder
): Row
	local parts = 0
	for _, object in folder:GetDescendants() do
		if object:IsA("BasePart") then
			parts += 1
		end
	end
	local frames, sums, failed = time(step, loop, seconds)
	local n = math.max(1, #frames)
	local sum = 0
	for _, ms in frames do
		sum += ms
	end
	table.sort(frames)
	return {
		way = name,
		frame = sum / n,
		p90 = frames[math.ceil(n * 0.9)] or 0,
		p99 = frames[math.ceil(n * 0.99)] or 0,
		more = 0,
		step = sums.step / n,
		cpu = sums.cpu / n,
		gpu = sums.gpu / n,
		draws = sums.draws / n,
		guiDraws = sums.guiDraws / n,
		parts = parts,
		failed = failed,
	}
end

function Meter.text(name: string, rows: { Row }): string
	local size = workspace.CurrentCamera.ViewportSize
	local lines = {
		`### {name}, viewport {size.X}x{size.Y}`,
		"",
		"| way | more | frame | p90 | p99 | step | cpu | gpu | draws | gui draws | parts |",
		"|---|---|---|---|---|---|---|---|---|---|---|",
	}
	for _, row in rows do
		table.insert(
			lines,
			string.format(
				"| %s | %.2f | %.2f | %.2f | %.2f | %.2f | %.2f | %.2f | %d | %d | %d |",
				row.way .. (if row.failed ~= nil then ` FAILED: {row.failed}` else ""),
				row.more,
				row.frame,
				row.p90,
				row.p99,
				row.step,
				row.cpu,
				row.gpu,
				row.draws,
				row.guiDraws,
				row.parts
			)
		)
	end
	return table.concat(lines, "\n")
end

function Meter.run(name: string, ways: { Way }, options: Options?): { rows: { Row }, text: string }
	Meter.stage()
	local given: Options = options or {}
	local loop, seconds, settle = given.loop or LOOP, given.seconds or SECONDS, given.settle or SETTLE
	if given.look ~= nil then
		given.look()
	end
	local rows: { Row } = {}
	-- Where the empty ones are among the rows.
	local empties: { number } = {}
	local function empty()
		local folder = Instance.new("Folder")
		table.insert(rows, rowOf("(empty)", nil, loop, seconds, folder))
		table.insert(empties, #rows)
	end
	task.wait(settle)
	empty()
	for n, way in ways do
		local folder = Instance.new("Folder")
		folder.Name = "Probe"
		local ok, step: any, clean: any = pcall(way.make :: any, folder)
		folder.Parent = workspace
		if ok then
			task.wait(settle)
			table.insert(rows, rowOf(way.name, step, loop, seconds, folder))
		else
			local row = rowOf(way.name, nil, loop, 0.2, folder)
			row.failed = tostring(step)
			table.insert(rows, row)
		end
		folder:Destroy()
		if ok and clean ~= nil then
			clean()
		end
		task.wait(AFTER)
		if n % EVERY == 0 or n == #ways then
			task.wait(AFTER)
			empty()
		end
	end
	for n, row in rows do
		-- The empty scene's frame at that time, between the ones before and after.
		local before, after = 1, #rows
		for _, at in empties do
			if at <= n then
				before = at
			end
			if at >= n then
				after = at
				break
			end
		end
		local share = if after == before then 0 else (n - before) / (after - before)
		row.more = row.frame - (rows[before].frame * (1 - share) + rows[after].frame * share)
	end
	local text = Meter.text(name, rows)
	local least, most = math.huge, 0
	for _, at in empties do
		least, most = math.min(least, rows[at].frame), math.max(most, rows[at].frame)
	end
	if most - least > DRIFT then
		text ..= string.format(
			"\n\nThe empty scene took from %.1f to %.1f ms: something else kept the computer busy, so the rows are no better than that. Run it again.",
			least,
			most
		)
	end
	print(text)
	return { rows = rows, text = text }
end

return Meter
