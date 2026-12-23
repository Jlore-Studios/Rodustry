--!strict
-- Rodustry: original file (GPL-3.0).
-- arc.Core, Application, ApplicationListener and ApplicationCore, and the application the tests use, MockApplication.

local assert = require("../../assert")
local Application = require("../../../src/core/arc/Application")
local ApplicationCore = require("../../../src/core/arc/ApplicationCore")
local ApplicationListener = require("../../../src/core/arc/ApplicationListener")
local Core = require("../../../src/core/arc/Core")
local JavaEnum = require("../../../src/core/java/JavaEnum")
local MockApplication = require("../../../src/core/arc/mock/MockApplication")
local Seq = require("../../../src/core/arc/struct/Seq")
local Time = require("../../../src/core/arc/util/Time")

local ApplicationType = Application.ApplicationType

local function appOf(kind: any): any
	local app = MockApplication.new()
	app.getType = function()
		return kind
	end
	return app
end

return {
	["only the bundle and the executor are there before a host"] = function()
		assert.equal(Core.bundle:get("a"), "???a???")
		assert.equal(
			Core.executor
				:submit(function()
					return 1
				end)
				:get(),
			1
		)
		for _, field in { "app", "graphics", "audio", "input", "files", "settings", "scene", "assets", "atlas" } do
			assert.equal((Core :: any)[field], nil, field)
		end
	end,

	["an application is what its type says"] = function()
		local want = {
			android = "isAndroid isMobile",
			desktop = "isDesktop",
			headless = "isHeadless",
			web = "isWeb",
			iOS = "isIOS isMobile",
		}
		for i, kind in JavaEnum.values(ApplicationType :: any) do
			assert.equal(kind.ordinal, i - 1)
			local app = appOf(kind)
			local is = {}
			for _, name in { "isDesktop", "isHeadless", "isAndroid", "isIOS", "isMobile", "isWeb" } do
				if app[name](app) then
					table.insert(is, name)
				end
			end
			assert.equal(table.concat(is, " "), want[kind.name])
		end
	end,

	["listeners are added at once and removed on the loop"] = function()
		local app = MockApplication.new()
		local list = Seq.new()
		local posted: { () -> () } = {}
		app.getListeners = function()
			return list
		end
		app.post = function(_, r)
			table.insert(posted, r)
		end
		app:addListener("a")
		app:addListener("b")
		app:removeListener("a")
		assert.equal(list.size, 2)
		posted[1]()
		assert.equal(list.size, 1)
		assert.equal(list:first(), "b")
	end,

	["an update saves the settings and moves the clock, and disposing saves them"] = function()
		local app = MockApplication.new()
		local log = {}
		local settings, audio = Core.settings, Core.audio
		app:dispose() -- with neither
		Core.settings = {
			autosave = function()
				table.insert(log, "save")
			end,
		}
		Core.audio = {
			dispose = function()
				table.insert(log, "audio")
			end,
		}
		local nanos = Time.nanos()
		app:defaultUpdate()
		app:dispose()
		Core.settings, Core.audio = settings, audio
		assert.truthy(Time.nanos() > nanos)
		assert.equal(log, { "save", "save", "audio" })
	end,

	["the defaults are Java's"] = function()
		local app = MockApplication.new()
		assert.equal(app:getVersion(), 0)
		assert.equal(app:getNativeHeap(), 0)
		assert.truthy(app:getJavaHeap() > 0)
		assert.equal(app:getMainThread(), nil)
		assert.truthy(app:isOnMainThread())
		assert.equal(app:openFolder("x"), false)
		assert.equal(app:openURI("x"), false)
		assert.equal(app:isDisposed(), false)
	end,

	["the mock runs a post at once and forgets listeners"] = function()
		local app = MockApplication.new()
		local ran = false
		app:post(function()
			ran = true
		end)
		assert.truthy(ran)
		app:addListener({})
		assert.equal(app:getListeners().size, 0)
		assert.truthy(app:isHeadless())
		app:setClipboardText("x")
		assert.equal(app:getClipboardText(), nil)
		app:exit()
	end,

	["an application core passes each call to its modules, in order"] = function()
		local log = {}
		local function module(name: string): any
			local Module: any = setmetatable({}, ApplicationListener :: any)
			for _, call in { "init", "resize", "update", "pause", "resume", "dispose", "fileDropped", "exit" } do
				Module[call] = function(_: any, ...: any)
					table.insert(log, table.concat({ name, call, ... }, " "))
				end
			end
			return Module
		end
		local App: any = setmetatable({}, ApplicationCore)
		App.__index = App
		function App.setup(self: any)
			self:add(module("a"))
			self:add(module("b"))
		end
		local app: any = setmetatable({}, App)
		ApplicationCore.construct(app)

		app:init()
		app:resize(3, 4)
		app:update()
		app:pause()
		app:resume()
		app:dispose()
		app:fileDropped("f")
		app:exit() -- not passed on, as upstream's isn't
		assert.equal(
			table.concat(log, ", "),
			"a init, b init, a resize 3 4, b resize 3 4, a update, b update, a pause, b pause, a resume, b resume, "
				.. "a dispose, b dispose, a fileDropped f, b fileDropped f"
		)
	end,

	["a module added during a call waits for the next"] = function()
		local app: any = setmetatable({}, ApplicationCore)
		ApplicationCore.construct(app)
		local count = 0
		local late = setmetatable({
			update = function()
				count += 1
			end,
		}, ApplicationListener :: any)
		local added = false
		app:add(setmetatable({
			update = function()
				if not added then
					added = true
					app:add(late)
				end
			end,
		}, ApplicationListener :: any))
		app:update()
		assert.equal(count, 0)
		app:update()
		assert.equal(count, 1)
	end,

	["a listener's defaults do nothing"] = function()
		local listener: any = setmetatable({}, ApplicationListener :: any)
		listener:init()
		listener:resize(1, 2)
		listener:update()
		listener:pause()
		listener:resume()
		listener:exit()
		listener:fileDropped("f")
		listener:dispose()
	end,
}
