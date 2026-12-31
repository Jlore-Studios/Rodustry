--!strict
-- Rodustry: original file (GPL-3.0).
-- Has Roblox make content that can't be edited of images that can, a few at a time.
--
--   Fixed.run(run)           run, once fewer than MOST others do. It may yield, and it is over as it returns
--   Fixed.make(content)      what can't be edited of an image's content, or nil if Roblox can't make it. For run
--   Fixed.content(content)   both
--
-- Roblox makes it in its background threads, 15 to 100 ms for each. Twenty of them began in one frame as a battle came with its sheets. They took every such
-- thread, the ones that a frame's own work goes to among them, and that frame took 100 to 350 ms.
local AssetService = game:GetService("AssetService")

local Fixed = {
	-- How many are made at once. Six images of 960 by 960 took 114 ms all at once, 147 by threes, 226 by twos and 350 one by one.
	MOST = 2,
}

local busy = 0

function Fixed.run<T...>(run: () -> T...): T...
	while busy >= Fixed.MOST do
		task.wait()
	end
	busy += 1
	local got = table.pack(pcall(run :: any))
	busy -= 1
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

function Fixed.content(content: Content): Content?
	return Fixed.run(function(): Content?
		return Fixed.make(content)
	end)
end

return Fixed
