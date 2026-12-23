--!strict
-- Rodustry: original file (GPL-3.0).
-- tools/listeners.luau: a class's event listeners answer only between add and remove, and a harness run leaves none.

local BlockIndexer = require("../src/core/ai/BlockIndexer")
local Events: any = require("../src/core/arc/Events")
local Vars = require("../src/core/Vars")
local assert = require("./assert")
local lib = require("../tools/parity/lib")
local listeners = require("../tools/listeners")
local powerreplay = require("./powerreplay")

-- How many more listeners are registered after fn than before it, over every key fn registers one for.
local function left(fn: () -> ()): number
	local on, run, remove = Events.on, Events.run, Events.remove
	local count = 0
	Events.on = function(class: any, listener: any)
		count += 1
		on(class, listener)
	end
	Events.run = function(trigger: any, listener: any)
		count += 1
		run(trigger, listener)
	end
	Events.remove = function(class: any, listener: any): boolean
		local removed = remove(class, listener)
		if removed then
			count -= 1
		end
		return removed
	end
	local ok, err = pcall(fn)
	Events.on, Events.run, Events.remove = on, run, remove
	if not ok then
		error(err, 0)
	end
	return count
end

return {
	["captured listeners answer only while they are added"] = function()
		local Event, Trigger = {}, {}
		local heard: { any } = {}
		local made, list = listeners.capture(function(): any
			Events.on(Event, function(e: any)
				table.insert(heard, e)
			end)
			Events.run(Trigger, function()
				table.insert(heard, "ran")
			end)
			return "made"
		end)
		assert.equal(made, "made")
		assert.equal(#list, 2)
		Events.fireAs(Event, 1)
		listeners.add(list)
		Events.fireAs(Event, 2)
		Events.fire(Trigger)
		listeners.remove(list)
		Events.fireAs(Event, 3)
		Events.fire(Trigger)
		assert.equal(heard, { 2, "ran" } :: { any })
	end,

	["an error while capturing is passed on, and events register again"] = function()
		assert.errors(function()
			listeners.capture(function()
				error("no")
			end)
		end, "no")
		local _, list = listeners.capture(BlockIndexer.new)
		assert.equal(#list, 4)
		assert.equal(
			left(function()
				listeners.add(list)
			end),
			4
		)
		listeners.remove(list)
	end,

	["a parity run and a power replay leave no listeners"] = function()
		-- The replay makes the content first, and Vars.init's own listeners stay, as they do for every spec. A parity run
		-- is a host's, which leaves none, not even the first, which launches it.
		local function makeContent()
			Vars.init()
			Vars.content:createBaseContent()
			Vars.content:init()
		end
		makeContent() -- the first loads modules that listen for good
		local content = left(makeContent)
		local scenario: lib.Scenario = {
			map = { width = 8, height = 8, floor = "stone" },
			rules = { canGameOver = false },
			ticks = 1,
			sample = 1,
			metrics = { "wave" },
		}
		for _ = 1, 2 do
			local count = left(function()
				lib.run("s", scenario)
			end)
			assert.equal(count, 0, "lib.run")
		end
		assert.equal(left(powerreplay.launch), content, "powerreplay.launch")
		local count = left(function()
			powerreplay.run(powerreplay.scenarios()[1])
		end)
		assert.equal(count, 0, "powerreplay.run")
	end,
}
