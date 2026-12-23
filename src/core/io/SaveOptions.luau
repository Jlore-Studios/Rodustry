--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/io/SaveOptions.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: none but the language.

-- How a save is written.
local SaveOptions = {}
SaveOptions.__index = SaveOptions

export type SaveOptions = typeof(setmetatable({} :: { embedAssets: boolean, extraTags: any? }, SaveOptions))

function SaveOptions.new(): SaveOptions
	return setmetatable({ embedAssets = false, extraTags = nil }, SaveOptions)
end

return SaveOptions
