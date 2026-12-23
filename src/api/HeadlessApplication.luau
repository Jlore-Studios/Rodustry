--!strict
-- Rodustry: derived from Arc backends/backend-headless/src/arc/backend/headless/HeadlessApplication.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the host calls frame() in place of a thread's loop.

-- A headless implementation of an application, primarily intended to be used in servers.
--
-- frame() is one pass of mainLoop(), without its sleep. Settings are never read from a file or written to one, unless the
-- host gives settings that are: Java's here are arc.Settings.
local Application = require("../core/arc/Application")
local Core = require("../core/arc/Core")
local MockAudio = require("../core/arc/mock/MockAudio")
local MockFiles = require("../core/arc/mock/MockFiles")
local MockGraphics = require("../core/arc/mock/MockGraphics")
local MockInput = require("../core/arc/mock/MockInput")
local MockSettings = require("../core/arc/mock/MockSettings")
local Num = require("../core/java/Num")
local Seq = require("../core/arc/struct/Seq")
local TaskQueue = require("../core/arc/util/TaskQueue")
local Time = require("../core/arc/util/Time")

local f32 = Num.f32

-- Java's measures the last frame. The simulation's frames have no length but the delta they are given.
local FrameGraphics: any = setmetatable({}, MockGraphics)
FrameGraphics.__index = FrameGraphics

function FrameGraphics.getDeltaTime(_self: any): number
	return f32(Time.delta / Time.toSeconds)
end

local HeadlessApplication: any = setmetatable({}, Application :: any)
HeadlessApplication.__index = HeadlessApplication

-- Takes Core's fields over, as Java's constructor does. init() then starts the listeners.
function HeadlessApplication.new(listener: any, settings: any?): any
	local self: any = setmetatable({
		listeners = Seq.new(),
		runnables = TaskQueue.new(),
		running = true,
		initialized = false,
	}, HeadlessApplication)
	self:addListener(listener)

	Core.settings = if settings == nil then MockSettings.new() else settings
	Core.app = self
	Core.files = MockFiles.new()
	Core.audio = MockAudio.new()
	self.graphics = setmetatable(MockGraphics.new(), FrameGraphics)
	Core.graphics = self.graphics
	Core.input = MockInput.new()
	return self
end

-- What mainLoop() does before its loop. A listener one of them adds is initialized too, as Java's live iteration does.
function HeadlessApplication.init(self: any)
	if self.initialized then
		error("HeadlessApplication: init() was called before", 2)
	end
	self.initialized = true
	local i = 0
	while i < self.listeners.size do
		self.listeners:get(i):init()
		i += 1
	end
end

-- One pass of mainLoop()'s loop, without its sleep. After exit(), the pass that ends the loop disposes of everything.
function HeadlessApplication.frame(self: any)
	if not self.initialized or not self.running then
		error("HeadlessApplication: the application isn't running", 2)
	end
	self.runnables:run()
	self.graphics:incrementFrameId()
	self:defaultUpdate()

	local i = 0
	while i < self.listeners.size do
		self.listeners:get(i):update()
		i += 1
	end
	self.graphics:updateTime()

	-- If one of the runnables set running to false, for example after an exit().
	if not self.running then
		for _, listener in self.listeners do
			listener:pause()
			listener:dispose()
		end
		self:dispose()
	end
end

function HeadlessApplication.getType(_self: any): any
	return Application.ApplicationType.headless
end

function HeadlessApplication.getClipboardText(_self: any): string?
	return nil
end

function HeadlessApplication.setClipboardText(_self: any, _text: string) end

function HeadlessApplication.getListeners(self: any): Seq.Seq
	return self.listeners
end

function HeadlessApplication.post(self: any, runnable: () -> ())
	self.runnables:post(runnable)
end

function HeadlessApplication.exit(self: any)
	self:post(function()
		self.running = false
	end)
end

return HeadlessApplication
