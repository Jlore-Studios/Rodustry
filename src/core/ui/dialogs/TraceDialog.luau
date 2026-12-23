--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/ui/dialogs/TraceDialog.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: show(player, info) is this one's, and any other is Dialog's.

-- What the server knows of a player, for an admin who asked.
local Administration = require("../../net/Administration")
local BaseDialog = require("./BaseDialog")
local Class = require("../../java/Class")
local Core: any = require("../../arc/Core")
local Icon: any = require("../../gen/Icon")
local Styles: any = require("../Styles")
local Table = require("../../arc/scene/ui/layout/Table")
local Tex: any = require("../../gen/Tex")
local Vars: any = require("../../Vars")

local TraceInfo = Administration.TraceInfo

local TraceDialog: any = setmetatable({}, BaseDialog)
TraceDialog.__index = TraceDialog
TraceDialog.__newindex = (BaseDialog :: any).__newindex

export type TraceDialog = any

local function copy(content: string)
	Core.app:setClipboardText(content)
	Vars.ui:showInfoFade("@copied")
end

function TraceDialog.construct(self: any)
	BaseDialog.construct(self, "@trace")

	self:addCloseButton()
end

function TraceDialog.show(self: any, ...: any): any
	local player, info = ...
	if select("#", ...) ~= 2 or getmetatable(info) ~= TraceInfo then
		return BaseDialog.show(self, ...)
	end
	local cont, bundle = self.cont, Core.bundle
	cont:clear()

	local table_ = Table.new(Tex.clear)
	table_:margin(14)
	table_:defaults():pad(1)

	table_:defaults():left()

	local style = Styles.emptyi
	local s = 28

	table_
		:tableCons(function(c: any)
			c:left():defaults():left()
			local function line(key: string, text: string)
				c:button(Icon.copySmall, style, function()
					copy(text)
				end)
					:size(s)
					:padRight(4)
				c:add(bundle:format(key, { text })):row()
			end
			line("trace.playername", player.name)
			line("trace.ip", info.ip)
			line("trace.language", info.locale)
			line("trace.id", info.uuid)
		end)
		:row()

	table_:add(bundle:format("trace.modclient", { info.modded })):row()
	table_:add(bundle:format("trace.mobile", { info.mobile })):row()
	table_:add(bundle:format("trace.times.joined", { info.timesJoined })):row()
	table_:add(bundle:format("trace.times.kicked", { info.timesKicked })):row()

	for i = 0, 1 do
		table_:add(if i == 0 then "@trace.ips" else "@trace.names"):row()
		local list = if i == 0 then info.ips else info.names

		table_
			:paneCons(function(t: any)
				t:left()
				for _, val in list do
					t:add("[lightgray]" .. val):left():row()
				end
			end)
			:padLeft(20)
			:fill()
			:left()
			:row()
	end

	table_:add():pad(5)
	table_:row()

	cont:add(table_)

	return BaseDialog.show(self)
end

function TraceDialog.new(): TraceDialog
	local self = setmetatable({}, TraceDialog)
	TraceDialog.construct(self)
	return self
end

Class.define(TraceDialog, {
	name = "mindustry.ui.dialogs.TraceDialog",
	kind = "class",
	super = "mindustry.ui.dialogs.BaseDialog",
	opaque = true,
})

return table.freeze(TraceDialog) :: any
