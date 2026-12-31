--!strict
--!native
-- Rodustry: original file (GPL-3.0).

-- The queue of what a team has to build again (TeamData.plans): Arc's Queue, which also knows at which tiles its plans are. Upstream goes through all of them for
-- each building that is destroyed, to find the one that was at its tile before ("painful O(n)"), and mostly there is none: of a base of 6,700 that is blown
-- up at once that took nine tenths of the time. A plan doesn't move while it is in here.
local Queue = require("../arc/struct/Queue")

local Plans = setmetatable({}, Queue) :: any
Plans.__index = Plans
Plans.__iter = (Queue :: any).__iter
Plans.__tostring = (Queue :: any).__tostring

export type Plans = any

-- By tile, how many plans are at it: `counts`, from the first time that somebody asks.
local function came(self: any, plan: any)
	local counts = self.counts
	if counts ~= nil then
		local at = plan.y * 65536 + plan.x
		counts[at] = (counts[at] or 0) + 1
	end
end

local function went(self: any, plan: any): any
	local counts = self.counts
	if counts ~= nil then
		local at = plan.y * 65536 + plan.x
		local count = counts[at]
		counts[at] = if count > 1 then count - 1 else nil
	end
	return plan
end

function Plans.new(initialSize: number?): Plans
	return setmetatable(Queue.new(initialSize) :: any, Plans)
end

-- Whether a plan is at this tile.
function Plans.has(self: Plans, x: number, y: number): boolean
	if self.counts == nil then
		self.counts = {}
		for i = 0, self.size - 1 do
			came(self, self:get(i))
		end
	end
	return self.counts[y * 65536 + x] ~= nil
end

function Plans.addLast(self: Plans, plan: any)
	Queue.addLast(self, plan)
	came(self, plan)
end

function Plans.addFirst(self: Plans, plan: any)
	Queue.addFirst(self, plan)
	came(self, plan)
end

function Plans.removeFirst(self: Plans): any
	return went(self, Queue.removeFirst(self))
end

function Plans.removeLast(self: Plans): any
	return went(self, Queue.removeLast(self))
end

function Plans.removeIndex(self: Plans, index: number): any
	return went(self, Queue.removeIndex(self, index))
end

function Plans.clear(self: Plans)
	Queue.clear(self)
	self.counts = nil
end

return Plans
