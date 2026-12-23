--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/editor/WaveInfoDialog.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: none.

-- A map's waves: a card for each group of units that spawns, by any of three orders, and the graph of what they add up
-- to. What's edited is a copy of the rules' groups, which takes their place when the dialog hides.
--
-- The field table has the name of Table's method, so it's tableField. SpawnGroup's end is a Luau keyword.
local BaseDialog: any = require("../ui/dialogs/BaseDialog")
local Align = require("../arc/util/Align")
local Class = require("../java/Class")
local Color = require("../arc/graphics/Color")
local ContentParser = require("../mod/ContentParser") :: any
local Core = require("../arc/Core")
local Icon = require("../gen/Icon")
local JavaEnum = require("../java/JavaEnum")
local JsonIO = require("../io/JsonIO")
local KeyCode = require("../arc/input/KeyCode")
local Label = require("../arc/scene/ui/Label")
local Log = require("../arc/util/Log")
local MapObjectivesDialog = require("./MapObjectivesDialog")
local Mathf = require("../arc/math/Mathf")
local Num = require("../java/Num")
local Pal = require("../graphics/Pal")
local Point2 = require("../arc/math/geom/Point2")
local Scaling = require("../arc/util/Scaling")
local Seq = require("../arc/struct/Seq")
local SpawnGroup = require("../game/SpawnGroup")
local StatusEffects = require("../content/StatusEffects") :: any
local Strings = require("../arc/util/Strings")
local Structs = require("../arc/util/Structs")
local Styles = require("../ui/Styles")
local Table: any = require("../arc/scene/ui/layout/Table")
local Tex = require("../gen/Tex")
local TextField = require("../arc/scene/ui/TextField")
local TextureRegionDrawable = require("../arc/scene/style/TextureRegionDrawable")
local Touchable = require("../arc/scene/event/Touchable")
local Vars = require("../Vars") :: any
local WaveGraph = require("./WaveGraph")
local Waves = require("../game/Waves")

local f32, int32 = Num.f32, Num.int32
local never = SpawnGroup.never
local TextFieldFilter = TextField.TextFieldFilter

type Sort = JavaEnum.Value
local Sort = {
	begin = JavaEnum.value("begin", 0),
	health = JavaEnum.value("health", 1),
	type = JavaEnum.value("type", 2),
}
table.freeze(Sort)
local allSorts: { Sort } = JavaEnum.values(Sort)

-- What each order compares, first and then: Sort's sort and secondary.
local function begin(g: any): number
	return g.begin
end
local function typeId(g: any): number
	return g.type.id
end
local function health(g: any): number
	return g.type.health
end
local comparators: { [Sort]: (any, any) -> number } = {
	[Sort.begin] = Structs.comps(Structs.comparingFloat(begin), Structs.comparingFloat(typeId)),
	[Sort.health] = Structs.comps(Structs.comparingFloat(health), Structs.comparingFloat(begin)),
	[Sort.type] = Structs.comps(Structs.comparingFloat(typeId), Structs.comparingFloat(begin)),
}

local WaveInfoDialog: any = setmetatable({}, BaseDialog)
WaveInfoDialog.__index = WaveInfoDialog
WaveInfoDialog.__newindex = BaseDialog.__newindex

export type WaveInfoDialog = any

local setup, showUnits, showEffects, updateWaves

local function showMenu(self: any)
	local dialog = BaseDialog.new("@edit.menu")
	dialog:addCloseButton()
	dialog:setFillParent(false)
	dialog.cont:table(Tex.button, function(t: any)
		local style = Styles.cleart
		t:defaults():size(280, 64):pad(2)

		t:button("@copy.clipboard", Icon.copy, style, function()
			Vars.ui:showInfoFade("@waves.copied")
			Core.app:setClipboardText(Vars.maps:writeWaves(self.groups))
			dialog:hide()
		end)
			:disabledBoolf(function(_b)
				return self.groups == nil or self.groups:isEmpty()
			end)
			:marginLeft(12)
			:row()

		local copied = Core.app:getClipboardText()
		t:button("@load.clipboard", Icon.download, style, function()
			local ok, e = pcall(function()
				self.groups = Vars.maps:readWaves(Core.app:getClipboardText())
				self:buildGroups()
			end)
			if not ok then
				Log.errThrowable(ContentParser.caught(e))
				Vars.ui:showErrorMessage("@waves.invalid")
			end
			dialog:hide()
		end)
			:disabled(copied == nil or string.sub(copied, 1, 1) ~= "[")
			:marginLeft(12)
			:row()

		t:button("@clear", Icon.none, style, function()
			Vars.ui:showConfirm("@confirm", "@settings.clear.confirm", function()
				self.groups:clear()
				self:buildGroups()
				dialog:hide()
			end)
		end)
			:marginLeft(12)
			:row()

		t:button("@settings.reset", Icon.refresh, style, function()
			Vars.ui:showConfirm("@confirm", "@settings.clear.confirm", function()
				self.groups = JsonIO.copy(Vars.waves:get())
				self:buildGroups()
				dialog:hide()
			end)
		end):marginLeft(12)
	end)

	dialog:show()
end

function WaveInfoDialog.construct(self: any)
	BaseDialog.construct(self, "@waves.title")
	self.groups = Seq.new()
	-- Private.
	self.expandedGroup = nil
	self.tableField = nil
	self.search = -1
	self.filterType = nil
	self.sort = Sort.begin
	self.reverseSort = false
	self.checkedSpawns = false
	self.graph = WaveGraph.new()

	self:shown(function()
		self.checkedSpawns = false
		setup(self)
	end)
	self:hidden(function()
		Vars.state.rules.spawns = self.groups
	end)

	self:addCloseButton()

	self.buttons
		:button("@edit.menu", Icon.edit, function()
			showMenu(self)
		end)
		:size(250, 64)

	self.buttons
		:button((Core.bundle :: any):get("waves.random"), Icon.refresh, function()
			self.groups:clear()
			self.groups = Waves.generate(f32(1 / 10))
			self:buildGroups()
		end)
		:width(200)
end

function WaveInfoDialog.new(): WaveInfoDialog
	local self = setmetatable({}, WaveInfoDialog)
	WaveInfoDialog.construct(self)
	return self
end

local function showSort(self: any)
	local dialog = BaseDialog.new("@waves.sort")
	dialog:setFillParent(false)
	dialog.cont
		:table(Tex.button, function(f: any)
			for _, s in allSorts do
				f:button(`@waves.sort.{s.name}`, Styles.flatTogglet, function()
					self.sort = s
					dialog:hide()
					self:buildGroups()
				end)
					:size(150, 60)
					:checked(s == self.sort)
			end
		end)
		:row()
	dialog.cont
		:check("@waves.sort.reverse", function(b)
			self.reverseSort = b
			self:buildGroups()
		end)
		:padTop(4)
		:checked(self.reverseSort)
		:padBottom(8)
	dialog:addCloseButton()
	dialog:show()
end

function setup(self: any)
	self.groups = JsonIO.copy(if Vars.state.rules.spawns:isEmpty() then Vars.waves:get() else Vars.state.rules.spawns)
	if self.groups == nil then
		self.groups = Seq.new()
	end

	self.cont:clear()
	local left = Table.new(Tex.clear, function(main: any)
		main:tableCons(function(s: any)
			s:image(Icon.zoom):padRight(8)
			s:fieldFilter(
				if self.search < 0 then "" else tostring(int32(self.search + 1)),
				TextFieldFilter.digitsOnly,
				function(text)
					self.search = if self.groups:any() then int32(Strings.parseInt(text, 0) - 1) else -1
					self:buildGroups()
				end
			)
				:growX()
				:maxTextLength(8)
				:get()
				:setMessageText("@waves.search")
			s:button(Icon.units, Styles.emptyi, function()
				showUnits(self, function(type_)
					self.filterType = type_
				end, true)
			end)
				:size(46)
				:tooltip("@waves.filter")
				:update(function(b)
					b:getStyle().imageUp = if self.filterType ~= nil
						then TextureRegionDrawable.new(self.filterType.uiIcon)
						else Icon.filter
				end)
		end)
			:growX()
			:pad(6)
			:row()

		main:paneCons(function(t: any)
			self.tableField = t
		end)
			:grow()
			:padRight(8)
			:scrollX(false)
			:row()

		main:tableCons(function(t: any)
			t:button("@add", function()
				showUnits(self, function(type_)
					self.expandedGroup = SpawnGroup.new(type_)
					self.groups:add(self.expandedGroup)
				end, false)
				self:buildGroups()
			end)
				:growX()
				:height(70)

			t:button(Icon.filter, function()
				showSort(self)
			end)
				:size(64, 70)
				:padLeft(6)
		end):growX()
	end)
	local none: any = Label.new("@waves.none")
	none:visible(function()
		return self.groups:isEmpty()
	end)
	none.touchableField = Touchable.disabled
	none:setWrap(true)
	none:setAlignment(Align.center, Align.center)
	self.cont:stack({ left, none }):width(390):growY()

	self.graph = WaveGraph.new()
	self.cont:add(self.graph):grow()

	self:buildGroups()
end

-- A field of a whole number that isn't negative, or what set(number) says no to.
local function numberField(self: any, t: any, value: number, set: (number) -> boolean?): any
	return t:fieldFilter(tostring(value), TextFieldFilter.digitsOnly, function(text)
		if Strings.canParsePositiveInt(text) and set(Strings.parseInt(text)) ~= false then
			updateWaves(self)
		end
	end)
end

local function showSpawns(self: any, group: any)
	if not self.checkedSpawns then
		-- recalculate waves when changed
		Vars.spawner:reset()
		self.checkedSpawns = true
	end

	local dialog = BaseDialog.new("@waves.spawn.select")
	dialog.cont
		:paneCons(function(p: any)
			p:background(Tex.button):margin(10)
			local i = 0
			local cols = 4
			local max = 20

			local spawns = Vars.spawner:getSpawns()
			if spawns.size >= max then
				p:add((Core.bundle :: any):format("waves.spawn.first", { max })):colspan(cols):padBottom(4):row()
			end

			for _, spawn_ in spawns do
				p:button(`{spawn_.x}, {spawn_.y}`, Styles.flatTogglet, function()
					group.spawn = Point2.pack(spawn_.x, spawn_.y)
					dialog:hide()
				end)
					:size(110, 45)
					:checked(spawn_:pos() == group.spawn)

				i += 1
				if i % cols == 0 then
					p:row()
				end

				-- only display first 20 spawns, you don't need to see more.
				if i >= 20 then
					break
				end
			end

			if spawns:isEmpty() then
				p:add("@waves.spawn.none")
			else
				p:button("@waves.spawn.all", Styles.flatTogglet, function()
					group.spawn = -1
					dialog:hide()
				end)
					:size(110, 45)
					:checked(-1 == group.spawn)
			end
		end)
		:grow()
	dialog:setFillParent(false)
	dialog:addCloseButton()
	dialog:show()
end

-- What an expanded group's card has under its button.
local function buildExpanded(self: any, t: any, group: any)
	t:tableCons(function(spawns: any)
		numberField(self, spawns, int32(group.begin + 1), function(value)
			group.begin = value - 1
			return nil
		end):width(100)
		spawns:add("@waves.to"):padLeft(4):padRight(4)
		spawns
			:fieldFilter(
				if group["end"] == never then "" else tostring(int32(group["end"] + 1)),
				TextFieldFilter.digitsOnly,
				function(text)
					if Strings.canParsePositiveInt(text) then
						group["end"] = Strings.parseInt(text) - 1
						updateWaves(self)
					elseif text == "" then
						group["end"] = never
						updateWaves(self)
					end
				end
			)
			:width(100)
			:get()
			:setMessageText("∞")
	end):row()

	t:tableCons(function(p: any)
		p:add("@waves.every"):padRight(4)
		numberField(self, p, group.spacing, function(value)
			if value > 0 then
				group.spacing = value
				return true
			end
			return false
		end):width(100)
		p:add("@waves.waves"):padLeft(4)
	end):row()

	t:tableCons(function(a: any)
		numberField(self, a, group.unitAmount, function(value)
			group.unitAmount = value
			return nil
		end):width(80)

		a:add(" + ")
		a:fieldFilter(
			Strings.fixed(Num.max(if Mathf.zero(group.unitScaling) then 0 else f32(1 / group.unitScaling), 0), 2),
			TextFieldFilter.floatsOnly,
			function(text)
				if Strings.canParsePositiveFloat(text) then
					group.unitScaling = f32(1 / Strings.parseFloat(text))
					updateWaves(self)
				end
			end
		):width(80)
		a:add("@waves.perspawn"):padLeft(4)
	end):row()

	t:tableCons(function(a: any)
		numberField(self, a, group.max, function(value)
			group.max = value
			return nil
		end):width(80)

		a:add("@waves.max"):padLeft(5)
	end):row()

	t:tableCons(function(a: any)
		numberField(self, a, Num.toInt(group.shields), function(value)
			group.shields = f32(value)
			return nil
		end):width(80)

		a:add(" + ")
		numberField(self, a, Num.toInt(group.shieldScaling), function(value)
			group.shieldScaling = f32(value)
			return nil
		end):width(80)
		a:add("@waves.shields"):padLeft(4)
	end):row()

	t:check("@waves.guardian", function(b)
		group.effect = if b then StatusEffects.boss else nil
		self:buildGroups()
	end)
		:padTop(4)
		:update(function(b)
			b:setChecked(group.effect == StatusEffects.boss)
		end)
		:padBottom(8)
		:row()

	t:tableCons(function(a: any)
		a:add("@waves.team"):padRight(8)

		a:buttonCons(
			function(b)
				b:image(Tex.whiteui):size(Vars.iconSmall):update(function(i)
					i:setColor(if group.team == nil then Color.clear else group.team.color)
				end)
			end,
			Styles.squarei,
			function()
				MapObjectivesDialog.showTeamSelect(true, function(team)
					group.team = team
				end)
			end
		):size(38)
	end)
		:padTop(0)
		:row()

	t:tableCons(function(a: any)
		a:add("@waves.spawn"):padRight(8)

		a:button("", function()
			showSpawns(self, group)
		end)
			:width(160)
			:height(36)
			:get()
			:getLabel()
			:setTextProv(function()
				return if group.spawn == -1
					then "@waves.spawn.all"
					else `{Point2.x(group.spawn)}, {Point2.y(group.spawn)}`
			end)
	end)
		:padBottom(8)
		:row()
end

local function insertCopy(self: any, group: any)
	local index = self.groups:indexOf(group) + 1
	self.expandedGroup = group:copy()
	self.groups:insert(index, self.expandedGroup)
	self:buildGroups()
end

local function buildCard(self: any, t: any, group: any)
	t:margin(0):defaults():pad(3):padLeft(5):growX():left()
	t:buttonCons(function(b)
		b:left()
		b:image(group.type.uiIcon):size(32):padRight(3):scaling(Scaling.fit)
		b:add(group.type.localizedName):ellipsis(true):width(110):left():color(Pal.accent)

		b:add():growX()

		b:label(function()
			return tostring(int32(group.begin + 1))
		end)
			:color(Color.lightGray)
			:minWidth(45)
			:labelAlign(Align.left)
			:left()

		b:button(Icon.copySmall, Styles.emptyi, function()
			insertCopy(self, group)
		end)
			:pad(-6)
			:size(46)
			:tooltip("@editor.copy")

		b:button(
			if group.effect ~= nil then TextureRegionDrawable.new(group.effect.uiIcon) else Icon.logicSmall,
			Styles.emptyi,
			function()
				showEffects(self, group)
			end
		)
			:pad(-6)
			:size(46)
			:scaling(Scaling.fit)
			:tooltip(if group.effect ~= nil then group.effect.localizedName else "@none")

		b:button(Icon.unitsSmall, Styles.emptyi, function()
			showUnits(self, function(type_)
				group.type = type_
			end, false)
		end)
			:pad(-6)
			:size(46)
			:tooltip("@stat.unittype")
		b:button(Icon.cancel, Styles.emptyi, function()
			self.groups:remove(group)
			if self.expandedGroup == group then
				self.expandedGroup = nil
			end
			self.tableField:getCell(t):pad(0)
			t:remove()
			self:buildGroups()
		end)
			:pad(-6)
			:size(46)
			:padRight(-12)
			:tooltip("@waves.remove")
		b:clicked(KeyCode.mouseMiddle, function()
			insertCopy(self, group)
		end)
	end, function()
		self.expandedGroup = if self.expandedGroup == group then nil else group
		self:buildGroups()
	end)
		:height(46)
		:pad(-6)
		:padBottom(0)
		:row()

	if self.expandedGroup == group then
		buildExpanded(self, t, group)
	end
end

function WaveInfoDialog.buildGroups(self: any)
	local cards = self.tableField
	cards:clear()
	cards:top()
	cards:margin(10)

	local groups = self.groups
	if groups ~= nil then
		groups:sort(comparators[self.sort])
		if self.reverseSort then
			groups:reverse()
		end

		for _, group in groups do
			if group.effect == StatusEffects.none then
				group.effect = nil
			end
			if
				(self.search >= 0 and group:getSpawned(self.search) <= 0)
				or (self.filterType ~= nil and group.type ~= self.filterType)
			then
				continue
			end

			cards
				:table(Tex.button, function(t: any)
					buildCard(self, t, group)
				end)
				:width(340)
				:pad(8)

			cards:row()
		end

		if cards:getChildren():isEmpty() and groups:any() then
			cards:add("@none.found")
		end
	else
		cards:add("@editor.default")
	end

	updateWaves(self)
end

-- A choice: an icon and a name.
local function choice(p: any, icon: any, name: string, chosen: () -> ())
	p:buttonCons(function(t)
		t:left()
		t:image(icon):size(8 * 4):scaling(Scaling.fit):padRight(2)
		t:add(name)
	end, chosen):margin(12)
end

function showUnits(self: any, cons: (any) -> (), reset: boolean)
	local dialog = BaseDialog.new(if reset then "@waves.filter" else "")
	local function choose(type_: any)
		return function()
			cons(type_)
			dialog:hide()
			self:buildGroups()
		end
	end
	dialog.cont
		:paneCons(function(p: any)
			p:defaults():pad(2):fillX()
			if reset then
				choice(p, Icon.none, "@settings.resetKey", choose(nil))
			end
			local i = if reset then 1 else 0
			for _, type_ in Vars.content:units() do
				if type_:isHidden() then
					continue
				end
				choice(p, type_.uiIcon, type_.localizedName, choose(type_))
				i += 1
				if i % 3 == 0 then
					p:row()
				end
			end
		end)
		:growX()
		:scrollX(false)
	dialog:addCloseButton()
	dialog:show()
end

function showEffects(self: any, group: any)
	local dialog = BaseDialog.new("")
	local function choose(effect: any)
		return function()
			group.effect = effect
			dialog:hide()
			self:buildGroups()
		end
	end
	dialog.cont
		:paneCons(function(p: any)
			p:defaults():pad(2):fillX()
			choice(p, Icon.none, "@settings.resetKey", choose(nil))
			local i = 1
			for _, effect in Vars.content:statusEffects() do
				if effect:isHidden() or effect.reactive then
					continue
				end
				choice(p, effect.uiIcon, effect.localizedName, choose(effect))
				i += 1
				if i % 3 == 0 then
					p:row()
				end
			end
		end)
		:growX()
		:scrollX(false)
	dialog:addCloseButton()
	dialog:show()
end

function updateWaves(self: any)
	self.graph.groups = self.groups
	self.graph:rebuild()
end

Class.define(WaveInfoDialog, {
	name = "mindustry.editor.WaveInfoDialog",
	kind = "class",
	super = "mindustry.ui.dialogs.BaseDialog",
	opaque = true,
})

return table.freeze(WaveInfoDialog) :: any
