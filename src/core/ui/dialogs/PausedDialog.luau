--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/ui/dialogs/PausedDialog.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the button for hosting is disabled where that can't be (Net.canHost), a host may leave entries out and add the way to the credits and buttons for invites and for the list of players, and the campaign can be the player's own on a server (OwnedCampaign).

-- The menu of a game that's paused.
--
-- entries is a host's own: by name (ENTRIES), which of upstream's entries there are in the world of a server that this is
-- a client of, and all of them if nil. A player's own game has them all.
--
-- credits is a host's too: whether the About dialog is an entry in such a world. Upstream has it in the main menu only,
-- which players may never see there.
--
-- invites is a host's as well: a function that returns what the button for inviting friends does, or nil while there is none.
-- In a server's world it is in the place of the one for hosting, which is no use there, as upstream has it on Steam.
-- players is one that opens the list of players, where the key for it opens another (PlayerListFragment.instead): at a computer it has a
-- button beside that one. A phone has its own on the screen.
local BaseDialog = require("./BaseDialog")
local Class = require("../../java/Class")
local Core = require("../../arc/Core") :: any
local CustomRulesDialog = require("./CustomRulesDialog") :: any
local Icon = require("../../gen/Icon") :: any
local LoadDialog = require("./LoadDialog")
local Log = require("../../arc/util/Log")
local MapProcessorsDialog = require("../../editor/MapProcessorsDialog") :: any
local OwnedCampaign = require("../../net/OwnedCampaign")
local SaveDialog = require("./SaveDialog")
local Table = require("../../arc/scene/ui/layout/Table") :: any
local Throwable = require("../../java/Throwable")
local Vars = require("../../Vars") :: any

local PausedDialog: any = setmetatable({}, BaseDialog)
PausedDialog.__index = PausedDialog
PausedDialog.__newindex = (BaseDialog :: any).__newindex

export type PausedDialog = any

-- The names of the entries that a server's world has, upstream's, "invite" and "players". On a phone "database" is where "load" is on a computer.
PausedDialog.ENTRIES = table.freeze({ "settings", "save", "load", "database", "host", "invite", "players", "quit" })

-- Whether the menu has one of them.
local function has(self: any, entry: string): boolean
	return self.entries == nil or not Vars.net:client() or self.entries[entry] == true
end

-- What the button for inviting does in a server's world, or nil.
local function inviting(self: any): (() -> ())?
	return if self.invites ~= nil and Vars.net:client() and has(self, "invite") then self.invites() else nil
end

-- Required here, since what sends a call may need the interface.
local function call(): any
	return (require :: any)("../../gen/Call")
end

function PausedDialog.new(): PausedDialog
	local self: any = setmetatable({}, PausedDialog)
	BaseDialog.construct(self, "@menu")
	self.processors = MapProcessorsDialog.new()
	self.saveDialog = SaveDialog.new()
	self.loadDialog = LoadDialog.new()
	self.rulesDialog = CustomRulesDialog.new()
	self.shouldPause = true
	self.entries = nil
	self.credits = false
	self.invites = nil
	self.players = nil

	self:clearChildren()
	self:add(self.titleTable):growX():row()

	self:stack({
		self.cont,
		Table.new(function(t: any)
			t:bottom():left()
			t:button(Icon.book, function()
				local toEdit = Vars.state.rules:copy()
				self.rulesDialog:showRules(toEdit, function(): any
					return Vars.state.rules:copy()
				end)
				self.rulesDialog:hidden(function()
					--apply rule changes only once it is hidden
					Vars.state.rules = toEdit
					call().setRules(toEdit)
				end)
			end)
				:size(70)
				:tooltip("@customize")
				:visibleBoolp(function(): boolean
					return Vars.state.rules.allowEditRules and (Vars.net:server() or not Vars.net:active())
				end)
		end),
	})
		:grow()
		:row()

	self:shown(function()
		self:rebuild()

		if Vars.state:isCampaign() then
			Vars.state:getPlanet():saveStats()
		end
	end)

	self:addCloseListener()
	return self
end

-- What quitting does: it saves first if the game saves by itself.
local function quitText(): string
	local current = Vars.control.saves:getCurrent()
	return if current ~= nil and current:isAutosave() then "@save.quit" else "@quit"
end

local function showLater(dialog: any): () -> ()
	return function()
		dialog:show()
	end
end

local function rebuildDesktop(self: any, hide: () -> ())
	local cont, state, net, ui, steam = self.cont, Vars.state, Vars.net, Vars.ui, Vars.steam
	local tpad = -60

	if steam then
		tpad = 0

		cont:check("@steam.friendsonly", not Core.settings:getBool("steampublichost2"), function(val: boolean)
			Core.settings:put("steampublichost2", not val)
			Vars.platform:updateLobby()
		end)
			:colspan(2)
			:left()
			:with(function(c: any)
				ui:addDescTooltip(c, "@steam.friendsonly.tooltip")
			end)
			:width(440)
			:visibleBoolp(function(): boolean
				return net:server()
			end)
			:center()
			:colspan(2)
			:fillX()
			:padBottom(10)
			:padTop(-60)
			:row()
	end

	local dw = 220
	cont:defaults():width(dw):height(55):pad(5)

	local sector = state.rules.sector
	local showObjective = sector ~= nil and sector.preset ~= nil and sector.preset.description ~= nil

	if showObjective then
		cont:button("@objective", Icon.info, function()
			local now = Vars.state.rules.sector
			ui.fullText:showText(
				"@objective",
				if now ~= nil and now.preset ~= nil then now.preset.description else "oh dear"
			)
		end):padTop(tpad)
	end

	cont:button("@abandon", Icon.cancel, function()
		ui.planet:abandonSectorConfirm(Vars.state.rules.sector, hide)
	end)
		:padTop(tpad)
		:colspan(if showObjective then 1 else 2)
		:width(if showObjective then dw else dw * 2 + 10)
		:disabledBoolf(function(): boolean
			return OwnedCampaign.isGuest() or Vars.state.gameOver
		end)
		:visibleBoolp(function(): boolean
			return Vars.state.rules.sector ~= nil
		end)
		:row()

	-- One without the other has the whole row.
	local function alone(button: any)
		button:colspan(2):width(dw * 2 + 10)
	end

	local back = cont:button("@back", Icon.left, hide):name("back")
	if has(self, "settings") then
		cont:button("@settings", Icon.settings, showLater(ui.settings)):name("settings")
	else
		alone(back)
	end

	if not state:isCampaign() and not state:isEditor() then
		cont:row()
		local save: any, load: any
		if has(self, "save") then
			save = cont:button("@savegame", Icon.save, showLater(self.saveDialog))
		end
		if has(self, "load") then
			load = cont:button("@loadgame", Icon.upload, showLater(self.loadDialog)):disabledBoolf(function(): boolean
				return net:active()
			end)
		end
		if (save == nil) ~= (load == nil) then
			alone(save or load)
		end
	end

	cont:row()

	local invites = inviting(self)
	local players = self.players ~= nil and net:client() and has(self, "players")
	if invites ~= nil or players then
		local invite = if invites ~= nil then cont:button("@invitefriends", Icon.host, invites):name("invite") else nil
		local list = if players
			then cont:button("@keybind.player_list.name", Icon.players, function()
				hide()
				self.players()
			end):name("players")
			else nil
		if invite == nil or list == nil then
			alone(invite or list)
		end
	elseif has(self, "host") then
		--the button runs out of space when the editor button is added, so use the mobile text
		cont:button(if state:isEditor() then "@hostserver.mobile" else "@hostserver", Icon.host, function()
			if net:server() and steam then
				Vars.platform:inviteFriends()
			else
				ui.host:show()
			end
		end)
			:disabledBoolf(function(): boolean
				return not ((steam and net:server()) or not net:active()) or not net:canHost()
			end)
			:colspan(if state:isEditor() then 1 else 2)
			:width(if state:isEditor() then dw else dw * 2 + 10)
			:update(function(e: any)
				e:setText(
					if net:server() and steam
						then "@invitefriends"
						elseif Vars.state:isEditor() then "@hostserver.mobile"
						else "@hostserver"
				)
			end)
	end

	if state:isEditor() then
		cont:button("@editor.worldprocessors", Icon.logic, function()
			self:hide()
			self.processors:show()
		end)
	end

	cont:row()

	if self.credits and net:client() then
		cont:button("@about.button", Icon.info, showLater(ui.about)):colspan(2):width(dw + 10):row()
	end

	if has(self, "quit") then
		cont:button("@quit", Icon.exit, function()
			self:showQuitConfirm()
		end)
			:colspan(2)
			:width(dw + 10)
			:update(function(s: any)
				s:setText(quitText())
			end)
	end
end

local function rebuildMobile(self: any, hide: () -> ())
	local cont, state, net, ui = self.cont, Vars.state, Vars.net, Vars.ui
	cont:defaults():size(130):pad(5)
	cont:buttonRow("@back", Icon.play, hide)
	if has(self, "settings") then
		cont:buttonRow("@settings", Icon.settings, showLater(ui.settings))
	end

	if not state:isCampaign() and not state:isEditor() then
		if has(self, "save") then
			cont:buttonRow("@save", Icon.save, showLater(self.saveDialog))
		end

		cont:row()

		if has(self, if net:active() then "database" else "load") then
			cont:buttonRow("@load", Icon.download, function()
				if net:active() then
					ui.database:show()
				else
					self.loadDialog:show()
				end
			end):update(function(t: any)
				local image = t:getChildren():first()
				image:setDrawable(if net:active() then Icon.book else Icon.download)
				t:setText(if net:active() then "@database" else "@load")
			end)
		end
	elseif state:isCampaign() then
		cont:buttonRow("@research", Icon.tree, showLater(ui.research))

		cont:row()

		cont:buttonRow("@planetmap", Icon.map, function()
			hide()
			ui.planet:show()
		end)
	else
		cont:row()
	end

	local invites = inviting(self)
	if invites ~= nil then
		cont:buttonRow("@invitefriends", Icon.host, invites):name("invite"):update(function(s: any)
			s:getLabelCell():growX():wrap()
		end)
	elseif has(self, "host") then
		cont:buttonRow("@hostserver.mobile", Icon.host, showLater(ui.host)):disabledBoolf(function(): boolean
			return net:active() or not net:canHost()
		end)
	end

	if self.credits and net:client() then
		cont:buttonRow("@about.button", Icon.info, showLater(ui.about))
	end

	if has(self, "quit") then
		cont:buttonRow("@quit", Icon.exit, function()
			self:showQuitConfirm()
		end):update(function(s: any)
			s:setText(quitText())
			s:getLabelCell():growX():wrap()
		end)
	end
end

function PausedDialog.rebuild(self: PausedDialog)
	self.cont:clear()

	self:update(function()
		if Vars.state:isMenu() and self:isShown() then
			self:hide()
		end
	end)

	local function hide()
		self:hide()
	end
	if not Vars.mobile then
		rebuildDesktop(self, hide)
	else
		rebuildMobile(self, hide)
	end
end

function PausedDialog.showQuitConfirm(self: PausedDialog)
	local function quit()
		self:runExitSave()
		self:hide()
	end

	if Vars.confirmExit then
		Vars.ui:showConfirm("@confirm", "@quit.confirm", quit)
	else
		quit()
	end
end

function PausedDialog.checkPlaytest(_self: PausedDialog): boolean
	if Vars.state.playtestingMap ~= nil then
		--no exit save here
		local testing = Vars.state.playtestingMap
		Vars.logic:reset()
		Vars.ui.editor:resumeAfterPlaytest(testing)
		return true
	end
	return false
end

-- save: whether the game saves, if it saves by itself. True if it's left out.
function PausedDialog.runExitSave(self: PausedDialog, save: boolean?)
	local wasClient = Vars.net:client()
	if Vars.net:client() then
		Vars.netClient:disconnectQuietly()
	end

	if Vars.state:isEditor() and not wasClient then
		Vars.ui.editor:resumeEditing()
		return
	elseif self:checkPlaytest() then
		return
	end

	local current = Vars.control.saves:getCurrent()
	if current == nil or not current:isAutosave() or wasClient or Vars.state.gameOver or Vars.disableSave then
		Vars.logic:reset()
		return
	end

	if save ~= false then
		Vars.ui:loadAnd("@saving", function()
			local ok, thrown = pcall(function()
				Vars.control.saves:getCurrent():save()
			end)
			if not ok then
				local e = Throwable.of(thrown)
				Log.errThrowable(e)
				Vars.ui:showException("[accent]" .. Core.bundle:get("savefail"), e)
			end
			Vars.logic:reset()
		end)
	end
end

Class.define(PausedDialog, {
	name = "mindustry.ui.dialogs.PausedDialog",
	kind = "class",
	super = "mindustry.ui.dialogs.BaseDialog",
	opaque = true,
})

return table.freeze(PausedDialog) :: any
