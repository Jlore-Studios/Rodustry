--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/ui/dialogs/PausedDialog.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the button for hosting is disabled where that can't be (Net.canHost), a host may leave entries out, add the way to the credits, buttons for invites, for the list of players, to a campaign's planets and of its own, and have the menu fit low windows, and the campaign can be the player's own on a server (OwnedCampaign).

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
--
-- ways is the host's: whether a campaign's menu has Planet Map and Research at a computer too, over all else, as upstream has them on a phone.
-- Upstream's keys for them are the only way there otherwise.
-- own is the host's: the entries of a place's own in a server's world, { id, text, icon?, before? }: before is the one of ENTRIES that it
-- stands before, and without it it is the last. pressed hears the id of one that was pressed, once the menu is closed.
-- room is a function of the host's: how wide and high the menu may be, in the scene's pixels. With it nothing of the menu lies over its title or
-- off the screen: where there is little room the buttons are lower, or in more columns. Upstream's first row lies over the title there.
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
local Scl = require("../../arc/scene/ui/layout/Scl")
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

-- The entries of ENTRIES that share a row at a computer, or a place on a phone, by the one that stands for them.
local TOGETHER: { [string]: string } = { load = "save", database = "save", invite = "host", players = "host" }

-- The place's own entries that stand before one of upstream's, or after them all if at is nil.
local function ownAt(self: any, at: string?): { any }
	local out = {}
	if self.own ~= nil and Vars.net:client() then
		for _, one in self.own do
			local before = if one.before ~= nil then TOGETHER[one.before] or one.before else nil
			if before == at then
				table.insert(out, one)
			end
		end
	end
	return out
end

local function press(self: any, id: string): () -> ()
	return function()
		self:hide()
		self.pressed(id)
	end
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
	self.ways = false
	self.own = nil
	self.pressed = nil
	self.room = nil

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

	-- One without the other has the whole row.
	local function alone(button: any)
		button:colspan(2):width(dw * 2 + 10)
	end

	-- Ends the row, unless a row has just ended.
	local function row()
		local cells = cont:getCells()
		if cells.size > 0 and not cells:peek():isEndRow() then
			cont:row()
		end
	end

	-- The place's own, two in a row.
	local function own(at: string?)
		local all = ownAt(self, at)
		if #all > 0 then
			row()
		end
		for i, one in all do
			local icon = if one.icon ~= nil then Icon[one.icon] else nil
			local button = if icon ~= nil
				then cont:button(one.text, icon, press(self, one.id))
				else cont:button(one.text, press(self, one.id))
			button:name(one.id)
			button:get():getLabel():setEllipsisBool(true)
			button:get():getLabelCell():minWidth(0)
			if i % 2 == 1 and i == #all then
				alone(button)
			end
			if i % 2 == 0 or i == #all then
				cont:row()
			end
		end
	end

	local sector = state.rules.sector
	if self.room ~= nil and sector ~= nil then
		tpad = 5
	end
	if self.ways and state:isCampaign() then
		tpad = 5
		cont:button("@planetmap", Icon.map, function()
			hide()
			ui.planet:show()
		end):name("planetmap")
		cont:button("@research", Icon.tree, showLater(ui.research)):name("research"):row()
	end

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

	own("settings")
	local back = cont:button("@back", Icon.left, hide):name("back")
	if has(self, "settings") then
		cont:button("@settings", Icon.settings, showLater(ui.settings)):name("settings")
	else
		alone(back)
	end
	row()
	own("save")

	if not state:isCampaign() and not state:isEditor() then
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

	row()
	own("host")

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

	row()
	own("quit")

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
	own(nil)
end

local function rebuildMobile(self: any, hide: () -> ())
	local cont, state, net, ui = self.cont, Vars.state, Vars.net, Vars.ui
	cont:defaults():size(130):pad(5)
	local function own(at: string?)
		for _, one in ownAt(self, at) do
			local icon = if one.icon ~= nil then Icon[one.icon] else nil
			if icon ~= nil then
				cont:buttonRow(one.text, icon, press(self, one.id)):name(one.id)
			else
				local button = cont:button(one.text, press(self, one.id)):name(one.id):get()
				button:getLabelCell():pad(4):growX():wrap()
			end
		end
	end

	cont:buttonRow("@back", Icon.play, hide)
	own("settings")
	if has(self, "settings") then
		cont:buttonRow("@settings", Icon.settings, showLater(ui.settings))
	end
	own("save")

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
	own("host")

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

	own("quit")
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
	own(nil)
end

-- The buttons as they are in the rows of the menu, without a hidden one that takes no room.
local function rowsOf(cont: any): { { any } }
	local out: { { any } } = { {} }
	for _, cell in cont:getCells() do
		local button = cell:get()
		if button ~= nil and (Vars.state.rules.sector ~= nil or cell.padTopField >= 0) then
			table.insert(
				out[#out],
				{ button = button, columns = cell.colspanField, width = cell.minWidthField / Scl.scl(1) }
			)
		end
		if cell:isEndRow() and #out[#out] > 0 then
			table.insert(out, {})
		end
	end
	if #out[#out] == 0 then
		table.remove(out)
	end
	return out
end

-- The heights that a computer's buttons may have where there is little room, the least that one is wide where rows stand beside each
-- other, and a phone's sizes.
local HIGHEST, LOWEST, NARROWEST = 55, 40, 150
local LARGEST, SMALLEST, STEP = 130, 80, 10

-- At a computer: rows that don't fit are lower, down to LOWEST, or else stand beside each other.
local function fitDesktop(cont: any, rows: { { any } }, width: number, height: number)
	local beside, high = 1, 0
	local most = math.max(1, math.floor(width / (2 * NARROWEST + 20)))
	for count = 1, most do
		beside = count
		high = math.min(HIGHEST, math.floor(height / math.ceil(#rows / count)) - 10)
		if high >= LOWEST then
			break
		end
	end
	local half = math.min(220, math.floor((width / beside - 20) / 2))
	cont:clear()
	cont:defaults():height(math.max(high, 10)):pad(5)
	for i, row in rows do
		for _, one in row do
			local whole = if one.columns == 2 then half * 2 + 10 else half
			cont:add(one.button):colspan(one.columns):width(math.min(one.width, whole))
		end
		if i % beside == 0 then
			cont:row()
		end
	end
end

-- On a phone: in as many columns as it takes, as large as they can be.
local function fitMobile(cont: any, rows: { { any } }, width: number, height: number)
	local all: { any } = {}
	for _, row in rows do
		table.move(row, 1, #row, #all + 1, all)
	end
	local size, columns = SMALLEST, math.max(1, math.floor(width / (SMALLEST + 10)))
	for try = LARGEST, SMALLEST, -STEP do
		local down, across = math.floor(height / (try + 10)), math.floor(width / (try + 10))
		if down * across >= #all then
			size, columns = try, math.min(across, math.max(3, math.ceil(#all / down)))
			break
		end
	end
	cont:clear()
	cont:defaults():size(size):pad(5)
	for i, one in all do
		cont:add(one.button)
		if i % columns == 0 then
			cont:row()
		end
	end
end

-- Has the menu fit in the host's room, if it doesn't as upstream lays it out. A phone's rows are as long as each other with a place's own.
local function fit(self: any)
	local cont, unit = self.cont, Scl.scl(1)
	local width, height = self.room()
	width -= self:getMarginLeft() + self:getMarginRight()
	height -= self:getMarginTop() + self:getMarginBottom() + self.titleTable:getPrefHeight()
	local mixed = Vars.mobile and self.own ~= nil and Vars.net:client()
	if mixed or cont:getPrefWidth() > width or cont:getPrefHeight() > height then
		if Vars.mobile then
			fitMobile(cont, rowsOf(cont), width / unit, height / unit)
		else
			fitDesktop(cont, rowsOf(cont), width / unit, height / unit)
		end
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
	if self.room ~= nil then
		fit(self)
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
