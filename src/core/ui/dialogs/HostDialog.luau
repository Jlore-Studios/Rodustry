--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/ui/dialogs/HostDialog.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: no Steam, whose lobbies are the platform's.

-- Hosts a server in the world that's being played, under the name, color and port the player picks.
--
-- Vars.steam is always false here, so its checkbox for friends alone and SteamAdmin's bans aren't.
local BaseDialog = require("./BaseDialog")
local Class = require("../../java/Class")
local Core: any = require("../../arc/Core")
local Events = require("../../arc/Events")
local EventType = require("../../game/EventType")
local JavaString = require("../../java/JavaString")
local PaletteDialog = require("./PaletteDialog")
local Strings = require("../../arc/util/Strings")
local Styles: any = require("../Styles")
local Tex: any = require("../../gen/Tex")
local Throwable = require("../../java/Throwable")
local Time = require("../../arc/util/Time")
local Vars: any = require("../../Vars")

local HostDialog: any = setmetatable({}, BaseDialog)
HostDialog.__index = HostDialog
HostDialog.__newindex = (BaseDialog :: any).__newindex

export type HostDialog = any

function HostDialog.construct(self: any)
	BaseDialog.construct(self, "@hostserver")
	local w = 300
	self.w = w
	local cont = self.cont

	self:addCloseButton()

	cont:tableCons(function(t: any)
		t:add("@name"):padRight(10)
		t:field(Core.settings:getString("name"), function(text: string)
			Vars.player.name = text
			Core.settings:put("name", text)
			Vars.ui.listfrag:rebuild()
		end)
			:grow()
			:pad(8)
			:get()
			:setMaxLength(40)

		local button = t:button(Tex.whiteui, Styles.squarei, 40, function()
			PaletteDialog.new():showCons(function(color: any)
				Vars.player.color:set(color)
				Core.settings:put("color-0", color:rgba())
			end)
		end)
			:size(54)
			:get()
		button:update(function()
			button:getStyle().imageUpColor = Vars.player.color
		end)
	end)
		:width(w)
		:height(70)
		:pad(4)
		:colspan(3)

	cont:row()

	local portField: any

	cont:tableCons(function(t: any)
		t:add("@server.port"):padRight(10)
		portField = t:field(tostring(Core.settings:getInt("port", Vars.port)), function(text: string)
			Core.settings:put("port", Strings.parseInt(text, 6567))
		end)
			:pad(8)
			:grow()
			:maxTextLength(5)
			:valid(function(text: string): boolean
				local port = Strings.parseInt(text)
				return port >= 1 and port <= 65535
			end)
			:get()
	end)
		:width(w)
		:height(70)
		:pad(4)
		:colspan(3)

	cont:row()

	cont:add():width(65)

	cont:button("@host", function()
		if JavaString.trim(Core.settings:getString("name")) == "" then
			Vars.ui:showInfo("@noname")
			return
		end

		self:runHost()
	end)
		:width(w)
		:height(70)
		:disabledBoolf(function(): boolean
			return not portField:isValid()
		end)

	cont:button("?", function()
		Vars.ui:showInfo("@host.info")
	end)
		:size(65, 70)
		:padLeft(6)

	self:shown(function()
		Core.app:post(function()
			Core.settings:getBoolOnce("hostinfo", function()
				Vars.ui:showInfo("@host.info")
			end)
		end)
	end)
end

function HostDialog.runHost(self: any)
	Vars.ui.loadfrag:show("@hosting")
	Time.runTask(5, function()
		local ok, thrown = pcall(function()
			Vars.net:host(Core.settings:getInt("port", Vars.port))
			Vars.player.admin = true
			Events.fire(EventType.HostEvent.new())
		end)
		if not ok then
			local e = Throwable.of(thrown)
			local message = e:getMessage()
			local inUse = message ~= nil
				and string.find(JavaString.toLowerCase(message), "address already in use", 1, true) ~= nil
			Vars.ui:showException(if inUse then "@server.error.addressinuse" else "@server.error", e)
		end
		Vars.ui.loadfrag:hide()
		self:hide()
	end)
end

function HostDialog.new(): HostDialog
	local self = setmetatable({}, HostDialog)
	HostDialog.construct(self)
	return self
end

Class.define(HostDialog, {
	name = "mindustry.ui.dialogs.HostDialog",
	kind = "class",
	super = "mindustry.ui.dialogs.BaseDialog",
	opaque = true,
})

return table.freeze(HostDialog) :: any
