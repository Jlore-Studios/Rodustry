--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/logic/GlobalVarsDialog.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: a view-model: the rows it shows, without their layout.

-- The list of the global variables that programs can read, in sections.
--
-- The translation: setup() returns the rows, and whatever shows the dialog draws them.
local Core = require("../arc/Core")
local Vars = require("../Vars")

local GlobalVarsDialog = {}
GlobalVarsDialog.__index = GlobalVarsDialog

export type GlobalVarsDialog = typeof(setmetatable({}, GlobalVarsDialog))

-- A section's title, or a variable with its description, which may be empty.
export type Row = { section: string?, name: string?, description: string? }

function GlobalVarsDialog.new(): GlobalVarsDialog
	return setmetatable({}, GlobalVarsDialog)
end

function GlobalVarsDialog.setup(_self: GlobalVarsDialog): { Row }
	local rows: { Row } = {}
	for _, entry in Vars.logicVars:getEntries() do
		if string.sub(entry.name, 1, 7) == "section" then
			local key = "lglobal." .. entry.name
			table.insert(rows, { section = Core.bundle:get(key, "@" .. key) })
		else
			local desc = entry.description
			if desc == nil or desc == "" then
				desc = Core.bundle:get("lglobal." .. entry.name, "")
			end
			table.insert(rows, { name = entry.name, description = desc })
		end
	end
	return rows
end

return GlobalVarsDialog
