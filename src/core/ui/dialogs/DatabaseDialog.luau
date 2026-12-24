--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/ui/dialogs/DatabaseDialog.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: an icon's tooltip is made when it is first shown, only the icons in view are acted and drawn, and most are made in the frames after it opens.

-- The core database: every content the player has found, by category and tag, of one planet or all, with a search.
local BaseDialog = require("./BaseDialog")
local Class = require("../../java/Class")
local ClickListener = require("../../arc/scene/event/ClickListener")
local Color = require("../../arc/graphics/Color")
local Core = require("../../arc/Core")
local Element = require("../../arc/scene/Element")
local Fonts = require("../Fonts")
local HandCursorListener = require("../../arc/scene/event/HandCursorListener")
local Icon = require("../../gen/Icon")
local Image = require("../../arc/scene/ui/Image")
local JavaString = require("../../java/JavaString")
local KeyCode = require("../../arc/input/KeyCode")
local Mathf = require("../../arc/math/Mathf")
local Num = require("../../java/Num")
local Obj = require("../../java/Obj")
local ObjectSet = require("../../arc/struct/ObjectSet")
local OrderedMap = require("../../arc/struct/OrderedMap")
local Pal = require("../../graphics/Pal")
local Planet = require("../../type/Planet")
local Planets = require("../../content/Planets") :: any
local Rect = require("../../arc/math/geom/Rect")
local Scaling = require("../../arc/util/Scaling")
local Scl = require("../../arc/scene/ui/layout/Scl")
local Seq = require("../../arc/struct/Seq")
local Stack = require("../../arc/scene/ui/layout/Stack")
local Structs = require("../../arc/util/Structs")
local Styles = require("../Styles")
local Table = require("../../arc/scene/ui/layout/Table")
local Tex = require("../../gen/Tex")
local TextureRegionDrawable = require("../../arc/scene/style/TextureRegionDrawable")
local Time = require("../../arc/util/Time")
local Tmp = require("../../arc/util/Tmp")
local Tooltip = require("../../arc/scene/ui/Tooltip")
local Touchable = require("../../arc/scene/event/Touchable")
local UnlockableContent = require("../../ctype/UnlockableContent")
local Vars = require("../../Vars")
local Vec2 = require("../../arc/math/geom/Vec2")

local f32 = Num.f32

-- The port's: how many icons are made in a frame as it opens. A few of its lists have more, and are made in one.
local AT_ONCE = 48

-- The port's: where a host shows the scene in panes (src/view/Panes), a list of icons acts and draws only those that all, which it is
-- in, has in view: there are hundreds. at: where all is drawn. Those that don't act would only go back to the color that they have.
local function onlySeen(list: any, all: any, at: any)
	local area = Rect.new()
	function list.draw(own: any)
		local seen = all.cullingArea
		if seen ~= nil and Core.scene.panes ~= nil then
			own.cullingArea = area:set(f32(seen.x + at.x - own.x), f32(seen.y + at.y - own.y), seen.width, seen.height)
		else
			own.cullingArea = nil
		end
		Table.draw(own)
	end
	function list.act(own: any, delta: number)
		local seen = all.cullingArea
		if seen == nil or Core.scene.panes == nil then
			Table.act(own, delta)
			return
		end
		Element.act(own, delta)
		local bottom = seen.y
		local group = own
		while group ~= nil and group ~= all do
			bottom -= group.y
			group = group.parent
		end
		local top = bottom + seen.height
		local children = own.children
		local items = children:begin()
		for i = 1, children.size do
			local child = items[i]
			if child.y <= top and child.y + child.height >= bottom then
				child:act(delta)
			end
		end
		children:end_()
	end
end

-- How many icons a list has in a row.
local function columns(): number
	return Num.toInt(Mathf.clamp(f32(f32(Core.graphics:getWidth() - Scl.scl(30)) / Scl.scl(32 + 12)), 1, 22))
end

local DatabaseDialog: any = setmetatable({}, BaseDialog)
DatabaseDialog.__index = DatabaseDialog
DatabaseDialog.__newindex = (BaseDialog :: any).__newindex

export type DatabaseDialog = any

function DatabaseDialog.construct(self: any)
	-- The contents of each category, by tag.
	self.sortedContents = OrderedMap.new()
	self.tmpCategory = OrderedMap.new()
	self.all = Table.new()
	self.allTabs = nil
	-- The port's: what fill() has to do yet, the next one last.
	self.unmade = {}
	--sun means "all content"
	self.tab = Planets.sun

	BaseDialog.construct(self, "@database")

	self.shouldPause = true
	self:addCloseButton()
	self:shown(function()
		self:checkTabList()
		self:sortContents()
		local state = Vars.state
		if state:isCampaign() and self.allTabs:contains(state:getPlanet()) then
			self.tab = state:getPlanet()
		elseif state:isGame() and state.rules.planet ~= nil and self.allTabs:contains(state.rules.planet) then
			self.tab = state.rules.planet
		end

		self:rebuild(Core.scene.panes ~= nil and self.paneField:getScrollY() == 0)
	end)
	self:onResize(function()
		self:rebuild()
	end)

	local all, at = self.all, Vec2.new()
	self.allAt = at
	function all.draw(own: any)
		at:set(own.x, own.y)
		Table.draw(own)
	end
	function all.act(own: any, delta: number)
		self:fill()
		Table.act(own, delta)
	end

	self.all:margin(20):marginTop(0):marginRight(30)

	self.cont:top()
	self.cont
		:tableCons(function(s: any)
			s:image(Icon.zoom):padRight(8)
			self.search = s:field(nil, function(_text: string)
				self:rebuild()
			end)
				:growX()
				:get()
			self.search:setMessageText("@players.search")
		end)
		:fillX()
		:padBottom(4)
		:row()

	self.paneField = self.cont:pane(self.all):scrollX(false):get()
end

function DatabaseDialog.new(): DatabaseDialog
	local self = setmetatable({}, DatabaseDialog)
	DatabaseDialog.construct(self)
	return self
end

function DatabaseDialog.checkTabList(self: DatabaseDialog)
	if self.allTabs == nil then
		local all = ObjectSet.new()
		for _, contents in Vars.content:getContentMap() do
			for _, content in contents do
				if Obj.instanceOf(content, UnlockableContent) then
					all:addAll(content.databaseTabs)
				end
			end
		end
		self.allTabs = all:toSeq():sort()
		self.allTabs:insert(0, Planets.sun)
	end
end

function DatabaseDialog.sortContents(self: DatabaseDialog)
	local sortedContents = self.sortedContents
	sortedContents:clear()
	for _, contents in Vars.content:getContentMap() do
		for _, u in contents do
			if Obj.instanceOf(u, UnlockableContent) then
				--some mods don't initialize these properly
				local cat = if u.databaseCategory == nil then u:getContentType().name else u.databaseCategory
				local tag = if u.databaseTag == nil then "default" else u.databaseTag

				local categoryContents = sortedContents:get(cat) or OrderedMap.new()
				local taggedContents = categoryContents:get(tag) or Seq.new()
				taggedContents:add(u)
				categoryContents:put(tag, taggedContents)
				sortedContents:put(cat, categoryContents)
			end
		end
	end
end

-- What is over an image in a game: that it's patched, and that it's banned.
local function marks(unlock: any): any
	local stack: any = Stack.new()
	if Vars.state:isGame() then
		if Vars.state.data:isPatched(unlock) then
			local patched: any = Table.new()
			patched:right():bottom().touchableField = Touchable.disabled
			patched:image(Icon.fileSmall):size(12):color(Tmp.c1:set(Color.white):aFloat(0.5))
			stack:add(patched)
		end
		if unlock:isBanned() then
			local banned = Image.new(Icon.cancel, Tmp.c1:set(Color.scarlet):aFloat(f32(0.6)))
			banned.touchableField = Touchable.disabled
			stack:add(banned)
		end
	end
	return stack
end

function DatabaseDialog.addContents(self: DatabaseDialog, list: any, array: any)
	list:left()
	onlySeen(list, self.all, self.allAt)

	local cols = columns()
	local count = 0

	for _, unlock in array do
		local image: any = if self:isUnlocked(unlock)
			then Image.new(
				TextureRegionDrawable.new(unlock.uiIcon),
				if Vars.mobile then Color.white else Color.lightGray
			)
				:setScaling(Scaling.fit)
			else Image.new(Icon.lock, Pal.gray)

		--banned cross and patched icon
		list:stack({ image, marks(unlock) }):size(Vars.iconMed):pad(3)

		local listener = ClickListener.new()
		image:addListener(listener)
		if not Vars.mobile and self:isUnlocked(unlock) then
			image:addListener(HandCursorListener.new())
			image:update(function()
				image.color:lerp(
					if not listener:isOver() then Color.lightGray else Color.white,
					Mathf.clamp(f32(f32(0.4) * Time.delta))
				)
			end)
		end

		if self:isUnlocked(unlock) then
			image:clicked(function()
				if Core.input:keyDown(KeyCode.shiftLeft) and Fonts.getUnicode(unlock.name) ~= 0 then
					Core.app:setClipboardText(utf8.char(Fonts.getUnicode(unlock.name)))
					Vars.ui:showInfoFade("@copied")
				else
					Vars.ui.content:show(unlock)
				end
			end)
			image:addListener(Tooltip.later(function(t: any)
				t:background(Tex.button)
					:add(
						unlock.localizedName
							.. (if Core.settings:getBool("console") then `\n[gray]{unlock.name}` else "")
					)
			end))
		end

		count += 1
		if count % cols == 0 then
			list:row()
		end
	end

	for _ = 0, cols - count - 1 do
		local image: any = Image.new()
		image:setColor(Color.clear)
		list:add(image):size(Vars.iconMed):pad(3)
	end
end

-- slowly: the port's, whether the icons are made in the frames to come. Their place is there at once.
function DatabaseDialog.rebuild(self: DatabaseDialog, slowly: boolean?)
	self:checkTabList()
	table.clear(self.unmade)

	local all, sortedContents, tmpCategory = self.all, self.sortedContents, self.tmpCategory
	all:clear()
	local text = JavaString.toLowerCase(self.search:getText())

	all:tableCons(function(t: any)
		local i = 0
		for _, content in self.allTabs do
			local isPlanet = Planet.instanceOf(content)
			t:button(
				if content == Planets.sun
					then Icon.eyeSmall
					elseif isPlanet then Icon.icons:get(content.icon, Icon.commandRally)
					else TextureRegionDrawable.new(content.uiIcon),
				Styles.clearNoneTogglei,
				Vars.iconMed,
				function()
					self.tab = content
					self:rebuild()
				end
			)
				:size(50)
				:checkedBoolf(function(_b: any): boolean
					return self.tab == content
				end)
				:tooltip(if content == Planets.sun then "@all" else content.localizedName)
				:with(function(but: any)
					but:getStyle().imageUpColor = if isPlanet then content.iconColor else Color.white:cpy()
				end)

			i += 1
			if i % 10 == 0 then
				t:row()
			end
		end
	end):row()

	local hasResult = false

	for i = 0, sortedContents.size - 1 do
		local categoryName = sortedContents:orderedKeys():get(i)
		local categoryContents = sortedContents:get(categoryName)

		tmpCategory:clear()

		local categoryHasResult = false

		for j = 0, categoryContents.size - 1 do
			local tagName = categoryContents:orderedKeys():get(j)
			local array = categoryContents:get(tagName):select(function(u: any): boolean
				return not u:isHidden()
					and not u.hideDatabase
					and (self.tab == Planets.sun or u.allDatabaseTabs or u.databaseTabs:contains(self.tab))
					and (text == "" or string.find(JavaString.toLowerCase(u.localizedName), text, 1, true) ~= nil)
			end)
			if array:isEmpty() then
				continue
			end

			hasResult = true
			categoryHasResult = true

			--sorting only makes sense when in-game; otherwise, banned blocks can't exist
			if Vars.state:isGame() then
				array:sort(Structs.comps(
					Structs.comparingBool(function(u: any): boolean
						return u:isBanned()
					end),
					Structs.comparingInt(function(u: any): number
						return u.id
					end)
				))
			end

			tmpCategory:put(tagName, array)
		end

		if tmpCategory:isEmpty() or not categoryHasResult then
			continue
		end

		all:add("@database-category." .. categoryName):growX():left():color(Pal.accent)
		all:row()
		all:image():pad(5):padLeft(0):padRight(0):height(3):color(Pal.accent):growX()
		all:row()

		all:tableCons(function(sub: any)
			for j = 0, tmpCategory.size - 1 do
				local tagName = tmpCategory:orderedKeys():get(j)
				local array = tmpCategory:get(tagName)
				if array == nil or array:isEmpty() then
					continue
				end

				if tagName ~= "default" then
					sub:tableCons(function(tag: any)
						tag:add("@database-tag." .. tagName):left():color(Pal.gray)
						tag:image():growX():pad(5):height(3):color(Pal.gray)
					end)
						:pad(4, 8, 4, 8)
						:growX()
					sub:row()
				end

				local cell = sub:tableCons(function(list: any)
					if slowly then
						table.insert(self.unmade, 1, { list = list, array = array })
					else
						self:addContents(list, array)
					end
				end)
				if slowly then
					local cols, each = columns(), Vars.iconMed + 3 * 2
					cell:minWidth(cols * each):minHeight(math.ceil(array.size / cols) * each)
				end
				sub:row()
			end
		end)
			:growX()
			:left()
			:padBottom(10)

		all:row()
	end

	if not hasResult then
		all:add("@none.found")
	end
end

-- The port's: makes the next icons of those that rebuild left.
function DatabaseDialog.fill(self: DatabaseDialog)
	local unmade, made = self.unmade, 0
	while #unmade > 0 and made < AT_ONCE do
		local one = table.remove(unmade) :: any
		self:addContents(one.list, one.array)
		made += one.array.size
	end
end

-- Java's unlocked(content).
function DatabaseDialog.isUnlocked(_self: DatabaseDialog, content: any): boolean
	return (not Vars.state:isCampaign() and not Vars.state:isMenu()) or content:isUnlocked()
end

Class.define(DatabaseDialog, {
	name = "mindustry.ui.dialogs.DatabaseDialog",
	kind = "class",
	super = "mindustry.ui.dialogs.BaseDialog",
	opaque = true,
})

return table.freeze(DatabaseDialog) :: any
