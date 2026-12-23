--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/io/SaveReadState.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: none but the language.

-- What one save's reading carries from region to region.
local Seq = require("../arc/struct/Seq")

local SaveReadState = {}
SaveReadState.__index = SaveReadState

export type SaveReadState = typeof(setmetatable(
	{} :: {
		context: any,
		-- True when generating a map preview.
		preview: boolean,
		ruleString: string?,
		allBuildings: any,
	},
	SaveReadState
))

function SaveReadState.new(context: any): SaveReadState
	return setmetatable(
		{ context = context, preview = false, ruleString = nil, allBuildings = Seq.new() },
		SaveReadState
	)
end

return SaveReadState
