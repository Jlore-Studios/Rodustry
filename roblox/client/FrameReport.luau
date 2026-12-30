--!strict
-- Rodustry: original file (GPL-3.0).
-- Counts this client's frames by what it shows (src/api/FrameReport), and tells the server now and then, if the place wants it (Server.start's
-- frameReport; docs/API.md, "How it runs for your players"). If not, the server has no remote for it, and nothing here runs in any frame.
--
--   FrameReport.follow(app, behind)      once the app is there (host/HostApplication). behind: whether the world is behind a menu of the place's
--
-- A frame is from one RenderStepped to the next, and counts for what the client shows as its own script in it is done: so the frame in which a dialog
-- is made is the dialog's. While the window isn't in front nothing counts, since a player doesn't see it then, and Roblox may draw it less often.
--
-- For a developer the numbers of what is shown stand in a line at the bottom of the screen, twice a second anew: with the option's `shows`, or for
-- a player with the attribute RodustryFrames. They are those since the last report.
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local core = ReplicatedStorage:WaitForChild("Rodustry"):WaitForChild("core")
local arc = core:WaitForChild("arc")
local Report =
	require(ReplicatedStorage:WaitForChild("Rodustry"):WaitForChild("api"):WaitForChild("FrameReport")) :: any
local Core = require(arc:WaitForChild("Core")) :: any
local Dialog = require(arc:WaitForChild("scene"):WaitForChild("ui"):WaitForChild("Dialog")) :: any
local Groups = require(core:WaitForChild("gen"):WaitForChild("Groups")) :: any
local Obj = require(core:WaitForChild("java"):WaitForChild("Obj")) :: any
local Team = require(core:WaitForChild("game"):WaitForChild("Team")) :: any
local Vars = require(core:WaitForChild("Vars")) :: any
local Watching =
	require(ReplicatedStorage:WaitForChild("Rodustry"):WaitForChild("view"):WaitForChild("Watching")) :: any

local FrameReport = {}
FrameReport.__index = FrameReport

FrameReport.REMOTE = "RodustryFrameReport"
-- The attribute of a player that has the line on their screen.
FrameReport.SHOWS = "RodustryFrames"
-- How many units are looked at in a frame, to count those on the screen. A crowd of 400 is counted anew every 17 frames.
FrameReport.UNITS = 24
-- How often the line changes, in seconds.
FrameReport.PAUSE = 0.5

export type FrameReport = typeof(setmetatable(
	{} :: {
		remote: any,
		behind: boolean,
		seconds: number,
		counter: any,
		stats: any,
		-- Whether the window isn't in front.
		away: boolean,
		-- When the frame that is under way began, what of it our script took, and where it counts. Nil if it counts nowhere.
		began: number?,
		script: number,
		slot: any,
		state: number,
		dialog: number,
		-- When the next report is due, and from when on one for a bad state may be sent.
		due: number,
		free: number,
		-- What is known of the dialogs: each one's place in the list, 0 for what is none.
		dialogs: { [any]: number },
		-- How many units are on the screen and how many of them are an enemy's, by the last whole count, and the count that is under way.
		units: number,
		enemies: number,
		at: number,
		seen: number,
		against: number,
		-- The line, and when it changes.
		label: any,
		turns: number,
	},
	FrameReport
))

-- One of Roblox's numbers, or nil if a script can't have it here.
local function read(what: () -> any): any
	local ok, value = pcall(what)
	return if ok then value else nil
end

-- What this device is, roughly. A script can't read which level Roblox has chosen, only that it chooses.
function FrameReport.machine(stats: any): any
	local input = read(function(): any
		return UserInputService.PreferredInput.Name
	end)
	local display = read(function(): any
		return string.lower(GuiService.ViewportDisplaySize.Name)
	end)
	local size: any = read(function(): any
		return (workspace.CurrentCamera :: Camera).ViewportSize
	end)
	local quality = read(function(): any
		return (UserSettings():GetService("UserGameSettings") :: any).SavedQualityLevel.Value
	end)
	local memory = read(function(): any
		return stats:GetTotalMemoryUsageMb()
	end)
	return {
		input = if input == "Touch"
			then 1
			elseif input == "KeyboardAndMouse" then 2
			elseif input == "Gamepad" then 3
			else 0,
		display = table.find(Report.DISPLAYS, display) or 0,
		screen = if size ~= nil then Report.step(Report.SCREENS, math.min(size.X, size.Y)) else 0,
		quality = if type(quality) == "number" and quality >= 0 and quality <= Report.QUALITIES then quality else -1,
		memory = if type(memory) == "number" and memory > 0 then Report.step(Report.MEMORY, memory) else 0,
	}
end

-- Where a child of the interface's root is in the list of the dialogs, or 0.
local function placeOf(child: any): number
	if not Obj.instanceOf(child, Dialog) then
		return 0
	end
	for i, name in Report.DIALOGS do
		if rawequal(Vars.ui[name], child) then
			return i
		end
	end
	return Report.OTHER
end

-- The dialog in front, or 0.
local function front(self: FrameReport): number
	local scene = Core.scene
	if scene == nil then
		return 0
	end
	local children, dialogs = scene.root.children, self.dialogs
	local items = children.items
	for i = children.size, 1, -1 do
		local child = items[i]
		local place = dialogs[child]
		if place == nil then
			place = placeOf(child)
			dialogs[child] = place
		end
		if place > 0 and child.visibleField then
			return place
		end
	end
	return if Vars.ui.minimapfrag.shownField then table.find(Report.DIALOGS, "minimapfrag") :: number else 0
end

-- Goes on with the count of the units on the screen.
local function count(self: FrameReport)
	local array, camera = Groups.unit.array, Core.camera
	local size, items, at = array.size, array.items, self.at
	local x, y, width, height = camera.position.x, camera.position.y, camera.width / 2, camera.height / 2
	local own, none = Vars.player.team, Team.derelict
	local seen, against = self.seen, self.against
	local till = math.min(at + FrameReport.UNITS, size)
	while at < till do
		at += 1
		local unit = items[at]
		if math.abs(unit.x - x) < width and math.abs(unit.y - y) < height then
			seen += 1
			local team = unit.team
			if team ~= own and team ~= none then
				against += 1
			end
		end
	end
	if at >= size then
		self.units, self.enemies = seen, against
		at, seen, against = 0, 0, 0
	end
	self.at, self.seen, self.against = at, seen, against
end

-- What the client shows now.
local function look(self: FrameReport)
	local state, dialog = Report.LOADING, 0
	if Vars.clientLoaded then
		if Vars.ui.loadfrag:shown() then
			state = Report.CHANGE
		elseif self.behind then
			state = if Vars.state:isGame() then Report.BACKDROP else Report.CHANGE
		else
			dialog = front(self)
			if Vars.state:isMenu() then
				state = Report.MENU
			elseif Watching.now() ~= nil then
				state = Report.WATCHING
			else
				state = if self.enemies > 0 and dialog == 0 then Report.FIGHT else Report.WORLD
			end
		end
	end
	if state >= Report.BACKDROP then
		count(self)
	else
		self.units, self.enemies, self.at, self.seen, self.against = 0, 0, 0, 0, 0
	end
	self.state, self.dialog = state, dialog
end

function FrameReport.send(self: FrameReport, now: number)
	self.due = now + self.seconds
	local data = self.counter:write(FrameReport.machine(self.stats))
	if data ~= nil then
		self.remote:FireServer(data)
	end
end

-- What the screen shows of it.
local function show(self: FrameReport)
	local shows = self.remote:GetAttribute("Shows") == true
		or Players.LocalPlayer:GetAttribute(FrameReport.SHOWS) == true
	if not shows then
		if self.label ~= nil then
			self.label.Parent:Destroy()
			self.label = nil
		end
		return
	end
	if self.label == nil then
		local gui = Instance.new("ScreenGui")
		gui.Name = FrameReport.SHOWS
		gui.ResetOnSpawn = false
		gui.DisplayOrder = 100
		local label = Instance.new("TextLabel")
		label.AnchorPoint = Vector2.new(0, 1)
		label.Position = UDim2.fromScale(0, 1)
		label.Size = UDim2.new(1, 0, 0, 16)
		label.BackgroundColor3 = Color3.new(0, 0, 0)
		label.BackgroundTransparency = 0.4
		label.BorderSizePixel = 0
		label.TextColor3 = Color3.new(1, 1, 1)
		label.TextSize = 12
		label.TextXAlignment = Enum.TextXAlignment.Left
		-- A press goes through it.
		label.Active = false
		label.Parent = gui
		gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
		self.label = label
	end
	if self.slot ~= nil then
		self.label.Text = Report.line(self.slot)
	end
end

-- The frame that is under way is over, and the next one begins.
function FrameReport.before(self: FrameReport, now: number)
	local began = self.began
	-- Whatever goes wrong in this one, it doesn't count twice.
	self.began = nil
	if began == nil then
		return
	end
	local ms = (now - began) * 1000
	if ms > Report.LONGEST then
		return
	end
	local stats, slot = self.stats, self.slot
	local buildings = 0
	if self.state >= Report.BACKDROP then
		local blocks = Vars.renderer.blocks
		buildings = blocks.tileview.size + blocks.tileExtraCachedView.size
	end
	self.counter:frame(
		slot,
		ms,
		self.script,
		stats.RenderCPUFrameTime * 1000,
		stats.RenderGPUFrameTime * 1000,
		self.units,
		buildings
	)
	if self.counter:visit(self.state, self.dialog, ms) and now >= self.free then
		self.free = now + self.seconds
		self:send(now)
	elseif now >= self.due then
		self:send(now)
	end
end

-- Our script in this frame, which began at `began`, is done.
function FrameReport.after(self: FrameReport, began: number, now: number)
	look(self)
	if self.away then
		return
	end
	self.slot = self.counter:slot(self.state, self.dialog, self.units)
	self.script, self.began = (now - began) * 1000, began
	if now >= self.turns then
		self.turns = now + FrameReport.PAUSE
		show(self)
	end
end

function FrameReport.new(remote: any, behind: boolean, now: number): FrameReport
	local seconds = remote:GetAttribute("Seconds")
	return setmetatable({
		remote = remote,
		behind = behind,
		seconds = seconds,
		counter = Report.new(),
		stats = game:GetService("Stats"),
		away = false,
		began = nil :: number?,
		script = 0,
		slot = nil :: any,
		state = Report.LOADING,
		dialog = 0,
		due = now + seconds,
		free = now,
		dialogs = setmetatable({}, { __mode = "k" }) :: any,
		units = 0,
		enemies = 0,
		at = 0,
		seen = 0,
		against = 0,
		label = nil :: any,
		turns = now,
	}, FrameReport)
end

function FrameReport.follow(app: any, behind: boolean): FrameReport?
	local remote = ReplicatedStorage:FindFirstChild(FrameReport.REMOTE)
	if remote == nil then
		return nil
	end
	local self = FrameReport.new(remote, behind, os.clock())
	UserInputService.WindowFocusReleased:Connect(function()
		self.away, self.began = true, nil
	end)
	local function back()
		self.away = false
	end
	UserInputService.WindowFocused:Connect(back)
	-- Who presses something is there, whatever was said of the window.
	UserInputService.InputBegan:Connect(back)
	local step = app.step
	function app.step(host: any, seconds: number, loaded: boolean)
		local began = os.clock()
		self:before(began)
		step(host, seconds, loaded)
		self:after(began, os.clock())
	end
	return self
end

return FrameReport
