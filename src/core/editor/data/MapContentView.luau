--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/editor/data/MapContentView.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: contentIcons is a function, since the icons load after this module does.
local Align = require("../../arc/util/Align")
local BaseDialog = require("../../ui/dialogs/BaseDialog")
local Character = require("../../java/Character")
local Color = require("../../arc/graphics/Color")
local ContentAsset = require("../../mod/data/ContentAsset")
local ContentType = require("../../ctype/ContentType")
local Core = require("../../arc/Core")
local FileChooser = require("../../ui/FileChooser")
local Icon = require("../../gen/Icon")
local Iconc = require("../../gen/Iconc")
local JavaString = require("../../java/JavaString")
local Obj = require("../../java/Obj")
local Pal = require("../../graphics/Pal")
local Seq = require("../../arc/struct/Seq")
local Strings = require("../../arc/util/Strings")
local Styles = require("../../ui/Styles")
local Tex = require("../../gen/Tex")
local TextureRegionDrawable = require("../../arc/scene/style/TextureRegionDrawable")
local Touchable = require("../../arc/scene/event/Touchable")
local UnlockableContent = require("../../ctype/UnlockableContent")
local Vars = require("../../Vars")

local MapContentView = {}
MapContentView.__index = MapContentView

export type MapContentView = any

-- The pattern [\[\]{}`!@#$%^&*();:,], in Luau's.
local UNSAFE_NAME = "[%[%]{}`!@#$%%^&*();:,]"

-- contentIcons.get(type): by the type's name.
local CONTENT_ICONS = {
	item = "box",
	liquid = "liquid",
	unit = "units",
	block = "distribution",
	planet = "planet",
	weather = "drizzle",
	status = "power",
}

-- An icon, or nil for a type that has none.
function MapContentView.contentIcons(type: any): any
	local icon = CONTENT_ICONS[type.name]
	return if icon == nil then nil else (Icon :: any)[icon]
end

function MapContentView.new(): MapContentView
	return setmetatable({}, MapContentView)
end

function MapContentView.build(_self: MapContentView, diag: any, list: any)
	local h = 50

	local contents = Vars.state.data:getContent()

	local lastType = nil

	list:defaults():pad(4)
	for _, content in contents do
		if
			diag.searchString ~= nil
			and not string.find(JavaString.toLowerCase(content.name), diag.searchString, 1, true)
		then
			continue
		end

		if lastType ~= content.type then
			lastType = content.type
			list
				:tableCons(function(t)
					t:left()
					t:image(MapContentView.contentIcons(content.type)):color(Color.lightGray):size(Vars.iconSmall)
					t:add("@content." .. content.type.name):left():color(Color.lightGray):padLeft(12):padRight(4)
					t:image(Tex.whiteui):growX():color(Color.lightGray):height(4)
				end)
				:colspan(6)
				:fillX()
				:padBottom(8)
				:row()
		end

		if content.warnings.size > 0 then
			list
				:button(Icon.warning, Styles.graySquarei, Vars.iconMed, function()
					local dialog = BaseDialog.new("@asset.content.errors")
					dialog.cont
						:top()
						:paneCons(function(p)
							p:top()

							local warns = content.warnings
							if content.errored then
								warns = Seq.new()
								warns:add(
									`{utf8.char((Iconc :: any).warning)} This content has critical errors, and cannot be used until the errors are fixed.`
								)
								warns:addAll(content.warnings)
							end

							for _, warning in warns do
								p
									:table(Styles.grayPanel, function(inner)
										inner:add(string.gsub(warning, "\t", "  "), Styles.monoLabel):grow():wrap()
									end)
									:margin(6)
									:growX()
									:pad(3)
									:row()
							end
						end)
						:grow()
					dialog:addCloseButton()
					dialog:show()
				end)
				:size(h)
		else
			list:add():size(h)
		end

		local icon = nil
		local u = content.content
		if Obj.instanceOf(u, UnlockableContent) and u.uiIcon ~= nil and (u.uiIcon:found() or u.fullIcon:found()) then
			icon = TextureRegionDrawable.new(if u.uiIcon:found() then u.uiIcon else u.fullIcon)
		else
			icon = MapContentView.contentIcons(content.type) or Icon.warning
		end
		list:button(icon, Styles.graySquarei, Vars.iconMed, function() end):touchable(Touchable.disabled):size(h)

		list:button(
			`[accent]{content.name}\n[lightgray]{Core.bundle:get("content." .. content.type.name)}`,
			Styles.grayt,
			function()
				local dialog = BaseDialog.new(content.name)
				dialog.cont
					:top()
					:paneCons(function(p)
						p:top()
						p:table(Styles.grayPanel, function(inner)
							inner
								:add(string.gsub(content.data, "\t", "  "), Styles.monoLabel)
								:grow()
								:wrap()
								:left()
								:labelAlign(Align.left)
						end)
							:margin(6)
							:growX()
							:pad(5)
							:row()
					end)
					:grow()
				dialog:addCloseButton()
				dialog:show()
			end
		)
			:size(if Vars.mobile then 390 else 450, h)
			:margin(10)
			:with(function(b)
				b:getLabel():setAlignment(Align.left, Align.left)
			end)

		list:button(Icon.refresh, Styles.graySquarei, Vars.iconMed, function()
			local function handler(str: string)
				content.data = str
				Vars.ui:loadAnd(function()
					Vars.state.data:reloadContent(false)
					Vars.state.data:regenerateContentSprites(false)
					diag:rebuild()
				end)
			end

			local dialog = BaseDialog.new("@editor.import")
			dialog.cont:paneCons(function(p)
				p:margin(10)
				p:table(Tex.button, function(t)
					local style = Styles.flatt
					t:defaults():size(280, 60):left()
					t:row()
					t:button("@load.clipboard", Icon.copy, style, function()
						dialog:hide()
						handler(Core.app:getClipboardText())
					end)
						:marginLeft(12)
						:disabledBoolf(function()
							return Core.app:getClipboardText() == nil
						end)
					t:row()
					t:button("@import.file", Icon.download, style, function()
						FileChooser.open({ "json", "hjson", "json5" }):submit(function(file)
							dialog:hide()
							handler(file:readString())
						end)
					end):marginLeft(12)
					t:row()
				end)
			end)

			dialog:addCloseButton()
			dialog:show()
		end):size(h)

		list:button(Icon.export, Styles.graySquarei, Vars.iconMed, function()
			local dialog = BaseDialog.new("@editor.export")
			dialog:addCloseButton()
			dialog.cont:paneCons(function(p)
				p:margin(10)
				p:table(Tex.button, function(t)
					local style = Styles.flatt
					t:defaults():size(280, 60):left()
					t:row()
					t:button("@copy.clipboard", Icon.copy, style, function()
						dialog:hide()
						Core.app:setClipboardText(content.data)
						Vars.ui:showInfoFade("@copied")
					end)
						:marginLeft(12)
						:disabledBoolf(function()
							return Core.app:getClipboardText() == nil
						end)
					t:row()
					t:button("@export.file", Icon.export, style, function()
						dialog:hide()
						FileChooser.export(content.name, "json", function(file)
							file:writeString(content.data)
						end)
					end):marginLeft(12)
					t:row()
				end)
			end)
			dialog:show()
		end):size(h)

		list:button(Icon.trash, Styles.graySquarei, Vars.iconMed, function()
			Vars.ui:showConfirm("@asset.delete.confirm", function()
				contents:remove(content)
				Vars.content:remove(content.content)
				Vars.state.data:reloadContent(false)
				diag:rebuild()
			end)
		end):size(h)

		list:row()
	end

	if list:getChildren():isEmpty() then
		list:add("@none.found")
	end
end

function MapContentView.buildButtons(self: MapContentView, diag: any, buttons: any)
	buttons
		:button("@add", Icon.add, function()
			self:showImport(diag)
		end)
		:size(190, 64)
end

function MapContentView.addContent(_self: MapContentView, diag: any, type: any, path: string, data: string)
	Vars.ui:loadAnd(function()
		local asset = ContentAsset.new(path, type, data)
		Vars.state.data:getContent():add(asset)
		Vars.state.data:reloadContent(false)
		Vars.state.data:regenerateContentSprites(false)
		diag:rebuild()
	end)
end

function MapContentView.showImport(self: MapContentView, diag: any)
	local selected: any = ContentType.item
	local invalid = false

	local choose = BaseDialog.new("@asset.content.add")
	choose:setFillParent(false)
	choose:closeOnBack()
	choose.cont:add("@name"):padRight(10)
	local nameField = choose.cont
		:field("", function() end)
		:with(function(t)
			t:setFilter(function(_field, c)
				return not Character.isWhitespace(c)
			end)
			t:setValidator(MapContentView.isSafeContentName)
			t:changed(function()
				invalid = Vars.content:byName(t:getText()) ~= nil or not t:isValid()
			end)
		end)
		:width(400)
		:get()
	choose.cont:row()

	choose.cont:add("@asset.content.type"):padRight(10)
	choose.cont:tableCons(function(t)
		t:table(Styles.grayPanel, function(c)
			c:margin(8)
			c:label(function()
				return "@content." .. selected.name
			end)
		end)
			:height(50)
			:pad(4)
			:marginLeft(5)
			:marginRight(5)
			:width(160)

		t:image(Tex.whiteui, Pal.accent):size(4, 50):pad(4)

		for _, type in ContentAsset.loadableContent do
			t:button(MapContentView.contentIcons(type), Styles.grayTogglei, Vars.iconMed, function()
				selected = type
			end)
				:checkedBoolf(function()
					return selected == type
				end)
				:size(50)
				:pad(4)
				:tooltip("@content." .. type.name)
		end
	end)

	choose.cont:row()

	choose.cont
		:label(function()
			return if not nameField:isValid() then "@asset.content.badname" else "@asset.content.exists"
		end)
		:colspan(2)
		:visibleBoolp(function()
			return invalid
		end)

	choose.buttons
		:button("@cancel", Icon.cancel, function()
			choose:hide()
		end)
		:size(170, 64)

	choose.buttons
		:button("@asset.content.import.file", Icon.fileText, function()
			FileChooser.open({ "json", "json5", "hjson" }):submit(function(file)
				choose:hide()
				self:addContent(diag, selected, nameField:getText() .. ".json", file:readString())
				diag:rebuild()
			end)
		end)
		:size(200, 64)
		:disabledBoolf(function()
			return nameField:getText() == "" or invalid
		end)

	choose.buttons
		:button("@asset.content.import.clipboard", Icon.copy, function()
			local text = Core.app:getClipboardText()
			if text == nil then
				return
			end

			choose:hide()
			self:addContent(diag, selected, nameField:getText() .. ".json", text)
		end)
		:size(200, 64)
		:disabledBoolf(function()
			return nameField:getText() == "" or invalid or Core.app:getClipboardText() == nil
		end)
	choose:show()
end

function MapContentView.isSafeContentName(name: string): boolean
	return Strings.isSafeFilename(name) and string.find(name, UNSAFE_NAME) == nil
end

return MapContentView
