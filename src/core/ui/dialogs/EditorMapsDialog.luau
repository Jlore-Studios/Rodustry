--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/ui/dialogs/EditorMapsDialog.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: none.

-- The maps a player can edit, make, import and delete.
local BaseDialog = require("./BaseDialog")
local BorderImage = require("../BorderImage")
local Class = require("../../java/Class")
local Color = require("../../arc/graphics/Color")
local Core = require("../../arc/Core") :: any
local EventType = require("../../game/EventType")
local Events = require("../../arc/Events")
local FileChooser = require("../FileChooser")
local Icon = require("../../gen/Icon")
local Image = require("../../arc/scene/ui/Image")
local JavaString = require("../../java/JavaString")
local Log = require("../../arc/util/Log")
local MapIO = require("../../io/MapIO")
local MapListDialog = require("./MapListDialog")
local Scaling = require("../../arc/util/Scaling")
local ScrollPane = require("../../arc/scene/ui/ScrollPane")
local Styles = require("../Styles")
local Table = require("../../arc/scene/ui/layout/Table")
local Throwable = require("../../java/Throwable")
local Vars = require("../../Vars") :: any

local EditorMapsDialog: any = setmetatable({}, MapListDialog)
EditorMapsDialog.__index = EditorMapsDialog
EditorMapsDialog.__newindex = (MapListDialog :: any).__newindex

export type EditorMapsDialog = any

function EditorMapsDialog.new(): EditorMapsDialog
	local self = setmetatable({}, EditorMapsDialog)
	MapListDialog.construct(self, "@maps", true)
	return self
end

function EditorMapsDialog.buildButtons(self: EditorMapsDialog)
	self.buttons
		:button("@editor.newmap", Icon.add, function()
			Vars.ui:showTextInput("@editor.newmap", "@editor.mapname", "", function(text: string)
				if Vars.maps:byName(text) ~= nil then
					Vars.ui:showErrorMessage("@editor.exists")
				else
					Vars.ui:loadAnd(function()
						self:hide()
						Vars.ui.editor:show()
						Vars.editor.tags:put("name", text)
						Events.fire(EventType.MapMakeEvent.new())
					end)
				end
			end)
		end)
		:size(210, 64)

	self.buttons
		:button("@editor.importmap", Icon.upload, function()
			FileChooser.open({ Vars.mapExtension }):submitMulti(function(files: { any })
				Vars.ui:loadAnd(function()
					for _, file in files do
						self:tryImportMap(file, nil)
					end
				end)
			end)
		end)
		:size(210, 64)
end

function EditorMapsDialog.tryImportMap(self: EditorMapsDialog, file: any, success: ((any) -> ())?)
	local ui, maps = Vars.ui, Vars.maps
	local function import(map: any)
		local imported = maps:importMap(map.file)
		self:setup()
		if success ~= nil then
			success(imported)
		end
	end

	maps:tryCatchMapError(function()
		if MapIO.isImage(file) then
			ui:showErrorMessage("@editor.errorimage")
			return
		end

		local map: any = MapIO.createMap(file, true)

		-- when you attempt to import a save, it will have no name, so generate one
		local name = map.tags:getProv("name", function(): string
			local result = "unknown"
			local number = 0
			while true do
				local taken = maps:byName(result .. number)
				number += 1
				if taken == nil then
					return result .. number
				end
			end
		end)

		-- this will never actually get called, but it remains just in case
		if name == nil then
			ui:showErrorMessage("@editor.errorname")
			return
		end

		local conflict = maps:all():find(function(m: any): boolean
			return JavaString.equalsIgnoreCase(m:name(), name)
		end)

		if conflict ~= nil and not conflict.custom then
			ui:showInfo(Core.bundle:format("editor.import.exists", { name }))
		elseif conflict ~= nil then
			ui:showConfirm("@confirm", Core.bundle:format("editor.overwrite.confirm", { map:name() }), function()
				maps:tryCatchMapError(function()
					maps:removeMap(conflict)
					import(map)
				end)
			end)
		else
			import(map)
		end
	end)
end

function EditorMapsDialog.showMap(self: EditorMapsDialog, map: any)
	local dialog: any = BaseDialog.new("@editor.mapinfo")
	self.activeDialog = dialog
	dialog:addCloseButton()

	local mapsize = if Core.graphics:isPortrait() then 160 else 300
	local cont = dialog.cont

	local image: any, border: any = Image.new(map:safeTexture()), BorderImage.new(map:safeTexture())
	image:setScaling(Scaling.fit)
	border:setScaling(Scaling.fit)
	cont:stack({ image, border }):size(mapsize)

	cont:table(Styles.black, function(desc: any)
		desc:top()
		local t: any = Table.new()
		t:margin(6)

		local pane = ScrollPane.new(t)
		desc:add(pane):grow()

		t:top()
		t:defaults():padTop(10):left()

		t:add("@editor.mapname"):padRight(10):color(Color.gray):padTop(0)
		t:row()
		t:add(map:name()):growX():wrap():padTop(2)
		t:row()
		t:add("@editor.author"):padRight(10):color(Color.gray)
		t:row()
		t:add(if not map.custom and map.tags:get("author", "") == "" then "Anuke" else map:author())
			:growX()
			:wrap()
			:padTop(2)
		t:row()

		if map.tags:get("description", "") ~= "" then
			t:add("@editor.description"):padRight(10):color(Color.gray):top()
			t:row()
			t:add(map:description()):growX():wrap(true):padTop(2)
		end
	end)
		:height(mapsize)
		:width(mapsize)

	cont:row()

	cont:button("@editor.openin", Icon.export, function()
		local ok, thrown = pcall(function()
			Vars.ui.editor:beginEditMap(map.file)
			dialog:hide()
			self:hide()
		end)
		if not ok then
			Log.errThrowable(Throwable.of(thrown))
			Vars.ui:showErrorMessage("@error.mapnotfound")
		end
	end)
		:fillX()
		:height(54)
		:marginLeft(10)

	local listed = map.workshop and Vars.steam
	cont:button(if listed then "@view.workshop" else "@delete", if listed then Icon.link else Icon.trash, function()
		if map.workshop and Vars.steam then
			Vars.platform:viewListing(map)
		else
			Vars.ui:showConfirm("@confirm", Core.bundle:format("map.delete", { map:name() }), function()
				Vars.maps:removeMap(map)
				dialog:hide()
				self:setup()
			end)
		end
	end)
		:fillX()
		:height(54)
		:marginLeft(10)
		:disabled(not map.workshop and not map.custom)

	dialog:show()
end

Class.define(EditorMapsDialog, {
	name = "mindustry.ui.dialogs.EditorMapsDialog",
	kind = "class",
	super = "mindustry.ui.dialogs.MapListDialog",
	opaque = true,
})

return table.freeze(EditorMapsDialog) :: any
