--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/async/AsyncCore.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: end() is end_(); processes run in begin(), without threads.

-- Runs the processes that work beside the main loop: unit physics and avoidance.
--
-- Java submits each process() to a thread in begin(), and waits for it in end(). Nothing between the two reads what a
-- process writes: physics hands its results over in its next begin(), and avoidance keeps a second buffer. So running
-- process() at the end of begin() gives what Java gives, and always the same.
local AvoidanceProcess = require("./AvoidanceProcess")
local EventType = require("../game/EventType")
local Events = require("../arc/Events")
local PhysicsProcess = require("./PhysicsProcess")
local Seq = require("../arc/struct/Seq")

local AsyncCore = {}
AsyncCore.__index = AsyncCore

type Fields = {
	-- all processes to be executed each frame
	processes: Seq.Seq,
}

export type AsyncCore = typeof(setmetatable({} :: Fields, AsyncCore))

local varsModule: any = nil
-- Vars, on first use: it makes this.
local function vars(): any
	if varsModule == nil then
		varsModule = (require :: any)("../Vars")
	end
	return varsModule
end

-- Makes Vars.unitPhysics and Vars.avoidance too, as Java's field initializer does.
function AsyncCore.new(): AsyncCore
	local Vars = vars()
	Vars.unitPhysics = PhysicsProcess.new()
	Vars.avoidance = AvoidanceProcess.new()
	local self = setmetatable({ processes = Seq.with(Vars.unitPhysics, Vars.avoidance) } :: Fields, AsyncCore)

	Events.on(EventType.WorldLoadEvent, function()
		for _, p in self.processes do
			p:init()
		end
	end)

	Events.on(EventType.ResetEvent, function()
		for _, p in self.processes do
			p:reset()
		end
	end)
	return self
end

function AsyncCore.begin(self: AsyncCore)
	if vars().state:isPlaying() then
		-- sync begin
		for _, p in self.processes do
			p:begin()
		end

		for _, p in self.processes do
			if p:shouldProcess() then
				p:process()
			end
		end
	end
end

function AsyncCore.end_(self: AsyncCore)
	if vars().state:isPlaying() then
		-- sync end (flush data)
		for _, p in self.processes do
			p:end_()
		end
	end
end

return AsyncCore
