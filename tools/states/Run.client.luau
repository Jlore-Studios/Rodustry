--!strict
-- Rodustry: original file (GPL-3.0).
-- Runs the states beside the place's client, as the attributes of workspace say, and shows and prints what came out. In Studio's test they
-- can be changed as it runs, on the server's side too, and each new value of StatesRun begins another run:
--
--   StatesRun       any number but 0 begins a run. 0 waits for another
--   StatesOnly      which, with spaces between them: "empty menu entering small flying planets research base fight sector". All, if empty
--   StatesRounds    how many rounds, 5 (of each side, if there is a flag)
--   StatesSeconds   how long each is timed, 4
--   StatesCosts     how many more rounds say what a frame costs, 4 (of each side). None, if 0
--   StatesBurn      how many ms are burned in each frame of those, 20
--   StatesFlag      what the rounds switch, "core/graphics/FloorRenderer.jumps=false". Nothing, if empty
--   StatesLabel     which build it is, for whoever reads the result
--
-- The result is in the output, in the StringValue Result under ReplicatedStorage.RodustryStates on the client, and in a box on the screen that
-- it can be copied from (click it, Ctrl+A, Ctrl+C). That folder's attribute Now says what is played, and "done" after it.
--
-- The place has the game's client and what shows before it (ReplicatedFirst) switched off, and this switches them on: after the state "empty", which is the place
-- without them. That can be played once in each start of the place, so a run that comes later has the first one's.
--# selene: allow(undefined_variable)
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedFirst = game:GetService("ReplicatedFirst")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local folder = ReplicatedStorage:WaitForChild("RodustryStates")
local pulse = require(folder:WaitForChild("pulse")) :: any
local Results = require(folder:WaitForChild("Results")) :: any
local States = require(folder:WaitForChild("States")) :: any

local function said(name: string): any
	local value = workspace:GetAttribute(name)
	return if value == "" or value == 0 then nil else value
end

local function encode(value: any): string
	return HttpService:JSONEncode(value)
end

local gui: ScreenGui? = nil
local function show(text: string)
	local screen = Instance.new("ScreenGui")
	screen.Name, screen.DisplayOrder, screen.ResetOnSpawn = "RodustryStates", 1000, false
	local box = Instance.new("TextBox")
	box.Size, box.Position = UDim2.fromScale(0.8, 0.5), UDim2.fromScale(0.1, 0.25)
	box.BackgroundColor3, box.TextColor3 = Color3.new(0, 0, 0), Color3.new(1, 1, 1)
	box.TextXAlignment, box.TextYAlignment = Enum.TextXAlignment.Left, Enum.TextYAlignment.Top
	box.TextEditable, box.ClearTextOnFocus, box.MultiLine, box.ClipsDescendants = false, false, true, true
	box.TextSize = 12
	box.Font = Enum.Font.Code
	box.Text = text
	box.Parent = screen
	screen.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	gui = screen
end

-- Switches the game on, if it is still off.
local function wake()
	for _, script in
		{
			ReplicatedFirst:WaitForChild("RodustryFirst"),
			Players.LocalPlayer:WaitForChild("PlayerScripts"):WaitForChild("RodustryClient"),
		} :: { any }
	do
		script.Enabled = true
	end
end

local running, awake = false, false
local empty: any = nil
local function begin()
	if running then
		return
	elseif said("StatesRun") == nil then
		awake = true
		wake()
		return
	end
	running = true
	if gui ~= nil then
		gui:Destroy()
		gui = nil
	end
	local only, size = said("StatesOnly"), workspace.CurrentCamera.ViewportSize
	local groups: { string }? = if only ~= nil then string.split(only, " ") else nil
	local own = if groups ~= nil then table.find(groups, "empty") else nil
	if groups ~= nil and own ~= nil then
		table.remove(groups, own)
	end
	local burn, costs = said("StatesBurn") or 20, workspace:GetAttribute("StatesCosts")
	local options = {
		pulse = pulse,
		groups = groups,
		rounds = said("StatesRounds"),
		seconds = said("StatesSeconds"),
		costs = costs,
		burn = burn,
		scene = function(name: string)
			(folder:WaitForChild("Scene") :: RemoteFunction):InvokeServer(name)
		end,
		flag = said("StatesFlag"),
		about = {
			label = said("StatesLabel") or "",
			flag = said("StatesFlag") or "",
			seconds = said("StatesSeconds") or States.SECONDS,
			burn = burn,
			date = DateTime.now():ToIsoDate(),
			viewport = `{size.X}x{size.Y}`,
			device = if UserInputService.TouchEnabled then "touch" else "desktop",
			where = if RunService:IsStudio() then "Studio" else "app",
		},
		say = function(text: string)
			folder:SetAttribute("Now", text)
			print(`States: {text}`)
		end,
	}
	if not awake and (only == nil or own ~= nil) then
		empty = States.empty(options, function()
			RunService.RenderStepped:Wait()
		end)
	end
	awake = true
	wake()
	local Core = States.core()
	while Core.app == nil or Core.app.step == nil do
		task.wait(0.1)
	end
	local ok, run: any = pcall(States.start, options)
	local text: string
	if ok then
		while not run.done do
			task.wait(0.5)
		end
		if empty ~= nil then
			table.insert(run.result.rows, 1, empty)
		end
		text = Results.text(run.result, encode)
	else
		text = `FAILED {run}`
	end
	local value = (folder:FindFirstChild("Result") or Instance.new("StringValue")) :: StringValue
	value.Name, value.Value, value.Parent = "Result", text, folder
	-- A line each: the output cuts what is very long.
	for line in string.gmatch(text, "[^\n]+") do
		print(line)
	end
	show(text)
	folder:SetAttribute("Now", "done")
	running = false
end

workspace:GetAttributeChangedSignal("StatesRun"):Connect(begin)
begin()
