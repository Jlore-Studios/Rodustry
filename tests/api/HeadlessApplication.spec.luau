--!strict
-- Rodustry: original file (GPL-3.0).
-- The headless application against Arc's: the order of its listeners and posted tasks from init() to dispose()
-- (data/upstream/vectors/headless-application.json, tools/extract/VectorsApi.java), and what a frame's length is.

local fs = require("@lune/fs")
local ApplicationListener = require("../../src/core/arc/ApplicationListener")
local Core = require("../../src/core/arc/Core")
local HeadlessApplication = require("../../src/api/HeadlessApplication")
local Time = require("../../src/core/arc/util/Time")
local assert = require("../assert")
local json = require("../../tools/json")
local keep = require("../keep")

local log: { string } = {}

local function note(what: string)
	table.insert(log, `{what} {Core.graphics:getFrameId()}`)
end

-- A listener that logs what it is told, and then does `more`'s part of it.
local function named(name: string, more: { [string]: () -> () }?): any
	local listener: any = setmetatable({}, { __index = ApplicationListener })
	for _, event in { "init", "update", "pause", "dispose" } do
		listener[event] = function()
			note(`{name}.{event}`)
			if more and more[event] then
				more[event]()
			end
		end
	end
	return listener
end

return keep({ Core }, {
	["listeners and posted tasks run in Java's order"] = function()
		table.clear(log)
		local b = named("b")
		local updates = 0
		local app = HeadlessApplication.new(named("a", {
			init = function()
				local inside = Core.app
				note(
					`type {inside:getType().name} headless {inside:isHeadless()} mobile {inside:isMobile()}`
						.. ` clipboard {inside:getClipboardText() or "null"} size {Core.graphics:getWidth()}`
				)
				inside:post(function()
					note("posted by init")
				end)
				inside:addListener(b)
			end,
			update = function()
				local inside = Core.app
				updates += 1
				if updates == 1 then
					inside:post(function()
						note("first")
						inside:post(function()
							note("posted by first")
						end)
					end)
					inside:post(function()
						note("second")
					end)
				elseif updates == 2 then
					inside:addListener(named("c"))
				elseif updates == 3 then
					inside:removeListener(b)
				elseif updates == 5 then
					inside:exit()
					inside:post(function()
						note("posted after exit")
					end)
				elseif updates == 6 then
					inside:post(function()
						note("never run")
					end)
				end
			end,
		}))
		assert.equal(Core.app, app)
		app:init()
		while app.running do
			app:frame()
		end
		assert.equal(log, json.decode(fs.readFile("data/upstream/vectors/headless-application.json")))
		assert.errors(function()
			app:frame()
		end, "isn't running")
	end,

	["it can't run a frame before init, nor init twice"] = function()
		local app = HeadlessApplication.new(named("a"))
		assert.errors(function()
			app:frame()
		end, "isn't running")
		app:init()
		assert.errors(function()
			app:init()
		end, "init() was called before")
	end,

	["a frame is as long as the delta the host gives it"] = function()
		local app = HeadlessApplication.new(named("a"))
		app:init()
		for _, ticks in { 1, 2.5 } do
			Time.setDeltaProvider(function(): number
				return ticks
			end)
			local start = Time.globalTime
			app:frame()
			assert.equal(Time.globalTime - start, ticks)
			assert.near(Core.graphics:getDeltaTime(), ticks / 60, 1e-8)
		end
	end,
})
