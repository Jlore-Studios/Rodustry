--!strict
-- Rodustry: original file (GPL-3.0).
-- The event bus (src/core/arc/Events.luau). Each test uses its own event class or trigger and removes its listeners,
-- since the bus is global.

local assert = require("../../assert")
local JavaEnum = require("../../../src/core/java/JavaEnum")
local Events = require("../../../src/core/arc/Events")

local function eventClass()
	local class = {}
	class.__index = class
	return class
end

return {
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
}
