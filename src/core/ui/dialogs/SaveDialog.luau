--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/ui/dialogs/SaveDialog.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: no stack is printed, as there is no console.

-- The saves, to save the game over one or as a new one.
local Class = require("../../java/Class")
local Core = require("../../arc/Core") :: any
local Icon = require("../../gen/Icon") :: any
local LoadDialog = require("./LoadDialog")
local Throwable = require("../../java/Throwable")
local Time = require("../../arc/util/Time")
local Vars = require("../../Vars") :: any

local SaveDialog: any = setmetatable({}, LoadDialog)
SaveDialog.__index = SaveDialog
SaveDialog.__newindex = (LoadDialog :: any).__newindex

export type SaveDialog = any

function SaveDialog.new(): SaveDialog
	local self: any = setmetatable({}, SaveDialog)
	LoadDialog.construct(self, "@savegame")

	self:update(function()
		if Vars.state:isMenu() and self:isShown() then
			self:hide()
		end
	end)
	return self
end

function SaveDialog.addSetup(self: SaveDialog)
	self.buttons
		:button("@save.new", Icon.add, function()
			Vars.ui:showTextInput("@save", "@save.newslot", 30, "", function(text: string)
				Vars.ui:loadAnd("@saving", function()
					Vars.control.saves:addSave(text)
					Core.app:post(function()
						Core.app:post(function()
							self:setup()
						end)
					end)
				end)
			end)
		end)
		:fillX()
		:margin(10)
end

function SaveDialog.modifyButton(self: SaveDialog, button: any, slot: any)
	button:clicked(function()
		if button:childrenPressed() then
			return
		end

		Vars.ui:showConfirm("@overwrite", "@save.overwrite", function()
			self:save(slot)
		end)
	end)
end

function SaveDialog.save(self: SaveDialog, slot: any)
	Vars.ui.loadfrag:show("@saving")

	Time.runTask(5, function()
		self:hide()
		Vars.ui.loadfrag:hide()
		local ok, thrown = pcall(function()
			slot:save()
		end)
		if not ok then
			-- Upstream prints the stack to the console too, which the port has none of.
			Vars.ui:showException("[accent]" .. Core.bundle:get("savefail"), Throwable.of(thrown))
		end
	end)
end

Class.define(SaveDialog, {
	name = "mindustry.ui.dialogs.SaveDialog",
	kind = "class",
	super = "mindustry.ui.dialogs.LoadDialog",
	opaque = true,
})

return table.freeze(SaveDialog) :: any
