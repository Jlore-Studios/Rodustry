--!strict
-- Rodustry: original file (GPL-3.0).
-- The modules the AI calls that other lanes are still porting (docs/lanes/ai.md, Needs). module(name) stands in for one:
-- anything read from it errors "not yet ported" until the module lands. When it does, require it where the stand-in
-- was, and take its name off this list; this file goes when the list is empty. A spec can provide one of its own.
local Pending = {}

local names = {
	-- entities/Units, entities/Predict: the bullets lane
	Units = true,
	Predict = true,
	-- ai/ControlPathfinder: the pathfinding lane
	ControlPathfinder = true,
	-- async/PhysicsProcess: the entities lane
	PhysicsProcess = true,
	-- mindustry.gen.Call, which runs InputHandler's remote methods: the ui and mod lanes
	Call = true,
}

local provided: { [string]: any } = {}

function Pending.module(name: string): any
	if not names[name] then
		error(`Pending: {name} isn't pending`, 2)
	end
	return setmetatable({}, {
		__index = function(_, member: any): any
			local module = provided[name]
			local value = if module ~= nil then module[member] else nil
			if value == nil then
				error(`not yet ported ({name}.{member})`, 2)
			end
			return value
		end,
	})
end

-- Gives a spec's own module to everything that waits for this one; nil takes it away.
function Pending.provide(name: string, module: any)
	provided[name] = module
end

return Pending
