--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/editor/data/MapBundlesView.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: a line count that is null reads "null", as Java's format writes it.
local Align = require("../../arc/util/Align")
local BaseDialog = require("../../ui/dialogs/BaseDialog")
local BundleAsset = require("../../mod/data/BundleAsset")
local ContentParser = require("../../mod/ContentParser")
local Core = require("../../arc/Core")
local DataAssetType = require("../../mod/data/DataAssetType")
local FileChooser = require("../../ui/FileChooser")
local Icon = require("../../gen/Icon")
local JavaString = require("../../java/JavaString")
local PropertiesUtils = require("../../arc/util/io/PropertiesUtils")
local StringMap = require("../../arc/struct/StringMap")
local StringReader = require("../../java/StringReader")
local Styles = require("../../ui/Styles")
local Tex = require("../../gen/Tex")
local Vars = require("../../Vars")

local MapBundlesView = {}
MapBundlesView.__index = MapBundlesView

export type MapBundlesView = any

function MapBundlesView.new(): MapBundlesView
	return setmetatable({}, MapBundlesView)
end

local function toBytes(text: string): buffer
	return buffer.fromstring(JavaString.getBytes(text))
end

function MapBundlesView.build(_self: MapBundlesView, diag: any, list: any)
	local h = 50

	local bundles = Vars.state.data:getBundles()

	list:defaults():pad(4)
	for _, bundle in bundles do
		if
			diag.searchString ~= nil
			and not string.find(JavaString.toLowerCase(bundle.name), diag.searchString, 1, true)
		then
			continue
		end

		local file = bundle:getCacheFile()

		if file == nil then
			list:button(Icon.warning, Styles.graySquarei, Vars.iconMed, function()
				Vars.ui:showInfo("@asset.broken")
			end):size(h)
		else
			list:add():size(h)
		end

		bundle:tryLoadCache()

		list:button(
			`[accent]{bundle.name}\n[lightgray][[{Core.bundle:format(
				"bundle.lines",
				{ if bundle.cachedBundle == nil then "null" else bundle.cachedBundle.size }
			)}]`,
			Styles.grayt,
			function()
				local dialog = BaseDialog.new(bundle.name)
				dialog.cont
					:top()
					:paneCons(function(p)
						p:top()
						p:table(Styles.grayPanel, function(inner)
							local ok, thrown = (pcall :: any)(function()
								inner
									:add(string.gsub(file:readString(), "\t", "  "), Styles.monoLabel)
									:grow()
									:wrap()
									:left()
									:labelAlign(Align.left)
							end)
							if not ok then
								Vars.ui:showException(ContentParser.caught(thrown))
							end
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
			:disabledBoolf(function()
				return file == nil
			end)

		list:button(Icon.refresh, Styles.graySquarei, Vars.iconMed, function()
			local function handler(str: string)
				bundle:updateData(toBytes(str))
				diag:rebuild()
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
						FileChooser.open({ "properties", "txt" }):submit(function(f)
							dialog:hide()
							handler(f:readString())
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
						local ok, thrown = (pcall :: any)(function()
							Core.app:setClipboardText(file:readString())
							Vars.ui:showInfoFade("@copied")
						end)
						if not ok then
							Vars.ui:showException(ContentParser.caught(thrown))
						end
					end)
						:marginLeft(12)
						:disabledBoolf(function()
							return Core.app:getClipboardText() == nil
						end)
					t:row()
					t:button("@export.file", Icon.export, style, function()
						dialog:hide()
						FileChooser.export(bundle.name, "properties", function(out)
							file:copyTo(out)
						end)
					end):marginLeft(12)
					t:row()
				end)
			end)
			dialog:show()
		end)
			:size(h)
			:disabled(file == nil)

		list:button(Icon.trash, Styles.graySquarei, Vars.iconMed, function()
			Vars.ui:showConfirm("@asset.delete.confirm", function()
				bundles:remove(bundle)
				diag:rebuild()
			end)
		end):size(h)

		list:row()
	end

	if list:getChildren():isEmpty() then
		list:add("@patch.none")
	end
end

function MapBundlesView.buildButtons(_self: MapBundlesView, diag: any, buttons: any)
	buttons
		:button("@add", Icon.add, function()
			FileChooser.open({ "properties", "txt" }):submitMulti(function(files)
				for _, file in files do
					local path = file:name()
					local text = file:readString()
					local exists = false
					local ok, thrown = (pcall :: any)(function()
						if Vars.state.data:hasAssetPath(DataAssetType.bundle, path) then
							Vars.ui:showErrorMessage(Core.bundle:format("asset.bundle.exists", { path }))
							exists = true
							return
						end
						local map = StringMap.new()
						PropertiesUtils.load(map, StringReader.new(text))
						local bundle = BundleAsset.new()
						bundle:setPath(path)
						bundle:updateData(toBytes(text))
						Vars.state.data:getBundles():add(bundle)
					end)
					if not ok then
						Vars.ui:showException(ContentParser.caught(thrown))
					end
					if not exists then
						diag:rebuild()
					end
				end
			end)
		end)
		:size(190, 64)
end

return MapBundlesView
