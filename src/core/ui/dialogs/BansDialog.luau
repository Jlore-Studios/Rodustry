--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/ui/dialogs/BansDialog.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: none.

-- The players who are banned from the server, each with a button that lets them in again.
local BaseDialog = require("./BaseDialog")
local Class = require("../../java/Class")
local Icon: any = require("../../gen/Icon")
local ScrollPane = require("../../arc/scene/ui/ScrollPane")
local Table = require("../../arc/scene/ui/layout/Table")
local Tex: any = require("../../gen/Tex")
local Vars: any = require("../../Vars")

local BansDialog: any = setmetatable({}, BaseDialog)
BansDialog.__index = BansDialog
BansDialog.__newindex = (BaseDialog :: any).__newindex

export type BansDialog = any

local function setup(self: any)
	local cont = self.cont
	cont:clear()

	local w, h = 400, 80

	local table_ = Table.new()

	local pane = ScrollPane.new(table_)
	pane:setFadeScrollBars(false)

	local admins = Vars.netServer.admins
	if admins:getBanned().size == 0 then
		table_:add("@server.bans.none")
	end

	for _, info in admins:getBanned() do
		local res = Table.new(Tex.button)
		res:margin(14)

		res:labelWrapString(`IP: [lightgray]{info.lastIP}\n[]Name: [lightgray]{info.lastName}`):width(w - h - 24)
		res:add():growX()
		res:button(Icon.cancel, function()
			Vars.ui:showConfirm("@confirm", "@confirmunban", function()
				admins:unbanPlayerID(info.id)
				setup(self)
			end)
		end)
			:size(h)
			:pad(-14)

		table_:add(res):width(w):height(h)
		table_:row()
	end

	cont:add(pane)
end

function BansDialog.construct(self: any)
	BaseDialog.construct(self, "@server.bans")

	self:addCloseButton()

	setup(self)
	self:shown(function()
		setup(self)
	end)
end

function BansDialog.new(): BansDialog
	local self = setmetatable({}, BansDialog)
	BansDialog.construct(self)
	return self
end

Class.define(BansDialog, {
	name = "mindustry.ui.dialogs.BansDialog",
	kind = "class",
	super = "mindustry.ui.dialogs.BaseDialog",
	opaque = true,
})

return table.freeze(BansDialog) :: any
