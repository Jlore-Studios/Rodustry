--!strict
--!native
-- Rodustry: derived from Arc arc-core/src/arc/Events.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-10. Changes: classes are metatables; fire(Class, T) is fireAs, and onStatic and collect are new.

-- Simple global event listener system.
--
-- Java keys listeners by the event's class, or by the enum constant for a trigger. Here an event object's class is
-- its metatable (EventType's classes set it), and a trigger is a JavaEnum constant, which has no metatable, so it is
-- its own key.
local Events = {}

type Listener = (any) -> ()

local events: { [any]: { Listener } } = {}

-- The listeners collect() is taking down, by key.
local collecting: { { key: any, listener: Listener } }? = nil

local function add(listeners: { Listener }, key: any, listener: Listener)
	table.insert(listeners, listener)
	if collecting ~= nil then
		table.insert(collecting, { key = key, listener = listener })
	end
end

local function get(key: any): { Listener }
	local listeners = events[key]
	if listeners == nil then
		listeners = {}
		events[key] = listeners
	end
	return listeners
end

-- Handle an event by class.
function Events.on(class: any, listener: Listener)
	add(get(class), class, listener)
end

-- Handle an event by enum trigger.
function Events.run(trigger: any, listener: () -> ())
	add(get(trigger), trigger, function(_)
		listener()
	end)
end

-- on(), for what a module listens for as it loads: Java's static blocks. Such a listener stays for good, so collect()
-- leaves it alone. A module loads once, often in the middle of what somebody collects, and nothing would add it again.
function Events.onStatic(class: any, listener: Listener)
	table.insert(get(class), listener)
end

-- Only use this method if you have the reference to the exact listener object that was used.
function Events.remove(class: any, listener: Listener): boolean
	local listeners = get(class)
	local index = table.find(listeners, listener)
	if index == nil then
		return false
	end
	table.remove(listeners, index)
	return true
end

-- Fires `event` to the listeners of `key`. Java reads the count first, so a listener added during the fire is not
-- called until the next one.
local function fire(key: any, event: any)
	local listeners = events[key]
	if listeners ~= nil then
		local len = #listeners
		for i = 1, len do
			listeners[i](event)
		end
	end
end

-- Fires an enum trigger, or a non-enum event by class.
function Events.fire(event: any)
	local class = if type(event) == "table" then getmetatable(event) else nil
	fire(if class ~= nil then class else event, event)
end

-- Java's fire(Class, T): fires `event` to the listeners of `class`, whatever its own class.
function Events.fireAs(class: any, event: any)
	fire(class, event)
end

-- Runs fn, and returns a function that removes every listener fn added, but for onStatic's, and one that adds them again,
-- after the others there are. Not upstream's: Java makes the objects that listen once per process, but here a process can
-- hold one game after another.
function Events.collect(fn: () -> ()): (() -> (), () -> ())
	local outer = collecting
	local mine = {}
	collecting = mine
	local ok, err = pcall(fn :: any)
	collecting = outer
	if outer ~= nil then
		table.move(mine, 1, #mine, #outer + 1, outer)
	end
	local there = true
	local function drop()
		if there then
			there = false
			for _, added in mine do
				Events.remove(added.key, added.listener)
			end
		end
	end
	local function putBack()
		if not there then
			there = true
			for _, added in mine do
				Events.on(added.key, added.listener)
			end
		end
	end
	if not ok then
		drop()
		error(err, 0)
	end
	return drop, putBack
end

-- Don't do this.
function Events.clear()
	table.clear(events)
end

return Events
