--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/ui/dialogs/PaletteDialog.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: show(cons) is showCons.

-- Picks one of the colors a player can have.
--
-- Java's show(Cons<Color>) is showCons.
local Class = require("../../java/Class")
local Dialog = require("../../arc/scene/ui/Dialog")
local Styles = require("../Styles")
local Tex = require("../../gen/Tex")
local Vars = require("../../Vars")

local PaletteDialog: any = setmetatable({}, Dialog)
PaletteDialog.__index = PaletteDialog
PaletteDialog.__newindex = (Dialog :: any).__newindex

export type PaletteDialog = any

local function build(self: any)
	self.cont:tableCons(function(t: any)
		for i, color in Vars.playerColors do
			local button = t:button(Tex.whiteui, Styles.squareTogglei, 34, function()
				self.cons(color)
				self:hide()
			end)
				:size(48)
				:get()
			button:setChecked(Vars.player.color:equals(color))
			button:getStyle().imageUpColor = color

			if (i - 1) % 4 == 3 then
				t:row()
			end
		end
	end)

	self:closeOnBack()
end

function PaletteDialog.construct(self: any)
	(Dialog :: any).construct(self, "")
	self.cons = nil
	build(self)
end

function PaletteDialog.new(): PaletteDialog
	local self = setmetatable({}, PaletteDialog)
	PaletteDialog.construct(self)
	return self
end

function PaletteDialog.showCons(self: PaletteDialog, cons: (any) -> ())
	self.cons = cons
	self:show()
end

Class.define(PaletteDialog, {
	name = "mindustry.ui.dialogs.PaletteDialog",
	kind = "class",
	super = "arc.scene.ui.Dialog",
	opaque = true,
})

return table.freeze(PaletteDialog) :: any
