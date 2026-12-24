--!strict
-- Rodustry: original file (GPL-3.0).
-- A client's power graphs, updated by turns: Logic.updateGraphs on a client that is in a server's game. What a graph does in an update
-- is to add up what its buildings make and need, and to tell each how much of it there is. It goes by the time that passed, so
-- each has its update once in SPAN ticks, with Time.delta that of all the frames since its last. A graph that is new has its first at
-- once. On a server, and in a world of one's own, each has every update.
local Groups = require("../core/gen/Groups") :: any
local Time = require("../core/arc/util/Time") :: any
local Vars = require("../core/Vars") :: any

local PowerGraphs = {}

-- In ticks. A bar or a laser shows a change so much later at the most.
PowerGraphs.SPAN = 8

-- Up to when each has had its updates, by the clock. Numbers only: nothing in it leads back to a graph.
local since: { [any]: number } = setmetatable({}, { __mode = "k" }) :: any
local clock = 0

function PowerGraphs.update()
	local graphs = Groups.powerGraph
	if not Vars.net:client() then
		graphs:update()
		return
	end
	local delta, span = Time.delta, PowerGraphs.SPAN
	local before = clock
	clock += delta
	graphs:update(function(graph: any): boolean
		local from = since[graph]
		if from ~= nil then
			-- each at its own time, so that every frame has as many
			local id = graph.id
			if (before + id) // span == (clock + id) // span then
				return false
			end
			Time.delta = clock - from
		else
			Time.delta = delta
		end
		since[graph] = clock
		return true
	end)
	Time.delta = delta
end

return PowerGraphs
