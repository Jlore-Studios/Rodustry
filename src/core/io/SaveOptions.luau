--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/io/SaveOptions.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: rests, for a host that may rest as it writes, and ahead.

-- How a save is written.
local SaveOptions = {}
SaveOptions.__index = SaveOptions

export type SaveOptions = typeof(setmetatable(
	{} :: {
		embedAssets: boolean,
		extraTags: any?,
		-- Whether the host may rest as the tiles are written (Threads.rest): the editor's map stands still meanwhile. A
		-- server writes its world in the middle of a tick, for whoever joins, which must not wait.
		rests: boolean,
		-- Not Java's: what of the save was written ahead (SaveAhead), or nil.
		ahead: any,
	},
	SaveOptions
))

function SaveOptions.new(): SaveOptions
	return setmetatable({ embedAssets = false, extraTags = nil, rests = false, ahead = nil :: any }, SaveOptions)
end

return SaveOptions
