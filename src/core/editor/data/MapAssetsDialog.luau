--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/editor/data/MapAssetsDialog.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: typeIcons is read as a dialog is made, since the icons load after this module does.
local Align = require("../../arc/util/Align")
local BaseDialog = require("../../ui/dialogs/BaseDialog")
local Class = require("../../java/Class")
local ContentAsset = require("../../mod/data/ContentAsset")
local ContentParser = require("../../mod/ContentParser")
local Core = require("../../arc/Core")
local DataAssetType = require("../../mod/data/DataAssetType")
local DataPatcher = require("../../mod/DataPatcher")
local FileChooser = require("../../ui/FileChooser")
local Icon = require("../../gen/Icon")
local JavaString = require("../../java/JavaString")
local Log = require("../../arc/util/Log")
local MapAudioView = require("./MapAudioView")
local MapBundlesView = require("./MapBundlesView")
local MapContentView = require("./MapContentView")
local MapImagesView = require("./MapImagesView")
local MapPatchesView = require("./MapPatchesView")
local OS = require("../../arc/util/OS")
local Pal = require("../../graphics/Pal")
local Seq = require("../../arc/struct/Seq")
local Strings = require("../../arc/util/Strings")
local Styles = require("../../ui/Styles")
local Table = require("../../arc/scene/ui/layout/Table")
local Tex = require("../../gen/Tex")
local Vars = require("../../Vars")
local ZipFi = require("../../arc/files/ZipFi")
local ZipOutputStream = require("../../java/ZipOutputStream")

local ZipEntry = ZipOutputStream.ZipEntry

local MapAssetsDialog: any = setmetatable({}, BaseDialog)
MapAssetsDialog.__index = MapAssetsDialog
MapAssetsDialog.__newindex = (BaseDialog :: any).__newindex

export type MapAssetsDialog = any

-- Vars.patchesGuideURL.
local PATCHES_GUIDE_URL = "https://mindustrygame.github.io/wiki/datapatches/"

function MapAssetsDialog.construct(self: any)
	local typeIcons = {
		Icon.fileCode,
		Icon.box,
		Icon.fileText,
		Icon.image,
		Icon.volumeUp,
		Icon.music,
	}
	(BaseDialog :: any).construct(self, "") --title is not displayed

	-- An AssetView for each type.
	self.views = {
		MapPatchesView.new(),
		MapContentView.new(),
		MapBundlesView.new(),
		MapImagesView.new(),
		MapAudioView.new(DataAssetType.sound),
		MapAudioView.new(DataAssetType.music),
	}
	self.searchField = nil
	self.searchString = nil
	self.list = nil
	self.currentType = DataAssetType.music

	self:shown(function()
		self.searchString = nil
		self.searchField:setText("")
		self:changeType(DataAssetType.patch)
	end)

	self:hidden(function()
		self.list:clearChildren()
		--in case items are added
		DataPatcher.fixContentArrays()
		--show new blocks
		Vars.ui.editor:rebuildBlockSelection()
	end)

	self:makeButtonOverlay()
	self.titleTable:remove()

	local types = Table.new()
	types:defaults():size(50):pad(4)

	types:button(Icon.menu, Styles.graySquarei, function()
		self:showEditMenu()
	end)

	types:image(Tex.whiteui, Pal.accent):size(4, 50)

	for _, type in DataAssetType.all do
		types
			:button(typeIcons[type.ordinal + 1], Styles.grayTogglei, function()
				self:changeType(type)
			end)
			:checkedBoolf(function()
				return self.currentType == type
			end)
			:tooltip(type:localized())
	end
	types:image(Tex.whiteui, Pal.accent):size(4, 50)

	types
		:table(Styles.grayPanel, function(t)
			t:margin(8)
			t:label(function()
				return self.currentType:localized()
			end)
		end)
		:height(50)
		:width(-math.huge)

	types:add():growX()

	types
		:button("@asset.guide", Icon.link, Styles.grayt, function()
			Core.app:openURI(PATCHES_GUIDE_URL)
		end)
		:marginLeft(10)
		:size(200, 50)
		:pad(4)

	self.cont:top():left()

	self.cont:add(types):growX():left():row()

	self.cont
		:tableCons(function(search)
			search:image(Icon.zoom)

			self.searchField = search
				:field("", function(t)
					self.searchString = if t ~= "" then JavaString.toLowerCase(t) else nil
					self:rebuild()
				end)
				:growX()
				:get()
			self.searchField:setMessageText("@search")
		end)
		:growX()
		:row()

	self.cont
		:paneCons(function(t)
			self.list = t
		end)
		:grow()
		:top()
end

function MapAssetsDialog.new(): MapAssetsDialog
	local self = setmetatable({}, MapAssetsDialog)
	MapAssetsDialog.construct(self)
	return self
end

function MapAssetsDialog.changeType(self: MapAssetsDialog, type: any)
	self.currentType = type

	self.buttons:clearChildren()
	self:addCloseButton()
	self.views[self.currentType.ordinal + 1]:buildButtons(self, self.buttons)

	--make sure new assets appear correctly when switching to the content view
	if type == DataAssetType.content then
		Vars.state.data:reloadContent(false)
		Vars.state.data:regenerateContentSprites(false)
	end

	self:rebuild()
end

function MapAssetsDialog.rebuild(self: MapAssetsDialog)
	self.list:center():top()
	self.list:clearChildren()
	self.list:marginBottom(70)

	self.views[self.currentType.ordinal + 1]:build(self, self.list)
end

local function ofType(folder: any, type: any): any
	return folder:findAll(function(f)
		return type.extensions:contains(JavaString.toLowerCase(f:extension()))
	end)
end

local function importZip(self: MapAssetsDialog, targetFile: any)
	local results = Seq.new()
	local zipped = ZipFi.new(targetFile)
	local errors = Seq.new()
	--force regen
	Vars.state.data:clearGeneratedImages()

	-- Reads a folder's files of a type, each with read(path, file), into results. what: the asset, in an error.
	local function readAll(folder: any, type: any, what: string, read: (string, any) -> any)
		for _, cfile in ofType(folder, type) do
			local path = string.sub(cfile:absolutePath(), #folder:absolutePath() + 2)
			if Vars.state.data:hasAssetNameOrPath(type, Strings.getFileNameWithoutExtension(path), path) then
				errors:add(`Asset of type '{type.name}' with name/path '{path}' already exists.`)
				continue
			end
			local ok, thrown = (pcall :: any)(function()
				results:add(read(path, cfile))
			end)
			if not ok then
				local e = ContentParser.caught(thrown)
				Log.errThrowable(e)
				errors:add(`Error loading {what}: {cfile:toString()}: {Strings.getSimpleMessage(e)}`)
			end
		end
	end

	for _, type in DataAssetType.all do
		local folder = zipped:child(type.folder)

		--content has sub-dirs based on type, which need to be passed as context to the reader
		if type == DataAssetType.content then
			for _, ctype in ContentAsset.loadableContent do
				readAll(folder:child(ctype.folderName), type, "content asset", function(path, cfile)
					return ContentAsset.new(path, ctype, cfile:readString())
				end)
			end
		else
			readAll(folder, type, "data asset", function(path, cfile)
				local asset = type:create()
				asset:readFromZip(path, cfile)
				return asset
			end)
		end
	end

	--close zip file contents
	zipped:delete()

	if results.size > 0 then
		local prev = Vars.state.data:getAllAssets():copy()
		prev:addAll(results)
		prev:sort()
		Vars.state.data:load(prev)
		if Vars.state.data:getContent().size > 0 then
			--TODO: packs twice (bad)
			Vars.state.data:regenerateContentSprites(false)
		end
		self:rebuild()
	end

	local idiag = BaseDialog.new("@asset.image.imports")
	if results.size > 0 then
		idiag.cont:add(Core.bundle:format("asset.imported", { results.size })):row()
	end
	if not errors:isEmpty() then
		idiag.cont:add("@asset.image.error"):padBottom(10):row()
		idiag.cont:paneCons(function(ep)
			ep:add(errors:toString("\n", function(s)
				return "[gray]- []" .. s
			end))
				:labelAlign(Align.left, Align.left)
				:grow()
		end)
	elseif results.size == 0 then
		idiag.cont:add("@asset.import.none")
	end
	idiag.buttons
		:button("@ok", Icon.ok, function()
			idiag:hide()
		end)
		:size(200, 64)
	idiag:show()
end

-- try(OutputStream fos = file.write(false, 8192); ZipOutputStream zos = new ZipOutputStream(fos)).
local function exportZip(file: any)
	local zos = ZipOutputStream.new(file:write(false, 8192))
	local ok, thrown = (pcall :: any)(function()
		for _, asset in Vars.state.data:getAllAssets() do
			local path = asset:getFullPath()
			if asset:isAlwaysEmbedded() then
				zos:putNextEntry(ZipEntry.new(path))
				zos:write(asset:getData())
				zos:closeEntry()
			else
				local cacheFile = asset:getCacheFile()
				if cacheFile == nil then
					continue
				end

				zos:putNextEntry(ZipEntry.new(path))
				zos:write(cacheFile:readBytes())
				zos:closeEntry()
			end
		end
	end)
	zos:close()
	if not ok then
		error(thrown, 0)
	end
end

function MapAssetsDialog.showEditMenu(self: MapAssetsDialog)
	local dialog = BaseDialog.new("@edit.menu")
	dialog.cont:paneCons(function(p)
		p:margin(10)
		p:table(Tex.button, function(t)
			local style = Styles.flatt
			t:defaults():size(280, 60):left()
			t:button("@asset.importzip", Icon.download, style, function()
				FileChooser.open({ "zip" }):submit(function(file)
					--Android doesn't allow accessing the file contents outside the callback; other platforms either copy it already, or don't have dumb permission issues
					local targetFile
					if OS.isAndroid then
						targetFile = Vars.tmpDirectory:child(file:name())
						file:copyTo(targetFile)
					else
						targetFile = file
					end

					dialog:hide()
					Vars.ui:loadAnd(function()
						local ok, thrown = (pcall :: any)(importZip, self, targetFile)
						if not ok then
							Vars.ui:showException(ContentParser.caught(thrown))
						end
					end)
				end)
			end)
				:marginLeft(12)
				:row()
			t:button("@asset.exportzip", Icon.upload, style, function()
				FileChooser.export("assets", "zip", function(file)
					dialog:hide()
					exportZip(file)
				end)
			end)
				:marginLeft(12)
				:row()
			t:button("@asset.clearall", Icon.trash, style, function()
				dialog:hide()
				Vars.ui:showConfirm("@asset.clearall.confirm", function()
					Vars.state.data:unload()
					self:rebuild()
				end)
			end)
				:marginLeft(12)
				:row()
		end)
	end)

	dialog:addCloseButton()
	dialog:show()
end

Class.define(MapAssetsDialog, {
	name = "mindustry.editor.data.MapAssetsDialog",
	kind = "class",
	super = "mindustry.ui.dialogs.BaseDialog",
	make = "0",
})

return table.freeze(MapAssetsDialog) :: any
