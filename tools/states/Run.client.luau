--!strict
-- Rodustry: original file (GPL-3.0).
-- Runs the states beside the place's client, as the attributes of workspace say, and shows and prints what came out. In Studio's test they
-- can be changed as it runs, on the server's side too, and each new value of StatesRun begins another run:
--
--   StatesRun       any number but 0 begins a run. 0 waits for another
--   StatesOnly      which, with spaces between them: "menu small flying planets research". All, if empty
--   StatesRounds    how many rounds, 5 (of each side, if there is a flag)
--   StatesSeconds   how long each is timed, 4
--   StatesFlag      what the rounds switch, "core/graphics/FloorRenderer.jumps=false". Nothing, if empty
--   StatesLabel     which build it is, for whoever reads the result
--
-- The result is in the output, in the StringValue Result under ReplicatedStorage.RodustryStates on the client, and in a box on the screen that
-- it can be copied from (click it, Ctrl+A, Ctrl+C). That folder's attribute Now says what is played, and "done" after it.
--# selene: allow(undefined_variable)
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local folder = ReplicatedStorage:WaitForChild("RodustryStates")
local pulse = require(folder:WaitForChild("pulse")) :: any
local Results = require(folder:WaitForChild("Results")) :: any
local States = require(folder:WaitForChild("States")) :: any
local core = ReplicatedStorage:WaitForChild("Rodustry"):WaitForChild("core")
local Core = require(core:WaitForChild("arc"):WaitForChild("Core")) :: any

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

local running = false
local function begin()
	if running or said("StatesRun") == nil then
		return
	end
	running = true
	if gui ~= nil then
		gui:Destroy()
		gui = nil
	end
	while Core.app == nil or Core.app.step == nil do
		task.wait(0.1)
	end
	local only, size = said("StatesOnly"), workspace.CurrentCamera.ViewportSize
	local ok, run: any = pcall(States.start, {
		pulse = pulse,
		groups = if only ~= nil then string.split(only, " ") else nil,
		rounds = said("StatesRounds"),
		seconds = said("StatesSeconds"),
		flag = said("StatesFlag"),
		about = {
			label = said("StatesLabel") or "",
			flag = said("StatesFlag") or "",
			seconds = said("StatesSeconds") or States.SECONDS,
			date = DateTime.now():ToIsoDate(),
			viewport = `{size.X}x{size.Y}`,
			device = if UserInputService.TouchEnabled then "touch" else "desktop",
			where = if RunService:IsStudio() then "Studio" else "app",
		},
		say = function(text: string)
			folder:SetAttribute("Now", text)
			print(`States: {text}`)
		end,
	})
	local text: string
	if ok then
		while not run.done do
			task.wait(0.5)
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
