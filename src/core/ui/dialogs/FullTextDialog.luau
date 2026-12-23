--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/ui/dialogs/FullTextDialog.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: show(titleText, text) is showText.

-- A text that fills the screen, under a title.
--
-- Java's show(String, String) is showText: a dialog's own show() stays Dialog's, which it calls.
local Align = require("../../arc/util/Align")
local BaseDialog = require("./BaseDialog")
local Class = require("../../java/Class")

local FullTextDialog: any = setmetatable({}, BaseDialog)
FullTextDialog.__index = FullTextDialog
FullTextDialog.__newindex = (BaseDialog :: any).__newindex

export type FullTextDialog = any

function FullTextDialog.construct(self: any)
	BaseDialog.construct(self, "")
	self.shouldPause = true
	self:addCloseButton()
end

function FullTextDialog.new(): FullTextDialog
	local self = setmetatable({}, FullTextDialog)
	FullTextDialog.construct(self)
	return self
end

function FullTextDialog.showText(self: FullTextDialog, titleText: string, text: string)
	self.title:setText(titleText)
	self.cont:clear()
	self.cont:add(text):grow():wrap():labelAlign(Align.center)

	self:show()
end

Class.define(FullTextDialog, {
	name = "mindustry.ui.dialogs.FullTextDialog",
	kind = "class",
	super = "mindustry.ui.dialogs.BaseDialog",
	opaque = true,
})

return table.freeze(FullTextDialog) :: any
