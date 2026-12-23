--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/ui/dialogs/AdminsDialog.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: none.

-- The server's admins, each with a button that makes them one no more.
local BaseDialog = require("./BaseDialog")
local Class = require("../../java/Class")
local Core: any = require("../../arc/Core")
local Groups = require("../../gen/Groups")
local Icon: any = require("../../gen/Icon")
local ScrollPane = require("../../arc/scene/ui/ScrollPane")
local Table = require("../../arc/scene/ui/layout/Table")
local Tex: any = require("../../gen/Tex")
local Vars: any = require("../../Vars")

local AdminsDialog: any = setmetatable({}, BaseDialog)
AdminsDialog.__index = AdminsDialog
AdminsDialog.__newindex = (BaseDialog :: any).__newindex

export type AdminsDialog = any

local function setup(self: any)
	local cont = self.cont
	cont:clear()

	local w, h = 400, 80

	local table_ = Table.new()

	local pane = ScrollPane.new(table_)
	pane:setFadeScrollBars(false)

	local admins = Vars.netServer.admins
	if admins:getAdmins().size == 0 then
		table_:add("@server.admins.none")
	end

	for _, info in admins:getAdmins() do
		local res = Table.new(Tex.button)
		res:margin(14)

		res:labelWrapString("[lightgray]" .. info.lastName):width(w - h - 24)
		res:add():growX()
		res:button(Icon.cancel, function()
			local text = Core.bundle:format("@confirmunadmin", { info.lastName })
			Vars.ui:showConfirm("@confirm", text, function()
				admins:unAdminPlayer(info.id)
				Groups.player:each(function(player: any)
					if player ~= nil and not player:isLocal() and player:uuid() == info.id then
						player.admin = false
					end
				end)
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

function AdminsDialog.construct(self: any)
	BaseDialog.construct(self, "@server.admins")

	self:addCloseButton()

	setup(self)
	self:shown(function()
		setup(self)
	end)
end

function AdminsDialog.new(): AdminsDialog
	local self = setmetatable({}, AdminsDialog)
	AdminsDialog.construct(self)
	return self
end

Class.define(AdminsDialog, {
	name = "mindustry.ui.dialogs.AdminsDialog",
	kind = "class",
	super = "mindustry.ui.dialogs.BaseDialog",
	opaque = true,
})

return table.freeze(AdminsDialog) :: any
