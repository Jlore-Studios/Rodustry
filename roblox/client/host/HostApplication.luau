--!strict
-- Rodustry: original file (GPL-3.0).
-- Core.app on Roblox: it runs its listeners, a frame at a time, in the order upstream's desktop does (SdlApplication).
--
--   local app = HostApplication.new(playerGui, camera, assets)   takes Core's fields over
--   app:addListener(...)
--   app:init()
--   app:frame(seconds)                                           on RenderStepped
--
-- A phone or a tablet, whose player only has fingers, is Android to the game; anything else is a desktop.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Assets = require("../render/Assets")
local HostGraphics = require("./HostGraphics")
local HostInput = require("./HostInput")
local TextPrompt = require("./TextPrompt")

local arc = ReplicatedStorage:WaitForChild("Rodustry"):WaitForChild("core"):WaitForChild("arc")
local mock, util = arc:WaitForChild("mock"), arc:WaitForChild("util")
local Application = require(arc:WaitForChild("Application")) :: any
local Core = require(arc:WaitForChild("Core")) :: any
local MockAudio = require(mock:WaitForChild("MockAudio")) :: any
local MockFiles = require(mock:WaitForChild("MockFiles")) :: any
local MockSettings = require(mock:WaitForChild("MockSettings")) :: any
local Seq = require(arc:WaitForChild("struct"):WaitForChild("Seq")) :: any
local TaskQueue = require(util:WaitForChild("TaskQueue")) :: any

local HostApplication = setmetatable({}, Application)
HostApplication.__index = HostApplication

export type HostApplication = any

-- Settings aren't kept from one visit to the next yet, there are no files, and nothing sounds.
function HostApplication.new(parent: Instance, camera: Camera, assets: Assets.Assets): HostApplication
	local fingers = UserInputService.TouchEnabled
		and not UserInputService.MouseEnabled
		and not UserInputService.KeyboardEnabled
	local kinds = Application.ApplicationType
	local self: any = setmetatable({
		listeners = Seq.new(),
		runnables = TaskQueue.new(),
		kind = if fingers then kinds.android else kinds.desktop,
		width = 0,
		height = 0,
		-- What the game copied, and whether that is newer than what the player may have copied in another window.
		clipboard = nil,
		clipboardNewer = false,
		connections = {},
	}, HostApplication)
	Core.app = self
	Core.settings = MockSettings.new()
	Core.files = MockFiles.new()
	Core.audio = MockAudio.new()
	self.graphics = HostGraphics.new(camera, assets)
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
		listener[method](listener, ...)
		i += 1
	end
end

-- Starts the listeners, and hears the player from here on.
function HostApplication.init(self: HostApplication)
	self.width, self.height = self.graphics:getWidth(), self.graphics:getHeight()
	listen(self, "init")
	self.input:connect()
	table.insert(
		self.connections,
		UserInputService.WindowFocusReleased:Connect(function()
			self.clipboardNewer = false
			self:post(function()
				listen(self, "pause")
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

-- One frame, so many seconds after the last.
function HostApplication.frame(self: HostApplication, seconds: number)
	local graphics, input = self.graphics, self.input
	graphics:tick(seconds)
	local width, height = graphics:getWidth(), graphics:getHeight()
	if width ~= self.width or height ~= self.height then
		self.width, self.height = width, height
		listen(self, "resize", width, height)
	end
	input:process()
	self:defaultUpdate()
	listen(self, "update")
	self.runnables:run()
	input:postUpdate()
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
