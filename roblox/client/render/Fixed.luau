--!strict
-- Rodustry: original file (GPL-3.0).
-- Has Roblox make content that can't be edited of images that can, a few at a time.
--
--   Fixed.run(run)           run, once fewer than MOST others do. It may yield, and it is over as it returns
--   Fixed.make(content)      what can't be edited of an image's content, or nil if Roblox can't make it. For run
--   Fixed.content(content)   both
--   Fixed.content(content, true)   the same before all that wait: something else waits for it (Fixed.run has that too)
--
-- Roblox makes it in its background threads, 15 to 100 ms for each. Twenty of them began in one frame as a battle came with its sheets. They took every such
-- thread, the ones that a frame's own work goes to among them, and that frame took 100 to 350 ms.
--
-- The next one goes on as soon as one is over, not a frame later. As a world comes, its floor is drawn into a few canvases, and a chunk that has none is
-- black until one is given back. So the canvases go before the sheets, without which there are only more sprites for a while.
local AssetService = game:GetService("AssetService")

local Breaks = require("../Breaks")

local Fixed = {
	-- How many are made at once. Six images of 960 by 960 took 114 ms all at once, 147 by threes, 226 by twos and 350 one by one.
	MOST = 2,
	-- The same while something loads (Breaks.loads), from a world's first packet until it has been shown for a second. Nobody plays then, so the floor may be
	-- worth a longer frame: for Studio to say.
	LOADING = 2,
}

local busy = 0
-- Those that wait, each in its order.
local before: { thread }, others: { thread } = {}, {}
local isGiving = false

local function most(): number
	return if Breaks.isLoading() then Fixed.LOADING else Fixed.MOST
end

-- Lets the next ones go on. One that is over at once asks for this again: the first who asked goes on with it, however many there are.
local function give()
	if isGiving then
		return
	end
	isGiving = true
	while busy < most() do
		local thread = table.remove(before, 1) or table.remove(others, 1)
		if thread == nil then
			break
		end
		busy += 1
		task.spawn(thread)
	end
	isGiving = false
end

function Fixed.run<T...>(run: () -> T..., isFirst: boolean?): T...
	if busy < most() then
		busy += 1
	else
		table.insert(if isFirst then before else others, coroutine.running())
		coroutine.yield()
	end
	local got = table.pack(pcall(run :: any))
	busy -= 1
	give()
	if not got[1] then
		error(got[2], 0)
	end
	return table.unpack(got, 2, got.n)
end

function Fixed.make(content: Content): Content?
	local ok, result, made = pcall(function(): (any, any)
		return AssetService:CreateDataModelContentAsync(content)
	end)
	return if ok and result == Enum.CreateContentResult.Success then made else nil
end

function Fixed.content(content: Content, isFirst: boolean?): Content?
	return Fixed.run(function(): Content?
		return Fixed.make(content)
	end, isFirst)
end

return Fixed
