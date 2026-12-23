--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/ui/dialogs/CustomGameDialog.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: none.

-- The maps a player can play.
local Class = require("../../java/Class")
local MapListDialog = require("./MapListDialog")
local MapPlayDialog = require("./MapPlayDialog")

local CustomGameDialog: any = setmetatable({}, MapListDialog)
CustomGameDialog.__index = CustomGameDialog
CustomGameDialog.__newindex = (MapListDialog :: any).__newindex

export type CustomGameDialog = any

function CustomGameDialog.new(): CustomGameDialog
	local self: any = setmetatable({}, CustomGameDialog)
	MapListDialog.construct(self, "@customgame", false)
	self.dialog = MapPlayDialog.new()
	return self
end

function CustomGameDialog.showMap(self: CustomGameDialog, map: any)
	self.dialog:showMap(map)
end

Class.define(CustomGameDialog, {
	name = "mindustry.ui.dialogs.CustomGameDialog",
	kind = "class",
	super = "mindustry.ui.dialogs.MapListDialog",
	opaque = true,
})

return table.freeze(CustomGameDialog) :: any
