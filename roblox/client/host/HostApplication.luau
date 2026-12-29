--!strict
-- Rodustry: original file (GPL-3.0).
-- Core.app on Roblox: it runs its listeners, a frame at a time, in the order upstream's desktop does (SdlApplication).
--
--   local app = HostApplication.new(playerGui, assets, files)   takes Core's fields over
--   app:addListener(...)
--   app:init()
--   app:frame(seconds)                                           a frame, which raises what goes wrong in it
--   app:step(seconds, loaded)                                    on RenderStepped: as much of a frame as there is time for (Pace), and
--                                                                what comes after a fault
--
-- A phone or a tablet, whose player has fingers, is Android to the game; anything else is a desktop.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Assets = require("../render/Assets")
local HostFiles = require("./HostFiles")
local HostGraphics = require("./HostGraphics")
local HostInput = require("./HostInput")
local Speakers = require("../audio/Speakers")
local TextPrompt = require("./TextPrompt")
local Breaks = require("../Breaks")
local Notices = require("../Notices")
local Pace = require("../Pace")

local arc = ReplicatedStorage:WaitForChild("Rodustry"):WaitForChild("core"):WaitForChild("arc")
local util = arc:WaitForChild("util")
local SoundEngine =
	require(ReplicatedStorage:WaitForChild("Rodustry"):WaitForChild("view"):WaitForChild("SoundEngine")) :: any
local Application = require(arc:WaitForChild("Application")) :: any
local Core = require(arc:WaitForChild("Core")) :: any
local Audio = require(arc:WaitForChild("audio"):WaitForChild("Audio")) :: any
local Fi = require(arc:WaitForChild("files"):WaitForChild("Fi")) :: any
local Settings = require(arc:WaitForChild("Settings")) :: any
local Seq = require(arc:WaitForChild("struct"):WaitForChild("Seq")) :: any
local Threads = require(util:WaitForChild("Threads")) :: any
local Time = require(util:WaitForChild("Time")) :: any
local TaskQueue = require(util:WaitForChild("TaskQueue")) :: any

local HostApplication = setmetatable({}, Application)
HostApplication.__index = HostApplication

-- How often what the player changed is handed to app.keep, in seconds. A player can leave without a word, so it can't wait
-- for that.
HostApplication.KEEP_SECONDS = 10
-- When so many frames in a row have failed, the next would too.
HostApplication.MOST_FAILURES = 300

export type HostApplication = any

-- What went wrong, with where: what drew into a list has said that already (Screen.into).
local function traced(fault: any): string
	local text = tostring(fault)
	return if string.find(text, "\n", 1, true) == nil then `{text}\n{debug.traceback()}` else text
end

-- files are the player's from their last visit, none without them. What sounds there are, they say too (SoundPack).
function HostApplication.new(parent: Instance, assets: Assets.Assets, files: HostFiles.HostFiles?): HostApplication
	-- Roblox says which the player is likely to use, and a device with fingers alone may still say that it has a mouse and
	-- a keyboard. With a gamepad on a phone it says that, so what the device has counts too.
	local fingers = UserInputService.PreferredInput == Enum.PreferredInput.Touch
		or (
			UserInputService.TouchEnabled
			and not UserInputService.MouseEnabled
			and not UserInputService.KeyboardEnabled
		)
	local kinds = Application.ApplicationType
	local self: any = setmetatable({
		listeners = Seq.new(),
		runnables = TaskQueue.new(),
		kind = if fingers then kinds.android else kinds.desktop,
		-- What the game copied, and whether that is newer than what the player may have copied in another window.
		clipboard = nil,
		clipboardNewer = false,
		connections = {},
		-- The host's: takes the player's files that changed (HostFiles.Change), to give them back on the next visit.
		keep = nil :: ((changes: { HostFiles.Change }) -> ())?,
		unkept = 0,
		-- The host's: puts right what a frame that failed left half done.
		recover = nil :: (() -> ())?,
		failures = 0,
		-- Whether the game has loaded, and what runs its frames.
		loaded = false,
		pace = nil :: Pace.Pace?,
		-- The host's: moves what the player looks at, in each of Roblox's frames, so many seconds after the last, at a time.
		between = nil :: ((seconds: number, at: number) -> ())?,
		-- The host's, for a game that is only a picture (Backdrop): it hears no key, and what is called when it can't go on. The player stays then.
		over = nil :: (() -> ())?,
		fault = nil :: string?,
	}, HostApplication)
	self.pace = Pace.new(function(seconds: number)
		self:guarded(seconds)
	end, function(seconds: number, at: number)
		if self.between ~= nil then
			local ok, fault = xpcall(self.between, traced, seconds, at)
			if not ok then
				self:failed(fault)
			end
		end
	end)
	self.pace.died = function()
		self:recovers("it took so long that Roblox ended it")
	end
	Core.app = self
	-- The game's clock goes on by the frames from here (Time.updateGlobal). Files and saves have dates.
	Time.setMillis(DateTime.now().UnixTimestampMillis)
	Threads.setRest(Breaks.rest)
	Threads.setSlice(Breaks.slice)
	Threads.setBeside(Breaks.beside)
	self.files = files or HostFiles.new()
	self.files:use()
	Core.settings = Settings.new()
	Core.settings:setDataDirectory(Fi.new(HostFiles.DIRECTORY))
	self.sounds = SoundEngine.new(Speakers.new(), function(path: string): buffer?
		local system = self.files.system
		return if system.stat(path) == "file" then system.read(path) else system.resource(path)
	end)
	self.sounds:install()
	Core.audio = Audio.new()
	self.graphics = HostGraphics.new(assets)
	Core.graphics = self.graphics
	local input = HostInput.new(parent)
	input.prompt = TextPrompt.new(parent)
	input.pasteOwn = function(): boolean
		return self.clipboardNewer
	end
	self.input = input
	Core.input = input
	return self
end

local function listen(self: HostApplication, method: string, ...: any)
	-- A listener that one of them adds takes its turn too.
	local i = 0
	while i < self.listeners.size do
		local listener = self.listeners:get(i)
		Breaks.slice()
		listener[method](listener, ...)
		i += 1
	end
end

-- Starts the listeners, and hears the player from here on.
function HostApplication.init(self: HostApplication)
	listen(self, "init")
	if self.over == nil then
		self.input:connect()
	end
	table.insert(
		self.connections,
		UserInputService.WindowFocusReleased:Connect(function()
			self.clipboardNewer = false
			self:post(function()
				listen(self, "pause")
				self:keepNow()
			end)
		end)
	)
	table.insert(
		self.connections,
		UserInputService.WindowFocused:Connect(function()
			self:post(function()
				listen(self, "resume")
			end)
		end)
	)
end

-- Hands out what changed since the last time.
function HostApplication.keepNow(self: HostApplication)
	self.unkept = 0
	if self.keep == nil then
		return
	end
	if Core.settings:modified() then
		Core.settings:manualSave()
	end
	local changes = self.files:changes()
	if #changes > 0 then
		self.keep(changes)
	end
end

-- One frame, so many seconds after the last.
function HostApplication.frame(self: HostApplication, seconds: number)
	local graphics, input = self.graphics, self.input
	if graphics:tick(seconds) then
		listen(self, "resize", graphics:getWidth(), graphics:getHeight())
	end
	input:process()
	self:defaultUpdate()
	listen(self, "update")
	self.runnables:run()
	input:postUpdate()
	self.sounds:update(seconds)
	self.unkept += seconds
	if self.unkept >= HostApplication.KEEP_SECONDS then
		self:keepNow()
	end
end

-- A frame of Roblox's, on RenderStepped. The game's own runs in as many of them as it takes (Pace), and in each what the player
-- looks at moves.
function HostApplication.step(self: HostApplication, seconds: number, loaded: boolean)
	if self.failures >= HostApplication.MOST_FAILURES then
		return
	end
	self.loaded = loaded
	self.graphics:shown(seconds)
	self.pace:step(seconds)
end

-- A frame, after which the game goes on whatever went wrong in it. Upstream's client closes with a report at any fault,
-- and here that would throw a player out of the server for a button that fails. So the log says what it was, once, and the
-- next frame comes. A game that hasn't loaded has none, and one whose every frame fails is over.
function HostApplication.guarded(self: HostApplication, seconds: number)
	local ok, fault = xpcall(self.frame, traced, self, seconds)
	if ok then
		self.failures = 0
		return
	end
	self:recovers(fault)
end

-- After a frame that failed with this.
function HostApplication.recovers(self: HostApplication, fault: string)
	self:failed(fault)
	-- Or the next frame would hear the same key again, and fail as this one did.
	self.input:postUpdate()
	if self.recover ~= nil then
		self.recover()
	end
	self.failures = if self.loaded then self.failures + 1 else HostApplication.MOST_FAILURES
	if self.failures >= HostApplication.MOST_FAILURES and self.over ~= nil then
		self.over()
	elseif self.failures >= HostApplication.MOST_FAILURES then
		Players.LocalPlayer:Kick("The game had a problem and had to stop. Join again to go on.")
	end
end

-- Says what went wrong, once.
function HostApplication.failed(self: HostApplication, fault: string)
	if fault ~= self.fault then
		self.fault = fault
		warn(`Rodustry: a frame failed: {fault}`)
	end
end

function HostApplication.getType(self: HostApplication): any
	return self.kind
end

function HostApplication.getListeners(self: HostApplication): any
	return self.listeners
end

function HostApplication.post(self: HostApplication, runnable: () -> ())
	self.runnables:post(runnable)
end

-- A game can't read or change what the system copied, so this is the game's own.
function HostApplication.getClipboardText(self: HostApplication): string?
	return self.clipboard
end

function HostApplication.setClipboardText(self: HostApplication, text: string)
	self.clipboard = text
	self.clipboardNewer = true
end

function HostApplication.openFolder(_self: HostApplication, _file: string): boolean
	Notices.noFiles()
	return false
end

-- True, though nothing opened: for false the game says that it copied the address, which the player can't paste.
function HostApplication.openURI(_self: HostApplication, _uri: string): boolean
	Notices.noLinks()
	return true
end

-- A game can't close the window, but a player's own can send them out.
function HostApplication.exit(self: HostApplication)
	self:post(function()
		Players.LocalPlayer:Kick("You left the game.")
	end)
end

-- Stops hearing the player.
function HostApplication.close(self: HostApplication)
	self.input:disconnect()
	for _, connection in self.connections do
		connection:Disconnect()
	end
	table.clear(self.connections)
end

return HostApplication
