--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/editor/data/MapPatchesView.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: addPatch's overloads are one, with an optional index.
local Align = require("../../arc/util/Align")
local BaseDialog = require("../../ui/dialogs/BaseDialog")
local ContentParser = require("../../mod/ContentParser")
local Core = require("../../arc/Core")
local FileChooser = require("../../ui/FileChooser")
local Icon = require("../../gen/Icon")
local JavaString = require("../../java/JavaString")
local Jval = require("../../arc/util/serialization/Jval")
local PatchAsset = require("../../mod/data/PatchAsset")
local Styles = require("../../ui/Styles")
local Tex = require("../../gen/Tex")
local Vars = require("../../Vars")

local MapPatchesView = {}
MapPatchesView.__index = MapPatchesView

export type MapPatchesView = any

function MapPatchesView.new(): MapPatchesView
	return setmetatable({}, MapPatchesView)
end

function MapPatchesView.buildButtons(self: MapPatchesView, diag: any, buttons: any)
	buttons
		:button("@add", Icon.add, function()
			self:showImport(function(s: string)
				self:addPatch(s)
				diag:rebuild()
			end)
		end)
		:size(190, 64)
end

function MapPatchesView.build(self: MapPatchesView, diag: any, list: any)
	local h = 50

	local patches = Vars.state.data:getPatches()

	list:defaults():pad(4)
	for _, patch in patches do
		if
			diag.searchString ~= nil
			and not string.find(JavaString.toLowerCase(patch.name), diag.searchString, 1, true)
		then
			continue
		end

		local fields = self:countFields(patch.json)

		if patch.warnings.size > 0 then
			list:button(Icon.warning, Styles.graySquarei, Vars.iconMed, function()
				local dialog = BaseDialog.new("@patch.errors")
				dialog.cont
					:top()
					:paneCons(function(p)
						p:top()

						for _, warning in patch.warnings do
							p:table(Styles.grayPanel, function(inner)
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
			end):size(h)
		else
			list:add():size(h)
		end

		list:button(
			`{if patch.name == "" then "<unnamed>\n" else `[accent]{patch.name}\n`}[lightgray][[{Core.bundle:format(
				"patch.fields",
				{ fields }
			)}]`,
			Styles.grayt,
			function()
				local dialog = BaseDialog.new(
					Core.bundle:format("patch.set", { if patch.name == "" then "<unnamed>" else patch.name })
				)
				dialog.cont
					:top()
					:paneCons(function(p)
						p:top()
						p:table(Styles.grayPanel, function(inner)
							inner
								:add(string.gsub(patch.patch, "\t", "  "), Styles.monoLabel)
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

		list:button(Icon.copy, Styles.graySquarei, Vars.iconMed, function()
			Core.app:setClipboardText(patch.patch)
			Vars.ui:showInfoFade("@copied")
		end):size(h)

		list:button(Icon.refresh, Styles.graySquarei, Vars.iconMed, function()
			self:showImport(function(str: string)
				self:addPatch(str, patches:indexOf(patch))
				diag:rebuild()
			end)
		end):size(h)

		list:button(Icon.trash, Styles.graySquarei, Vars.iconMed, function()
			Vars.ui:showConfirm("@patch.delete.confirm", function()
				patches:remove(patch)
				Vars.state.data:reloadPatches(patches)
				diag:rebuild()
			end)
		end):size(h)

		list:row()
	end

	if list:getChildren():isEmpty() then
		list:add("@patch.none")
	end
end

function MapPatchesView.showImport(_self: MapPatchesView, handler: (string) -> ())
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
			-- currently doesn't allow multi import because it could be replacing exactly 1 patch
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
end

-- replaceIndex: from 0, or -1 to add the patch, which is what it is unless given.
function MapPatchesView.addPatch(_self: MapPatchesView, patch: string, replaceIndex: number?)
	local patches = Vars.state.data:getPatches()
	local oldPatches = patches:copy()

	local ok, thrown = pcall(function()
		Jval.read(patch) --validation

		if replaceIndex == nil or replaceIndex == -1 then
			patches:add(PatchAsset.new(patch))
		else
			patches:set(replaceIndex, PatchAsset.new(patch))
		end

		Vars.state.data:reloadPatches(patches)
	end)
	if not ok then
		local e = ContentParser.caught(thrown)
		patches:set(oldPatches)
		Vars.ui:showException("@patch.importerror", e)
	end
end

function MapPatchesView.countFields(self: MapPatchesView, value: any): number
	if value:isObject() or value:isArray() then
		local sum = 0
		for _, child in value do
			sum += self:countFields(child)
		end
		return math.max(sum, 1)
	else
		return 1
	end
end

return MapPatchesView
