--!strict
-- Rodustry: original file (GPL-3.0).
-- The event bus (src/core/arc/Events.luau). Each test uses its own event class or trigger and removes its listeners,
-- since the bus is global.

local fs = require("@lune/fs")
local assert = require("../../assert")
local keep = require("../../keep")
local JavaEnum = require("../../../src/core/java/JavaEnum")
local Events = require("../../../src/core/arc/Events")

local function eventClass()
	local class = {}
	class.__index = class
	return class
end

return keep({}, {
	["fire calls the listeners of the event's class, in the order added"] = function()
		local Ping = eventClass()
		local Other = eventClass()
		local heard = {}
		local first = function(e)
			table.insert(heard, `first {e.n}`)
		end
		local second = function(e)
			table.insert(heard, `second {e.n}`)
		end
		local other = function(_)
			table.insert(heard, "other")
		end
		Events.on(Ping, first)
		Events.on(Ping, second)
		Events.on(Other, other)
		Events.fire(setmetatable({ n = 1 }, Ping))
		assert.equal(heard, { "first 1", "second 1" })
		assert.truthy(Events.remove(Ping, first))
		assert.truthy(Events.remove(Ping, second))
		assert.truthy(Events.remove(Other, other))
		assert.equal(Events.remove(Ping, first), false, "already removed")
	end,

	["a trigger is its own key"] = function()
		local trigger = JavaEnum.value("specTrigger", 0)
		local count = 0
		Events.run(trigger, function()
			count += 1
		end)
		Events.fire(trigger)
		Events.fire(trigger)
		assert.equal(count, 2)
	end,

	["a listener added during a fire waits for the next one"] = function()
		local Ping = eventClass()
		local heard = {}
		local late = function(_)
			table.insert(heard, "late")
		end
		local early
		early = function(_)
			table.insert(heard, "early")
			Events.on(Ping, late)
		end
		Events.on(Ping, early)
		Events.fire(setmetatable({}, Ping))
		assert.equal(heard, { "early" })
		Events.remove(Ping, early)
		Events.fire(setmetatable({}, Ping))
		assert.equal(heard, { "early", "late" })
		Events.remove(Ping, late)
	end,

	["fireAs fires under another class"] = function()
		local Base = eventClass()
		local Derived = eventClass()
		local heard = 0
		local listener = function(_)
			heard += 1
		end
		Events.on(Base, listener)
		Events.fireAs(Base, setmetatable({}, Derived))
		assert.equal(heard, 1)
		Events.remove(Base, listener)
	end,

	["collect takes back the listeners a function added, and only those"] = function()
		local key, heard = {}, {}
		local function hear(name: string): (any) -> ()
			return function()
				table.insert(heard, name)
			end
		end
		Events.on(key, hear("before"))
		local dropInner: () -> () = nil :: any
		local drop, putBack = Events.collect(function()
			Events.on(key, hear("in"))
			dropInner = Events.collect(function()
				Events.run(key, hear("inner") :: any)
			end)
		end)
		Events.on(key, hear("after"))
		Events.fireAs(key, nil)
		assert.equal(heard, { "before", "in", "inner", "after" })
		table.clear(heard)
		dropInner()
		Events.fireAs(key, nil)
		assert.equal(heard, { "before", "in", "after" })
		table.clear(heard)
		drop()
		drop()
		Events.fireAs(key, nil)
		assert.equal(heard, { "before", "after" })

		-- And comes back once, behind what listens by then.
		table.clear(heard)
		putBack()
		putBack()
		Events.fireAs(key, nil)
		assert.equal(heard, { "before", "after", "in", "inner" })
		table.clear(heard)
		drop()
		Events.fireAs(key, nil)
		assert.equal(heard, { "before", "after" })

		-- What a failing function added goes too.
		table.clear(heard)
		assert.errors(function()
			Events.collect(function()
				Events.on(key, hear("failed"))
				error("no")
			end)
		end, "no")
		Events.fireAs(key, nil)
		assert.equal(heard, { "before", "after" })
	end,

	["collect leaves what a module listens for as it loads"] = function()
		local key, heard = {}, {}
		local function static()
			table.insert(heard, "static")
		end
		local drop, putBack = Events.collect(function()
			Events.on(key, function()
				table.insert(heard, "collected")
			end)
			Events.onStatic(key, static)
		end)
		Events.fireAs(key, nil)
		assert.equal(heard, { "collected", "static" })
		table.clear(heard)
		drop()
		Events.fireAs(key, nil)
		assert.equal(heard, { "static" })
		table.clear(heard)
		putBack()
		Events.fireAs(key, nil)
		assert.equal(heard, { "static", "collected" }, "it isn't there twice")
		drop()
		assert.truthy(Events.remove(key, static))
	end,

	-- With on() it would go with whatever was collecting as the module loaded, and never come back.
	["a module that listens as it loads does so with onStatic"] = function()
		local wrong: { string } = {}
		local static = 0
		local function scan(dir: string)
			for _, entry in fs.readDir(dir) do
				local path = `{dir}/{entry}`
				if fs.isDir(path) then
					scan(path)
					continue
				end
				for call in string.gmatch(`\n{fs.readFile(path)}`, "\nEvents%.(%a+)%(") do
					if call == "onStatic" then
						static += 1
					else
						table.insert(wrong, `{path}: {call}`)
					end
				end
			end
		end
		scan("src")
		assert.none(wrong, "modules whose listeners can be collected")
		assert.truthy(static >= 6, `only {static} found`)
	end,
})
