--!strict
-- Rodustry: original file (GPL-3.0).
-- EventType (src/core/game/EventType.luau) against Java's classes (data/upstream/vectors/game-events.json, by
-- tools/extract/VectorsGame.java): every trigger, every event, and which argument of each constructor and each set()
-- lands in which field.
local fs = require("@lune/fs")
local assert = require("../../assert")
local json = require("../../../tools/json")
local EventType = require("../../../src/core/game/EventType")
local JavaEnum = require("../../../src/core/java/JavaEnum")

local null = {}
local vectors = json.decode(fs.readFile("data/upstream/vectors/game-events.json"), { null = null })

-- Which constructor of the port a Java constructor is: new, but for the two events a building can be carried by.
local function constructor(event: any, params: { string }): any
	if params[2] == "Building" and params[1] == "Unit" and #params == 2 and event.newBuilding ~= nil then
		return event.newBuilding
	end
	return event.new
end

return {
	["the triggers are Java's, in order"] = function()
		local names = {}
		for i, trigger in JavaEnum.values(EventType.Trigger) do
			names[i] = trigger.name
		end
		assert.equal(names, vectors.triggers)
	end,

	["every event class is here, and no other"] = function()
		local want = { Trigger = true }
		for _, event in vectors.events do
			want[event.name] = true
		end
		local wrong = {}
		for name in want do
			if EventType[name] == nil then
				table.insert(wrong, `missing {name}`)
			end
		end
		for name in EventType do
			if want[name] == nil then
				table.insert(wrong, `extra {name}`)
			end
		end
		assert.none(wrong, "event classes that differ from Java's")
	end,

	["each constructor and set() fills the fields Java's does"] = function()
		local wrong, calls = {}, 0
		for _, event in vectors.events do
			local class = EventType[event.name]
			for _, call in event.calls do
				calls += 1
				local args = {}
				for i, param in call.params do
					args[i] = if param == "boolean" then true else { param = i }
				end
				local made
				if call.via == "set" then
					made = class.new()
					if class.set(made, table.unpack(args, 1, #args)) ~= made then
						table.insert(wrong, `{event.name}.set doesn't return the event`)
					end
				else
					made = constructor(class, call.params)(table.unpack(args, 1, #args))
				end
				if getmetatable(made) ~= class then
					table.insert(wrong, `{event.name} isn't its instances' class`)
				end
				local fields = 0
				for name, from in call.fields do
					local want = if from == null then nil elseif from == false then false else args[from + 1]
					if want ~= nil then
						fields += 1
					end
					if rawget(made, name) ~= want then
						table.insert(wrong, `{event.name}.{name} ({call.via}, {#args} arguments)`)
					end
				end
				for name in made do
					fields -= 1
					if call.fields[name] == nil then
						table.insert(wrong, `{event.name} has no field {name}`)
					end
				end
				if fields ~= 0 then
					table.insert(wrong, `{event.name} sets a different number of fields`)
				end
				if table.isfrozen(made) ~= event.final then
					table.insert(wrong, `{event.name} is frozen: {table.isfrozen(made)}, final in Java: {event.final}`)
				end
			end
		end
		assert.none(wrong, "events that differ from Java's")
		assert.truthy(calls > 100, "the vectors cover the events")
	end,
}
