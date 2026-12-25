--!strict
-- Rodustry: original file (GPL-3.0).
-- How long it takes until a picture is whole after the camera was put somewhere else (a respawn, a tap on the small map), for tools/play/client's
-- jump(name, run): sh tools/frame/spikes.sh jump. The scene is tools/frame/spikes/jump.txt.
--
-- Here Roblox answers at once, and there it doesn't. So with JUMP=1 what waits for Roblox does so, in the time of the frames that go by:
-- READ ms for each picture that is read (AssetService:CreateEditableImageAsync), CONTENT ms for each that is fixed (CreateDataModelContentAsync),
-- both assumed and not measured, and a frame for task.wait. A frame takes 1/60 s, or as long as its script if that is longer.
--
-- The picture's floor is whole once each chunk of it that the camera sees has its image. What stands on it is drawn in the first frame, so of
-- that this only says how many pages of sprites Roblox is asked to show that it wasn't before: it has to load those, and nothing here knows how long.
local process = require("@lune/process") :: any

local jump = {}

jump.on = process.env.JUMP ~= nil
local READ = (tonumber(process.env.READ) or 100) / 1000
local CONTENT = (tonumber(process.env.CONTENT) or 50) / 1000
local FRAME = 1 / 60

-- What Roblox was told (standins.told, which sets it).
jump.told = {} :: { [string]: number }

local now = 0
local reads, fixes = 0, 0
type Sleeper = { thread: thread, till: number }
local sleepers: { Sleeper } = {}
-- The pages that Roblox was asked to show so far.
local pages: { [string]: boolean } = {}
local fresh = 0

-- Whether the thread that runs isn't the game's own frame, which goes on at once.
local function beside(): boolean
	local trace = debug.traceback()
	for _, name in { "render/Floor", "render/Sources", "render/Foresight" } do
		if string.find(trace, name, 1, true) ~= nil then
			return true
		end
	end
	return false
end

local function sleep(seconds: number)
	table.insert(sleepers, { thread = coroutine.running(), till = now + seconds })
	coroutine.yield()
end

-- task.wait. Returns whether it waited.
function jump.wait(): boolean
	if not jump.on or not beside() then
		return false
	end
	sleep(0)
	return true
end

-- Has a service's calls take their time.
function jump.watch(service: any)
	if not jump.on then
		return
	end
	local read, fix = service.CreateEditableImageAsync, service.CreateDataModelContentAsync
	function service.CreateEditableImageAsync(...: any): any
		reads += 1
		if beside() then
			sleep(READ)
		end
		return read(...)
	end
	function service.CreateDataModelContentAsync(...: any): (any, any)
		fixes += 1
		if beside() then
			sleep(CONTENT)
		end
		return fix(...)
	end
end

-- What Roblox is asked to load before it is seen.
function jump.preload(service: any)
	if not jump.on then
		return
	end
	local load = service.PreloadAsync
	function service.PreloadAsync(self: any, objects: { any })
		load(self, objects)
		print(`{#objects} pages of sprites are loaded ahead, at {math.round(now * 1000)} ms`)
	end
end

-- One of Roblox's frames begins: who has waited for long enough goes on.
function jump.start()
	if not jump.on then
		return
	end
	local due = {}
	for i = #sleepers, 1, -1 do
		if sleepers[i].till <= now then
			table.insert(due, 1, table.remove(sleepers, i))
		end
	end
	for _, one in due do
		local ok, fault = coroutine.resume(one.thread)
		if not ok then
			error(debug.traceback(one.thread, tostring(fault)), 0)
		end
	end
end

-- And is over, after so many seconds of script.
function jump.stop(took: number)
	now += math.max(FRAME, took)
end

-- A page of sprites is shown.
function jump.shows(image: string)
	if pages[image] == nil then
		pages[image] = true
		fresh += 1
	end
end

-- The chunks of the floor in a box, in world units, and how many of them have their image.
local function floor(floors: any, chunks: any, box: { number }): (number, number)
	local TILE = 8
	local SIZE = chunks.CHUNK * TILE
	local all, there = 0, 0
	for x = math.max(0, (box[1] + TILE / 2) // SIZE), math.min(floors.grid.width - 1, (box[3] + TILE / 2) // SIZE) do
		for y = math.max(0, (box[2] + TILE / 2) // SIZE), math.min(floors.grid.height - 1, (box[4] + TILE / 2) // SIZE) do
			all += 1
			local chunk = floors.grid:at(x, y)
			-- One with nothing on it has no image.
			local record = floors.records[chunk]
			if
				floors.ground.floors[chunk] ~= nil
				or floors.walls.floors[chunk] ~= nil
				or (record ~= nil and record.begun and not record.baking)
			then
				there += 1
			end
		end
	end
	return all, there
end

-- What a jump took: go puts the camera somewhere, frame plays one frame and returns the seconds of its script, and box is what the camera sees.
function jump.measure(name: string, go: () -> (), frame: () -> number, view: any, chunks: any, box: () -> { number })
	local longest, first = 0, 0
	local whole, half = nil :: number?, nil :: number?
	local all, there, after = 0, 0, 0
	-- How many parts were made and moved in the frame with the most.
	local made, moved = 0, 0
	-- When the last of what stands on it was there, if not all comes at once (WorldView.comes).
	local stood: number? = nil
	go()
	reads, fixes, fresh = 0, 0, 0
	local began = now
	for i = 1, 240 do
		local making, moving = jump.told["new Part"] or 0, jump.told["parts moved"] or 0
		local took = frame()
		made = math.max(made, (jump.told["new Part"] or 0) - making)
		moved = math.max(moved, (jump.told["parts moved"] or 0) - moving)
		if i <= 2 then
			first = math.max(first, took)
		end
		if whole == nil then
			longest = math.max(longest, took)
		end
		all, there = floor(view.floors, chunks, box())
		if stood == nil and not view.sprites.pending then
			stood = now - began
		end
		if i == 1 then
			after = there
		end
		if half == nil and there >= all / 2 then
			half = now - began
		end
		if whole == nil and there >= all then
			whole = now - began
		end
	end
	print(
		string.format(
			"%-34s floor whole after %s ms, half of it after %s; %d of %d chunks in the first frame; script: the first %.1f ms, the longest %.1f; %d pictures read, %d fixed, %d new pages shown; in one frame %d parts made and %d moved at most; all stood after %s ms",
			name,
			if whole == nil then "over 4000" else string.format("%4.0f", whole * 1000),
			if half == nil then "-" else string.format("%4.0f", half * 1000),
			after,
			all,
			first * 1000,
			longest * 1000,
			reads,
			fixes,
			fresh,
			made,
			moved,
			if stood == nil then "over 4000" else string.format("%.0f", stood * 1000)
		)
	)
end

return jump
