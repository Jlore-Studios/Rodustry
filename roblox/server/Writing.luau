--!strict
-- Rodustry: original file (GPL-3.0).
-- One writing of the world, or of its campaign, beside the game (Game.later), and what came of it for everyone who waits:
--
--   local writing = Writing.new(world, clock())
--   game:later(function()
--       writing:run(function() return world:captureCampaign(true) end)
--   end)
--   writing:isOpen(world)   whether one who asks now for that world may have this one, too: it will be the world as it is now or later
--   writing:isOver()        whether nothing more comes of it: `state` is there, or `problem` says why not, or neither, as it was dropped
local Writing = {}
Writing.__index = Writing

export type Writing = typeof(setmetatable(
	{} :: {
		-- The world that it is of, and when it was asked for. With another one the game drops it (Game.later).
		world: any,
		began: number,
		-- Whether the world has been taken. What is left is to make it small.
		taken: boolean,
		done: boolean,
		state: buffer?,
		problem: string?,
		thread: thread?,
		-- How many wait for it, and whether the campaign's own store does.
		waiting: number,
		keeps: boolean,
		-- For that store: whether something had happened that is worth a save.
		due: boolean,
	},
	Writing
))

function Writing.new(world: any, began: number): Writing
	return setmetatable({
		world = world,
		began = began,
		taken = false,
		done = false,
		state = nil :: buffer?,
		problem = nil :: string?,
		thread = nil :: thread?,
		waiting = 0,
		keeps = false,
		due = false,
	}, Writing)
end

-- capture: World.capture or World.captureCampaign, with true. took runs in the tick in which the world was taken.
function Writing.run(self: Writing, capture: () -> () -> buffer, took: (() -> ())?)
	self.thread = coroutine.running()
	local ok, result: any = pcall(function(): any
		local finish = capture()
		self.taken = true
		if took ~= nil then
			took()
		end
		return finish()
	end)
	if ok then
		self.state = result
	else
		self.problem = tostring(result)
	end
	self.done = true
end

-- Nobody wants it any more.
function Writing.drop(self: Writing)
	self.done = true
end

function Writing.isOver(self: Writing): boolean
	local thread = self.thread
	if not self.done and thread ~= nil and coroutine.status(thread) == "dead" then
		-- Roblox stopped it, for going on too long.
		self.problem, self.done = "its script was stopped", true
	end
	return self.done
end

function Writing.isOpen(self: Writing, world: any): boolean
	return self.world == world and not self.taken and not self:isOver()
end

return Writing
