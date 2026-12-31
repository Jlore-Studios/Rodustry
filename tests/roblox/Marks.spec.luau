--!strict
-- Rodustry: original file (GPL-3.0).
-- What each step of a start takes (roblox/shared/Marks): the script's own work and what it waited for add up to the time that went by, and nothing is
-- said until somebody asks.
local assert = require("../assert")
local host = require("./host")

-- Marks with a clock of the test's, and what it prints.
local function marks(): (any, (seconds: number) -> (), { string }, any)
	local world = host.new() :: any
	local clock, said = 100, {}
	world.os = setmetatable({
		clock = function(): number
			return clock
		end,
	}, { __index = os })
	world.services.RunService = {
		IsServer = function(): boolean
			return false
		end,
	}
	local storage = host.attributed({})
	world.services.ReplicatedStorage.GetAttribute = storage.GetAttribute
	world.services.ReplicatedStorage.SetAttribute = storage.SetAttribute
	world.services.ReplicatedStorage.GetAttributeChangedSignal = storage.GetAttributeChangedSignal
	world.print = function(line: string)
		table.insert(said, line)
	end
	world.workspace = {
		GetServerTimeNow = function(): number
			return clock + 5000
		end,
	}
	return world.load("roblox/shared/Marks"),
		function(seconds: number)
			clock += seconds
		end,
		said,
		world.services.ReplicatedStorage
end

return {
	["a step has what the script did and what it waited for"] = function()
		local Marks, goes = marks()
		Marks.say("begins")
		goes(0.25)
		Marks.away("frames")
		goes(1)
		-- One that waits already doesn't wait twice.
		Marks.away("server")
		Marks.back()
		Marks.back()
		goes(0.5)
		Marks.away("server")
		goes(2)
		Marks.back()
		Marks.say("the first")
		goes(0.125)
		Marks.say("too little", 0.2)
		goes(0.125)
		Marks.say("the second", 0.2)
		local lines = Marks.lines()
		assert.equal(#lines, 3)
		assert.truthy(
			string.find(lines[2], "3.75  +3.75  own 0.75  frames 1.00 (1)  server 2.00 (1)", 1, true),
			lines[2]
		)
		assert.truthy(string.find(lines[3], "4.00  +0.25  own 0.25  @", 1, true), lines[3])
	end,

	["what came before the client counts as Roblox's"] = function()
		local Marks, goes = marks()
		goes(3)
		Marks.since(100, "the first script")
		Marks.say("the client's first line")
		Marks.since(101, "again")
		local lines = Marks.lines()
		assert.equal(#lines, 2)
		assert.truthy(string.find(lines[2], "3.00  +3.00  own 0.00  roblox 3.00 (1)", 1, true), lines[2])
	end,

	["it says nothing until somebody asks, and then all of it"] = function()
		local Marks, goes, said, storage = marks()
		Marks.listen()
		Marks.say("begins")
		goes(1)
		Marks.say("the first")
		assert.equal(#said, 0)
		storage:SetAttribute(Marks.ATTRIBUTE, true)
		assert.equal(#said, 2)
		assert.truthy(string.find(said[2], "[start] client   1.00", 1, true), said[2])
		assert.truthy(string.find(said[2], "@5101.00  the first", 1, true), said[2])
		Marks.say("the second")
		assert.equal(#said, 3)
	end,

	["a server that goes on for hours keeps no more than MOST"] = function()
		local Marks = marks()
		for i = 1, Marks.MOST + 20 do
			Marks.say(`step {i}`)
		end
		assert.equal(#Marks.lines(), Marks.MOST)
	end,
}
