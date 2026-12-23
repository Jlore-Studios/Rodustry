--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/editor/BannedContentDialog.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: none.

-- Asks which blocks or units to ban: those banned on one side, the rest on the other.
--
-- The translation: show(ObjectSet) is showSet, since Dialog's show takes a Scene.
local Align = require("../arc/util/Align")
local BaseDialog: any = require("../ui/dialogs/BaseDialog")
local Category = require("../type/Category")
local Class = require("../java/Class")
local Color = require("../arc/graphics/Color")
local ContentType = require("../ctype/ContentType")
local Core = require("../arc/Core")
local Icon = require("../gen/Icon")
local ImageButton = require("../arc/scene/ui/ImageButton")
local JavaString = require("../java/JavaString")
local Num = require("../java/Num")
local Pal = require("../graphics/Pal")
local Scl = require("../arc/scene/ui/layout/Scl")
local Styles = require("../ui/Styles")
local Table = require("../arc/scene/ui/layout/Table")
local Tex = require("../gen/Tex")
local TextureRegionDrawable = require("../arc/scene/style/TextureRegionDrawable")
local Vars = require("../Vars")

local f32 = Num.f32

local BannedContentDialog: any = setmetatable({}, BaseDialog)
BannedContentDialog.__index = BannedContentDialog
BannedContentDialog.__newindex = BaseDialog.__newindex

export type BannedContentDialog = any

-- type: a ContentType. pred: which of its content can be banned.
function BannedContentDialog.construct(self: any, title: string, type: any, pred: (any) -> boolean)
	BaseDialog.construct(self, title)
	self.type = type
	self.pred = pred
	self.contentSearch = ""
	self.contentSet = nil
	self.selectedCategory = nil
	self.filteredContent = nil

	self.selectedTable = Table.new()
	self.deselectedTable = Table.new()

	self:addCloseButton()

	local function build()
		self:build()
	end
	self:shown(build)
	self:resized(build)
end

function BannedContentDialog.new(title: string, type: any, pred: (any) -> boolean): BannedContentDialog
	local self = setmetatable({}, BannedContentDialog)
	BannedContentDialog.construct(self, title, type, pred)
	return self
end

function BannedContentDialog.showSet(self: BannedContentDialog, contentSet: any)
	self.contentSet = contentSet
	self:show()
end

-- Drops the content whose name doesn't have what's searched for.
local function search(self: any)
	if self.contentSearch ~= "" then
		self.filteredContent:removeAll(function(content): boolean
			local name = JavaString.toLowerCase(content.localizedName)
			return string.find(name, JavaString.toLowerCase(self.contentSearch), 1, true) == nil
		end)
	end
end

function BannedContentDialog.build(self: BannedContentDialog)
	local cont = self.cont
	cont:clear()

	local isBlock = self.type == ContentType.block
	local red = Color.valueOf("f25555")

	local cell = cont:tableCons(function(t)
		t:tableCons(function(s)
			s:label(function(): string
				return "@search"
			end):padRight(10)
			local field = s:field(self.contentSearch, function(value)
				self.contentSearch = JavaString.toLowerCase((string.gsub(JavaString.trim(value), " +", " ")))
				self:rebuildTables()
			end):get()
			s:button(Icon.cancel, Styles.emptyi, function()
				self.contentSearch = ""
				field:setText("")
				self:rebuildTables()
			end)
				:padLeft(10)
				:size(35)
		end)
		if isBlock then
			t:row()
			t:tableCons(function(c)
				c:marginTop(8)
				c:defaults():marginRight(4)
				for _, category in Category.all do
					c:button(Vars.ui:getIcon(category.name), Styles.squareTogglei, function()
						if self.selectedCategory == category then
							self.selectedCategory = nil
						else
							self.selectedCategory = category
						end
						self:rebuildTables()
					end)
						:size(45)
						:update(function(i)
							i:setChecked(self.selectedCategory == category)
						end)
						:padLeft(4)
				end
				c:add(""):padRight(4)
			end):center()
		end
	end)
	cont:row()
	if not Core.graphics:isPortrait() then
		cell:colspan(2)
	end

	self.filteredContent = Vars.content:getBy(self.type):select(self.pred)
	search(self)

	cont:tableCons(function(root)
		root:add(if isBlock then "@bannedblocks" else "@bannedunits"):color(red):padBottom(-1):top():row()

		root:image():color(red):height(3):padBottom(5):fillX():expandX():top():row()
		root:paneCons(function(table2)
			self.selectedTable = table2
		end)
			:fill()
			:expand()
			:row()
		root:button("@addall", Icon.add, function()
			self.contentSet:addAll(self.filteredContent)
			self:rebuildTables()
		end)
			:disabledBoolf(function(_button): boolean
				return self.contentSet:toSeq():containsAll(self.filteredContent)
			end)
			:padTop(10)
			:bottom()
			:fillX()
	end)
		:fill()
		:expandY()
		:uniform()

	if Core.graphics:isPortrait() then
		cont:row()
	end

	local cell2 = cont:tableCons(function(root)
		root:add(if isBlock then "@unbannedblocks" else "@unbannedunits"):color(Pal.accent):padBottom(-1):top():row()

		root:image():color(Pal.accent):height(3):padBottom(5):fillX():top():row()
		root:paneCons(function(table2)
			self.deselectedTable = table2
		end)
			:fill()
			:expand()
			:row()
		root:button("@addall", Icon.add, function()
			self.contentSet:removeAll(self.filteredContent)
			self:rebuildTables()
		end)
			:disabledBoolf(function(_button): boolean
				local array = Vars.content:getBy(self.type)
				array = array:copy()
				array:removeAll(self.contentSet:toSeq())
				return array:containsAll(self.filteredContent)
			end)
			:padTop(10)
			:bottom()
			:fillX()
	end)
		:fill()
		:expandY()
		:uniform()
	if Core.graphics:isPortrait() then
		cell2:padTop(10)
	else
		cell2:padLeft(10)
	end

	self:rebuildTables()
end

function BannedContentDialog.rebuildTables(self: BannedContentDialog)
	self.filteredContent:clear()
	self.filteredContent = Vars.content:getBy(self.type)
	self.filteredContent = self.filteredContent:select(self.pred)

	search(self)
	if self.type == ContentType.block then
		self.filteredContent:removeAll(function(content): boolean
			return self.selectedCategory ~= nil and content.category ~= self.selectedCategory
		end)
	end

	self:rebuildTable(self.selectedTable, true)
	self:rebuildTable(self.deselectedTable, false)
end

function BannedContentDialog.rebuildTable(self: BannedContentDialog, root: any, isSelected: boolean)
	root:clear()

	local cols
	local width = f32(Core.graphics:getWidth() / Scl.scl())
	if Core.graphics:isPortrait() then
		cols = math.max(4, Num.toInt(f32(f32(width - 100) / 50)))
	else
		cols = math.max(4, Num.toInt(f32(f32(f32(width - 300) / 50) / 2)))
	end

	local contentSet = self.contentSet
	if
		(isSelected and contentSet:isEmpty())
		or (not isSelected and contentSet.size == Vars.content:getBy(self.type):count(self.pred))
	then
		root:add("@empty"):width(50 * cols):padBottom(5):get():setAlignment(Align.center)
	else
		local array
		if not isSelected then
			array = Vars.content:getBy(self.type)
			array = array:copy()
			array:removeAll(contentSet:toSeq())
		else
			array = contentSet:toSeq()
		end
		array:sort()
		array:removeAll(function(content): boolean
			return not self.filteredContent:contains(content)
		end)

		if array:isEmpty() then
			root:add("@empty"):width(50 * cols):padBottom(5):get():setAlignment(Align.center)
			return
		end
		local i = 0
		local requiresPad = true

		for _, content in array do
			local region = content.uiIcon

			local button = ImageButton.new(Tex.whiteui, Styles.clearNonei)
			button:getStyle().imageUp = TextureRegionDrawable.new(region)
			button:resizeImage(8 * 4)
			if isSelected then
				button:clicked(function()
					contentSet:remove(content)
					self:rebuildTables()
				end)
			else
				button:clicked(function()
					contentSet:add(content)
					self:rebuildTables()
				end)
			end
			root:add(button):size(50):tooltip(content.localizedName)

			i += 1
			if i % cols == 0 then
				root:row()
				requiresPad = false
			end
		end

		if requiresPad then
			root:add(""):padRight(50 * (cols - i))
		end
	end
end

Class.define(BannedContentDialog, {
	name = "mindustry.editor.BannedContentDialog",
	kind = "class",
	super = "mindustry.ui.dialogs.BaseDialog",
	opaque = true,
})

return table.freeze(BannedContentDialog) :: any
