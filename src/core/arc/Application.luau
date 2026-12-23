--!strict
-- Rodustry: derived from Arc arc-core/src/arc/Application.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: an interface's default methods, to inherit; one thread.

-- What runs the game: its listeners, its main loop and its platform. A host makes a class whose metatable is this one,
-- defines the abstract methods, and puts an instance in Core.app.
--
-- Abstract, as upstream's:
--   getListeners(): Seq      a list of all the application listeners used
--   getType(): ApplicationType
--   getClipboardText(): string?, setClipboardText(text)
--   post(runnable)           posts a function on the main loop
--   exit()                   schedules an exit from the application
--
-- The simulation is one thread, so getMainThread() is nil and isOnMainThread() true, as Java's are before the main thread
-- starts, and the listeners need no lock.
local Core: any -- it requires what this module's users do, so on first use
local JavaEnum = require("../java/JavaEnum")
local Time = require("./util/Time")

local Application = {}
Application.__index = Application

local function getCore(): any
	Core = Core or (require :: any)("./Core")
	return Core
end

-- Enumeration of possible Application types.
local ApplicationType = table.freeze({
	android = JavaEnum.value("android", 0),
	desktop = JavaEnum.value("desktop", 1),
	headless = JavaEnum.value("headless", 2),
	web = JavaEnum.value("web", 3),
	iOS = JavaEnum.value("iOS", 4),
})
Application.ApplicationType = ApplicationType

-- Adds a new application listener.
function Application.addListener(self: any, listener: any)
	self:getListeners():add(listener)
end

-- Removes an application listener.
function Application.removeListener(self: any, listener: any)
	self:post(function()
		self:getListeners():remove(listener)
	end)
end

-- Call this before update() in each backend.
function Application.defaultUpdate(_self: any)
	getCore().settings:autosave()
	Time.updateGlobal()
end

function Application.isDesktop(self: any): boolean
	return self:getType() == ApplicationType.desktop
end

function Application.isHeadless(self: any): boolean
	return self:getType() == ApplicationType.headless
end

function Application.isAndroid(self: any): boolean
	return self:getType() == ApplicationType.android
end

function Application.isIOS(self: any): boolean
	return self:getType() == ApplicationType.iOS
end

function Application.isMobile(self: any): boolean
	return self:isAndroid() or self:isIOS()
end

function Application.isWeb(self: any): boolean
	return self:getType() == ApplicationType.web
end

-- The Android API level on Android, the major OS version on iOS (5, 6, 7, ..), or 0 on the desktop.
function Application.getVersion(_self: any): number
	return 0
end

-- Luau's heap memory use in bytes. It differs from run to run: for display only.
function Application.getJavaHeap(_self: any): number
	return gcinfo() * 1024
end

-- The Native heap memory use in bytes. Only valid on Android.
function Application.getNativeHeap(_self: any): number
	return 0
end

-- The main graphics thread: nil, there being only one.
function Application.getMainThread(_self: any): any
	return nil
end

-- Whether the currently executing thread is the main thread. If the main thread is not initialized, returns true by
-- default. This is used for error checking purposes.
function Application.isOnMainThread(self: any): boolean
	return self:getMainThread() == nil
end

-- Open a folder in the system's file browser. Returns whether this operation was successful.
function Application.openFolder(_self: any, _file: string): boolean
	return false
end

-- Launches the default browser to display a URI. Returns false if it is known the uri was not opened, true otherwise.
function Application.openURI(_self: any, _uri: string): boolean
	return false
end

function Application.getDnsServers(_self: any, _out: any) end

-- Disposes of core resources.
function Application.dispose(_self: any)
	local core = getCore()
	-- flush any changes to settings upon dispose
	if core.settings ~= nil then
		core.settings:autosave()
	end

	if core.audio ~= nil then
		core.audio:dispose()
	end
end

-- Disposable's default.
function Application.isDisposed(_self: any): boolean
	return false
end

return table.freeze(Application)
