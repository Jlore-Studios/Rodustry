--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/ui/dialogs/LoadDialog.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the fields slots, hidden and pane have a Field suffix; the list's columns are counted by what the scene's margins leave.

-- The saves, to load one. A subclass has its own addSetup and modifyButton.
local Align = require("../../arc/util/Align")
local BaseDialog = require("./BaseDialog")
local BorderImage = require("../BorderImage") :: any
local Class = require("../../java/Class")
local Collapser = require("../../arc/scene/ui/layout/Collapser") :: any
local Core = require("../../arc/Core") :: any
local FileChooser = require("../FileChooser") :: any
local GameState = require("../../core/GameState")
local Gamemode = require("../../game/Gamemode")
local Icon = require("../../gen/Icon") :: any
local JavaString = require("../../java/JavaString")
local Log = require("../../arc/util/Log")
local Num = require("../../java/Num")
local Room = require("../Room")
local SaveIO = require("../../io/SaveIO") :: any
local Scaling = require("../../arc/util/Scaling") :: any
local Scl = require("../../arc/scene/ui/layout/Scl")
local ScrollPane = require("../../arc/scene/ui/ScrollPane") :: any
local Seq = require("../../arc/struct/Seq")
local Strings = require("../../arc/util/Strings")
local Styles = require("../Styles") :: any
local Table = require("../../arc/scene/ui/layout/Table") :: any
local TextButton = require("../../arc/scene/ui/TextButton") :: any
local TextureRegion = require("../../arc/graphics/g2d/TextureRegion") :: any
local Throwable = require("../../java/Throwable")
local Time = require("../../arc/util/Time")
local Vars = require("../../Vars") :: any

local LoadDialog: any = setmetatable({}, BaseDialog)
LoadDialog.__index = LoadDialog
LoadDialog.__newindex = (BaseDialog :: any).__newindex

export type LoadDialog = any

function LoadDialog.construct(self: any, title: string?)
	BaseDialog.construct(self, title or "@loadgame")
	self.slotsTable = nil
	self.searchString = nil
	self.hiddenModes = nil
	self.searchField = nil
	self.slotsPane = nil
	self:setup()

	self:shown(function()
		self.searchString = ""
		self:setup()
	end)
	self:onResize(function()
		self:setup()
	end)

	self:addCloseButton()
	self:addSetup()
end

function LoadDialog.new(title: string?): LoadDialog
	local self = setmetatable({}, LoadDialog)
	LoadDialog.construct(self, title)
	return self
end

function LoadDialog.setup(self: LoadDialog)
	self.cont:clear()

	self.slotsTable = Table.new()
	self.hiddenModes = Seq.new()
	self.slotsPane = ScrollPane.new(self.slotsTable)

	self:rebuild()

	local search = Table.new()
	search:image(Icon.zoom)
	self.searchField = search
		:field("", function(t: string)
			self.searchString = if #t > 0 then JavaString.toLowerCase(t) else nil
			self:rebuild()
		end)
		:maxTextLength(50)
		:growX()
		:get()
	self.searchField:setMessageText("@save.search")
	for _, mode in Gamemode.all do
		local icon = Vars.ui:getIcon("mode" .. Strings.capitalize(mode.name))
		local sandbox = mode == Gamemode.sandbox
		if Core.atlas:isFound(icon:getRegion()) or sandbox then
			search
				:button(if sandbox then Icon.terrain else icon, Styles.emptyTogglei, function()
					if not self.hiddenModes:addUnique(mode) then
						self.hiddenModes:remove(mode)
					end
					self:rebuild()
				end)
				:size(60)
				:padLeft(-12)
				:checkedBoolf(function(): boolean
					return not self.hiddenModes:contains(mode)
				end)
				:tooltip("@mode." .. mode.name .. ".name")
		end
	end

	self.slotsPane:setFadeScrollBars(false)
	self.slotsPane:setScrollingDisabled(true, false)

	self.cont:add(search):growX()
	self.cont:row()
	self.cont:add(self.slotsPane):growY()
end

-- The buttons beside a save's name.
local function actions(self: any, t: any, slot: any)
	local ui = Vars.ui
	t:right()
	t:defaults():size(40)

	t:button(Icon.save, Styles.emptyTogglei, function()
		slot:setAutosave(not slot:isAutosave())
	end)
		:checked(slot:isAutosave())
		:right()

	t:button(Icon.trash, Styles.emptyi, function()
		ui:showConfirm("@confirm", "@save.delete.confirm", function()
			slot:delete()
			self:rebuild()
		end)
	end):right()

	t:button(Icon.pencil, Styles.emptyi, function()
		ui:showTextInput("@save.rename", "@save.rename.text", slot:getName(), function(text: string)
			slot:setName(text)
			self:rebuild()
		end)
	end):right()

	t:button(Icon.export, Styles.emptyi, function()
		if slot:hasExternalAssets() and not slot:isBeingPlayed() then
			ui:showInfo("@save.export.needsload")
		else
			FileChooser.export(slot:getName(), Vars.saveExtension, function(file: any)
				slot:exportFile(file)
			end)
		end
	end):right()
end

-- What there is to know about a save.
local function facts(meta: any, slot: any)
	local color = "[lightgray]"
	meta:left():top()
	meta:defaults():padBottom(-2):left():width(280)
	meta:row()
	local map = slot:getMap()
	meta:labelWrapString(
		Core.bundle:format("save.map", { color .. (if map == nil then Core.bundle:get("unknown") else map:name()) })
	)
	meta:row()
	local wave = Core.bundle:format("save.wave", { `{color}{slot:getWave()}` })
	meta:labelWrapString(`{slot:mode():toString()} /{color} {wave}`)
	meta:row()
	meta:labelWrap(function(): string
		return Core.bundle:format(
			"save.autosave",
			{ color .. Core.bundle:get(if slot:isAutosave() then "on" else "off") }
		)
	end)
	meta:row()
	meta:labelWrap(function(): string
		return Core.bundle:format("save.playtime", { color .. slot:getPlayTime() })
	end)
	meta:row()
	meta:labelWrapString(color .. slot:getDate())
	meta:row()
end

function LoadDialog.rebuild(self: LoadDialog)
	local slots = self.slotsTable
	slots:clear()
	slots:marginRight(24):marginLeft(20)

	Time.runTask(2, function()
		Core.scene:setScrollFocus(self.slotsPane)
	end)

	local array = Vars.control.saves:getSaveSlots()
	array:sort(function(slot: any, other: any): number
		local a, b = slot:getTimestamp(), other:getTimestamp()
		return if a < b then 1 elseif a > b then -1 else 0
	end)

	local cols = math.max(Num.toInt(Num.f32(Room.width() / Scl.scl(470))), 1)
	local i = 0
	local any = false

	for _, slot in array do
		if
			slot:isHidden()
			or (self.searchString ~= nil and string.find(
				JavaString.toLowerCase(Strings.stripColors(slot:getName())),
				self.searchString,
				1,
				true
			) == nil)
			or (not self.hiddenModes:isEmpty() and self.hiddenModes:contains(slot:mode()))
		then
			continue
		end

		any = true

		local button = TextButton.new("", Styles.grayt)
		button:getLabel():remove()
		button:clearChildren()

		button:defaults():left()

		button
			:tableCons(function(title: any)
				title:add("[accent]" .. slot:getName()):left():growX():width(230):wrap()

				title
					:tableCons(function(t: any)
						actions(self, t, slot)
					end)
					:padRight(-10)
					:growX()
			end)
			:growX()
			:colspan(2)
		button:row()

		local def = Core.atlas:find("nomap")

		button
			:left()
			:add(BorderImage.new(def, 4))
			:update(function(im: any)
				local draw = im:getDrawable()
				if draw:getRegion().texture:isDisposed() then
					draw:setRegion(def)
				end

				local text = slot:previewTexture()
				if draw:getRegion() == def and text ~= nil then
					draw:setRegion(TextureRegion.new(text))
				end
				im:setScaling(Scaling.fit)
			end)
			:left()
			:size(160)
			:padRight(6)

		button
			:tableCons(function(meta: any)
				facts(meta, slot)
			end)
			:left()
			:growX()
			:width(260)

		self:modifyButton(button, slot)
		slots:add(button):uniformX():fillX():pad(4):padRight(8):margin(10)

		i += 1
		if i % cols == 0 then
			slots:row()
		end
	end

	if not any then
		slots:add("@save.none")
	end
end

function LoadDialog.addSetup(self: LoadDialog)
	self.buttons
		:button("@save.import", Icon.add, function()
			FileChooser.open({ "msav" }):submitMulti(function(files: { any })
				local ui = Vars.ui
				for _, file in files do
					if SaveIO.isSaveValid(file) then
						local meta = SaveIO.getMeta(file)

						if meta.rules.sector ~= nil then
							ui:showErrorMessage("@save.nocampaign")
						else
							local ok, thrown = pcall(function()
								Vars.control.saves:importSave(file)
							end)
							if not ok then
								local e = Throwable.of(thrown)
								Log.errThrowable(e)
								ui:showException("@save.import.fail", e)
							end
						end
					else
						ui:showErrorMessage("@save.import.invalid")
					end
				end

				self:rebuild()
			end)
		end)
		:fillX()
		:margin(10)
end

-- What a save's map has none of here.
local function showMissing(missing: any)
	local d = BaseDialog.new("@save.assets.missing")
	d.cont:add("@save.assets.missing.info"):labelAlign(Align.center):expandX():wrap():colspan(2)
	d.cont:row()

	local col = Collapser.new(function(base: any)
		base:paneCons(function(t: any)
			t:margin(14)
			for _, asset in missing do
				t:add("[accent]" .. asset:getType().name .. ": [lightgray]" .. asset.path):left():row()
			end
		end)
	end, true)

	d.cont
		:button("@save.assets.missing.list", Styles.togglet, function()
			col:toggle()
		end)
		:size(180, 50)
		:checkedBoolf(function(): boolean
			return not col:isCollapsed()
		end)
		:fillX()
		:right()
	d.cont
		:button("@ok", function()
			d:hide()
		end)
		:size(110, 50)
		:fillX()
		:left()
	d.cont:row()
	d.cont:add(col):colspan(2):pad(2)

	d:show()
end

function LoadDialog.runLoadSave(self: LoadDialog, slot: any)
	slot:cautiousLoad(function()
		Vars.ui:loadAnd(function()
			self:hide()
			Vars.ui.paused:hide()
			local ok, e = pcall(function()
				Vars.net:reset()
				slot:load()
				Vars.state.rules.editor = false
				Vars.state.rules.sector = nil
				Vars.state:set(GameState.State.playing)

				local missing = Vars.state.data:getMissingAssets()
				if missing.size > 0 then
					showMissing(missing)
				end
			end)
			if not ok then
				if not SaveIO.isSaveException(e) then
					error(e, 0)
				end
				Log.errThrowable(Throwable.of(e))
				Vars.logic:reset()
				Vars.ui:showErrorMessage("@save.corrupted")
			end
		end)
	end)
end

function LoadDialog.modifyButton(self: LoadDialog, button: any, slot: any)
	button:clicked(function()
		if not button:childrenPressed() then
			self:runLoadSave(slot)
		end
	end)
end

function LoadDialog.show(self: LoadDialog, ...: any): any
	BaseDialog.show(self, ...)

	if select("#", ...) == 0 and Core.app:isDesktop() and self.searchField ~= nil then
		Core.scene:setKeyboardFocus(self.searchField)
	end

	return self
end

Class.define(LoadDialog, {
	name = "mindustry.ui.dialogs.LoadDialog",
	kind = "class",
	super = "mindustry.ui.dialogs.BaseDialog",
	opaque = true,
})

return table.freeze(LoadDialog) :: any
