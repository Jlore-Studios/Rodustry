--!strict
-- Rodustry: original file (GPL-3.0).
-- NOT TO BE MERGED: switches that say what of the world's drawing costs Roblox its time, one thing taken away at a time, in a running
-- game. The picture is wrong with most of them. In Studio, with the client's side shown, set workspace's attribute RodustryTrial:
--
--   ""        the game as it is
--   "page"    every sprite shows the same image: nearly no draw calls, and as many parts, as large
--   "small"   every sprite is a quarter as wide and as high: hardly anything over anything else, and as many parts and calls
--   "half"    every second sprite isn't in the world: half of the parts, and fewer calls
--   "guis"    units' bodies aren't shown: no SurfaceGuis
--   "one"     a unit's body is one sprite, its type's, without weapons, outline and cell: what a sheet of whole bodies would leave
--   "legs"    insects have no legs, only their base
--   "none"    no sprite is in the world, and our script does all that it did
--   "run"     goes through WAYS by itself, in turns, and prints a table: some 3 minutes
--
-- Several go together: "page small".
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local rodustry = ReplicatedStorage:WaitForChild("Rodustry")
local Pictures = require(rodustry:WaitForChild("view"):WaitForChild("Pictures")) :: any

local Trials = {}

Trials.ATTRIBUTE = "RodustryTrial"
Trials.WAYS = { "", "one", "legs", "one legs", "guis", "half", "none" }
local ROUNDS, SETTLE, SECONDS = 4, 2, 4
-- How much smaller "small" is.
local SMALL = 0.25

Trials.on = {} :: { [string]: boolean }
-- Counts the switches: what was made before the last one is made anew.
Trials.version = 0
-- The image that all show with "page".
Trials.image = nil :: string?
local made = 0

function Trials.set(names: string)
	local on = {}
	for name in string.gmatch(names, "%a+") do
		on[name] = true
	end
	Trials.on = on
	Pictures.trial = on
	Trials.version += 1
	made = 0
end

-- What an uploaded image, or one made as the game runs, is shown by. nil: as it is.
function Trials.texture(image: string?): string?
	if Trials.image == nil and image ~= nil and image ~= "" then
		Trials.image = image
	end
	return if Trials.on.page then Trials.image else nil
end

function Trials.scale(): number
	return if Trials.on.small then SMALL else 1
end

-- Whether the next new part is to be in the world.
function Trials.there(): boolean
	made += 1
	return not Trials.on.none and not (Trials.on.half and made % 2 == 0)
end

type Row = { frames: { number }, cpu: number, gpu: number, draws: number, guis: number, primitives: number }

local function stat(name: string): number
	local ok, value: any = pcall(function(): any
		return (game:GetService("Stats") :: any)[name]
	end)
	return if ok and type(value) == "number" then value else 0
end

local function run()
	local RunService = game:GetService("RunService")
	local rows: { [string]: Row } = {}
	for round = 1, ROUNDS do
		-- Every other round goes backwards, so that a computer that slows down is as unkind to all.
		for n = 1, #Trials.WAYS do
			local way = Trials.WAYS[if round % 2 == 1 then n else #Trials.WAYS + 1 - n]
			local row = rows[way] or { frames = {}, cpu = 0, gpu = 0, draws = 0, guis = 0, primitives = 0 }
			rows[way] = row
			Trials.set(way)
			task.wait(SETTLE)
			local last, ends = os.clock(), os.clock() + SECONDS
			while last < ends do
				RunService.PreRender:Wait()
				local now = os.clock()
				table.insert(row.frames, (now - last) * 1000)
				last = now
				row.cpu += stat("RenderCPUFrameTime") * 1000
				row.gpu += stat("RenderGPUFrameTime") * 1000
				row.draws += stat("SceneDrawcallCount")
				row.guis += stat("UI3DDrawcallCount")
				row.primitives += stat("PrimitivesCount")
			end
		end
	end
	Trials.set("")
	local lines = {
		"| way | frames a second | ms a frame | 95 in 100 within | render cpu | render gpu | draw calls | of guis in the world | primitives |",
		"|---|---|---|---|---|---|---|---|---|",
	}
	for _, way in Trials.WAYS do
		local row = rows[way]
		local frames, sum = row.frames, 0
		for _, ms in frames do
			sum += ms
		end
		table.sort(frames)
		local n = #frames
		table.insert(
			lines,
			string.format(
				"| %s | %.1f | %.2f | %.2f | %.2f | %.2f | %d | %d | %d |",
				if way == "" then "as it is" else way,
				1000 * n / sum,
				sum / n,
				frames[math.ceil(n * 0.95)],
				row.cpu / n,
				row.gpu / n,
				row.draws // n,
				row.guis // n,
				row.primitives // n
			)
		)
	end
	local text = table.concat(lines, "\n")
	print(text)
	workspace:SetAttribute("RodustryTrials", text)
end

local running = false
function Trials.follow()
	if (workspace :: any).GetAttributeChangedSignal == nil then
		-- Not Roblox's.
		return
	end
	workspace:GetAttributeChangedSignal(Trials.ATTRIBUTE):Connect(function()
		local names = tostring(workspace:GetAttribute(Trials.ATTRIBUTE) or "")
		if running then
			return
		elseif names ~= "run" then
			Trials.set(names)
			return
		end
		running = true
		task.spawn(function()
			local ok, why: any = pcall(run :: any)
			running = false
			if not ok then
				Trials.set("")
				warn(`Trials: {why}`)
			end
		end)
	end)
end

return Trials
