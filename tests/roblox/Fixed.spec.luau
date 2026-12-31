--!strict
-- Rodustry: original file (GPL-3.0).
-- In which order images become content that can't be edited (roblox/client/render/Fixed), and how long a world's first view waits for its floor
-- by that, in frames.
local assert = require("../assert")
local host = require("./host")
local pixels = require("./pixels")
local roblox: any = require("@lune/roblox")
local Assets = require("../../roblox/client/render/Assets")

-- How many frames Roblox takes for one here: 50 ms.
local TAKES = 3

type Frames = { world: any, service: any, frame: () -> boolean }

local function setup(): Frames
	local world = host.new()
	local service = pixels.service()
	world.services.AssetService = service
	local waiting: { thread } = {}
	local function wait()
		table.insert(waiting, coroutine.running())
		coroutine.yield()
	end
	world.task.wait = wait
	service.slow = function()
		for _ = 1, TAKES do
			wait()
		end
	end
	return {
		world = world,
		service = service,
		-- Returns whether something waits still.
		frame = function(): boolean
			local now = waiting
			waiting = {}
			for _, thread in now do
				assert.truthy(coroutine.resume(thread))
			end
			return #waiting > 0
		end,
	}
end

local function sheets(it: Frames, count: number): () -> number
	local Cells = it.world.load("roblox/client/render/Cells")
	local ready = 0
	for _ = 1, count do
		Cells.make(1, 1, buffer.create(4), function()
			ready += 1
		end)
	end
	return function(): number
		return ready
	end
end

-- The frames until every chunk of a first view has its floor and its walls, where so many sheets began before, and until all of those are there.
local function firstView(chunks: number, before: number): (number, number)
	local it = setup()
	local ready = sheets(it, before)
	local FloorBaker = it.world.load("roblox/client/render/FloorBaker")
	-- Its pixels are no matter here.
	FloorBaker.paint = function(): boolean
		return false
	end
	local parent = roblox.Instance.new("Folder")
	local ground = FloorBaker.new(Assets.new(), parent, nil, FloorBaker.canvases(8))
	local walls = FloorBaker.new(Assets.new(), parent, nil, ground.canvases)
	local list: any = { count = 0 }
	local baked = 0
	for i = 1, chunks do
		it.world.task.spawn(function()
			local chunk = { x = i, y = 0 }
			assert.truthy(ground:bake(chunk, { list }, it.world.task.wait))
			assert.truthy(walls:bake(chunk, { list }, it.world.task.wait))
			baked += 1
		end)
	end
	local frames, floored, sheeted = 0, 0, 0
	repeat
		local goesOn = it.frame()
		frames += 1
		floored = if floored == 0 and baked == chunks then frames else floored
		sheeted = if sheeted == 0 and ready() == before then frames else sheeted
		assert.truthy(frames < 1000, "it is never done")
	until not goesOn
	return floored, sheeted
end

return {
	["the floor of a world's first view doesn't wait for the sheets that began before it"] = function()
		local alone = firstView(12, 0)
		local floored, sheeted = firstView(12, 20)
		-- Only for two that are being made: at the start, and where no canvas asked for a while and two sheets went on.
		assert.truthy(floored <= alone + 2 * TAKES, `{floored} frames, and {alone} without a sheet`)
		-- And the sheets come right behind: all are made without a frame between.
		assert.truthy(sheeted <= (24 + 20) / 2 * TAKES + 1, `{sheeted} frames until the sheets are there`)
	end,

	["the next one goes on in the frame that one is over in"] = function()
		local it = setup()
		local ready = sheets(it, 9)
		local frames = 0
		while it.frame() do
			frames += 1
		end
		assert.equal({ ready(), frames + 1 }, { 9, 5 * TAKES })
	end,

	["hundreds that can't be made at all don't pile up"] = function()
		local it = setup()
		local Fixed = it.world.load("roblox/client/render/Fixed")
		local over, deep, deepest = 0, 0, 0
		for i = 1, 300 do
			it.world.task.spawn(function()
				Fixed.run(function()
					deep += 1
					deepest = math.max(deepest, deep)
					if i <= 2 then
						it.world.task.wait()
					end
					deep -= 1
				end)
				over += 1
			end)
		end
		it.frame()
		assert.equal(over, 300)
		assert.truthy(deepest <= 2, tostring(deepest))
	end,

	["while something loads as many are made at once as the host says"] = function()
		local it = setup()
		local Fixed = it.world.load("roblox/client/render/Fixed")
		local Breaks = it.world.load("roblox/client/Breaks")
		Fixed.LOADING = 5
		Breaks.loads(true)
		local ready = sheets(it, 7)
		for _ = 1, TAKES do
			it.frame()
		end
		assert.equal(ready(), 5)
		Breaks.loads(false)
		for _ = 1, TAKES do
			it.frame()
		end
		assert.equal(ready(), 7)
	end,
}
