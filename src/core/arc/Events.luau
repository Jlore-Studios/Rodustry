--!strict
-- Rodustry: derived from Arc arc-core/src/arc/Events.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-10. Changes: classes are metatables; fire(Class, T) is fireAs.

-- Simple global event listener system.
--
-- Java keys listeners by the event's class, or by the enum constant for a trigger. Here an event object's class is
-- its metatable (EventType's classes set it), and a trigger is a JavaEnum constant, which has no metatable, so it is
-- its own key.
local Events = {}

type Listener = (any) -> ()

local events: { [any]: { Listener } } = {}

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
	table.insert(get(class), listener)
end

-- Handle an event by enum trigger.
function Events.run(trigger: any, listener: () -> ())
	table.insert(get(trigger), function(_)
		listener()
	end)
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

-- Don't do this.
function Events.clear()
	table.clear(events)
end

return Events
