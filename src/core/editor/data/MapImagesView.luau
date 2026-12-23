--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/editor/data/MapImagesView.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: a zip's images are read one after another, where Java's read on many threads.
--
-- regionPrefix is DataImagePacker's, which isn't ported yet. No image has a region in the atlas until it is, so the view
-- shows each one as a game that couldn't pack it does.
local Align = require("../../arc/util/Align")
local BaseDialog = require("../../ui/dialogs/BaseDialog")
local BorderImage = require("../../ui/BorderImage")
local Color = require("../../arc/graphics/Color")
local ContentParser = require("../../mod/ContentParser")
local Core = require("../../arc/Core")
local DataAsset = require("../../mod/data/DataAsset")
local DataPatcher = require("../../mod/DataPatcher")
local Fi = require("../../arc/files/Fi")
local FileChooser = require("../../ui/FileChooser")
local HandCursorListener = require("../../arc/scene/event/HandCursorListener")
local Icon = require("../../gen/Icon")
local ImageAsset = require("../../mod/data/ImageAsset")
local JavaString = require("../../java/JavaString")
local Long = require("../../java/Long")
local Num = require("../../java/Num")
local OS = require("../../arc/util/OS")
local Pixmap = require("../../arc/graphics/Pixmap")
local PixmapIO = require("../../arc/graphics/PixmapIO")
local Pixmaps = require("../../arc/graphics/Pixmaps")
local Scaling = require("../../arc/util/Scaling")
local Scl = require("../../arc/scene/ui/layout/Scl")
local Seq = require("../../arc/struct/Seq")
local Strings = require("../../arc/util/Strings")
local Styles = require("../../ui/Styles")
local Tex = require("../../gen/Tex")
local TextureAtlas = require("../../arc/graphics/g2d/TextureAtlas")
local Vars = require("../../Vars")
local ZipFi = require("../../arc/files/ZipFi")
local ZipOutputStream = require("../../java/ZipOutputStream")

local f32 = Num.f32

local regionPrefix = "dp-"

local ZipEntry = ZipOutputStream.ZipEntry

local MapImagesView = {}
MapImagesView.__index = MapImagesView

export type MapImagesView = any

-- An image of a zip. hash: nil if the width or the height is invalid.
type Result = { width: number, height: number, path: any, hash: buffer? }

function MapImagesView.new(): MapImagesView
	return setmetatable({}, MapImagesView)
end

local function getImages(): any
	return Vars.state.data:getImages()
end

local function tooLarge(width: number, height: number): string
	return Core.bundle:format(
		"asset.image.toolarge",
		{ width, height, DataPatcher.maxImageSize, DataPatcher.maxImageSize }
	)
end

local function exists(other: any): string
	return Core.bundle:format("asset.image.exists", { `{other.name} ({other.path})` })
end

local function addImages(diag: any, results: { any })
	local images = getImages()
	Vars.state.data:clearGeneratedImages()

	for _, result in results do
		local ok, thrown = (pcall :: any)(function()
			local pix = Pixmap.new(result)
			local width = pix.width
			local height = pix.height
			Pixmaps.bleed(pix)
			local bytes = PixmapIO.writePngBytes(pix)
			pix:dispose()

			if width > DataPatcher.maxImageSize or height > DataPatcher.maxImageSize then
				Vars.ui:showErrorMessage(tooLarge(width, height))
				return
			end

			local name = result:nameWithoutExtension()
			local path = result:name()
			local other = images:find(function(p)
				return JavaString.equalsIgnoreCase(p.path, path) or JavaString.equalsIgnoreCase(p.name, name)
			end)
			if other ~= nil then
				Vars.ui:showErrorMessage(exists(other))
				return
			end

			local hash = Vars.assetCache:add(bytes)
			images:add(ImageAsset.new(path, hash))
		end)
		if not ok then
			Vars.ui:showException(ContentParser.caught(thrown))
		end
	end

	images:sort()
	Vars.state.data:regenerateContentSprites(true)
	diag:rebuild()
end

local function importZip(diag: any, targetFile: any)
	local images: { Result } = {}
	local errors = Seq.new()

	local zipped = ZipFi.new(targetFile)
	zipped:walk(function(ifile)
		if ifile:extEquals("png") then
			local ok, thrown = (pcall :: any)(function()
				local bytes = ifile:readBytes()
				local pix = Pixmap.new(bytes)
				local res: Result = { width = pix.width, height = pix.height, path = ifile, hash = nil }

				if res.width < DataPatcher.maxImageSize and res.height < DataPatcher.maxImageSize then
					Pixmaps.bleed(pix)
					bytes = PixmapIO.writePngBytes(pix)
					res.hash = Vars.assetCache:add(bytes)
				end

				pix:dispose()

				table.insert(images, res)
			end)
			if not ok then
				errors:add(`[accent]{ifile:path()}[white]: {Strings.getSimpleMessage(ContentParser.caught(thrown))}`)
			end
		end
	end)

	zipped:delete() --closes the zip file
	local imported = 0

	Vars.state.data:clearGeneratedImages()

	for _, image in images do
		if image.width > DataPatcher.maxImageSize or image.height > DataPatcher.maxImageSize or image.hash == nil then
			errors:add(`[accent]{image.path:toString()}[white]: {tooLarge(image.width, image.height)}`)
			continue
		end

		local path, name = image.path:pathWithoutExtension(), image.path:nameWithoutExtension()
		local other = getImages():find(function(op)
			return not op:isGenerated()
				and (JavaString.equalsIgnoreCase(op.path, path) or JavaString.equalsIgnoreCase(op.name, name))
		end)
		if other ~= nil then
			errors:add(`[accent]{image.path:toString()}[white]: {string.gsub(exists(other), "\n", " ")}`)
			continue
		end
		getImages():removeAll(function(i)
			return i:isGenerated() and i.name == name
		end)
		getImages():add(ImageAsset.new(path, image.hash))
		imported += 1
	end

	getImages():sort()

	Vars.state.data:reloadImages(getImages())
	Vars.state.data:regenerateContentSprites(true)
	diag:rebuild()

	local idiag = BaseDialog.new("@asset.image.imports")
	if imported > 0 then
		idiag.cont:add(Core.bundle:format("asset.image.imported", { imported })):row()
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
	elseif imported == 0 then
		idiag.cont:add("@asset.image.none")
	end
	idiag.buttons
		:button("@ok", Icon.ok, function()
			idiag:hide()
		end)
		:size(200, 64)
	idiag:show()
end

-- try(OutputStream fos = file.write(false, 4096); ZipOutputStream zos = new ZipOutputStream(fos)).
local function exportZip(file: any)
	local zos = ZipOutputStream.new(file:write(false, 4096))
	local ok, thrown = (pcall :: any)(function()
		for _, image in getImages() do
			local cacheFile = image:getCacheFile()
			if cacheFile == nil then
				continue
			end

			zos:putNextEntry(ZipEntry.new(image.path .. ".png"))
			zos:write(cacheFile:readBytes())
			zos:closeEntry()
		end
	end)
	zos:close()
	if not ok then
		error(thrown, 0)
	end
end

function MapImagesView.buildButtons(_self: MapImagesView, diag: any, buttons: any)
	buttons
		:button("@add", Icon.add, function()
			FileChooser.open({ "png", "jpeg", "jpg" }):submitMulti(function(results)
				addImages(diag, results)
			end)
		end)
		:size(190, 64)

	buttons:button("@edit", Icon.menu, function()
		local dialog = BaseDialog.new("@edit.menu")
		dialog.cont:paneCons(function(p)
			p:margin(10)
			p:table(Tex.button, function(t)
				local style = Styles.flatt
				t:defaults():size(280, 60):left()
				t:button("@asset.image.importzip", Icon.download, style, function()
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
							local ok, thrown = (pcall :: any)(importZip, diag, targetFile)
							if not ok then
								Vars.ui:showException(ContentParser.caught(thrown))
							end
						end)
					end)
				end)
					:marginLeft(12)
					:row()
				t:button("@asset.image.exportzip", Icon.upload, style, function()
					FileChooser.export("images", "zip", function(file)
						dialog:hide()
						exportZip(file)
					end)
				end)
					:marginLeft(12)
					:row()
				t:button("@asset.clearall", Icon.trash, style, function()
					dialog:hide()
					Vars.ui:showConfirm("@asset.image.clearall.confirm", function()
						getImages():clear()
						Vars.state.data:reloadImages(getImages())
						diag:rebuild()
					end)
				end)
					:marginLeft(12)
					:row()
			end)
		end)

		dialog:addCloseButton()
		dialog:show()
	end)
end

function MapImagesView.build(_self: MapImagesView, diag: any, inner: any)
	inner:clearChildren()
	inner:top():left()

	local size = 200
	local cols =
		Num.toInt(Num.max(1, f32(f32(f32(Core.graphics:getWidth() - Scl.scl(20)) * f32(0.9)) / Scl.scl(size + 14))))
	local i = 0
	for _, image in getImages() do
		--showing generated images is confusing, so don't.
		if image:isGenerated() then
			continue
		end
		if
			diag.searchString ~= nil
			and not string.find(JavaString.toLowerCase(image.path), diag.searchString, 1, true)
		then
			continue
		end

		local region = Core.atlas:find(regionPrefix .. image.name, "nomap")
		local found = Core.atlas:has(regionPrefix .. image.name)
		local cacheFile = image:getCacheFile()
		local iwidth, iheight = if found then region.width else 1, if found then region.height else 1
		local ilength = if cacheFile ~= nil and cacheFile:exists() then cacheFile:length() else 0

		local function showInfo()
			local d = BaseDialog.new("@asset.image.info")
			local maxSize = f32(
				f32(f32(math.min(Core.graphics:getHeight(), Core.graphics:getHeight()) / Scl.scl(1)) * f32(0.8))
					- Scl.scl(64 + 60)
			)
			d.cont:top()
			d.cont
				:add(BorderImage.new(region, 4))
				:scaling(Scaling.fit)
				:with(function(bi)
					bi.forceNearest = true
					bi.drawAlpha = true
				end)
				:size(maxSize)
				:row()
			d.cont:row():defaults():left()
			local env = string.find(image.path, "blocks/environment/", 1, true) ~= nil
			if not found then
				d.cont
					:add(
						Core.bundle:get("asset.image.packfailed")
							.. if env then "\n" .. Core.bundle:get("asset.image.packfailed.env") else ""
					)
					:row()
			end
			d.cont:add(Core.bundle:format("asset.image.name", { image.name })):row()
			d.cont:add(Core.bundle:format("asset.image.region.name", { regionPrefix .. image.name })):row()
			d.cont:add(Core.bundle:format("asset.image.path", { image.name })):row()
			d.cont:add(Core.bundle:format("asset.image.env", { env })):row()
			d.cont:add(Core.bundle:format("asset.image.size", { iwidth, iheight })):row()
			d.cont:add(
				Core.bundle:format("asset.image.filesize", { Strings.formatByteCount(Long.fromNumber(ilength)) })
			)

			d:addCloseButton()
			d:show()
		end

		inner
			:table(Styles.grayPanel, function(t)
				t:margin(5)
				t:top()
				t:add(BorderImage.new(region, 4))
					:scaling(Scaling.fit)
					:with(function(b)
						b.drawAlpha = true
					end)
					:size(size - 10)
					:with(function(img)
						img:addListener(HandCursorListener.new())
						img:clicked(showInfo)
					end)
					:row()
				t:add((if found then "" else "[red]⚠[] ") .. image.name)
					:tooltip(`{regionPrefix}{image.name}\n[lightgray]{image.path}`)
					:ellipsis(true)
					:left()
					:width(size - 10)
					:growX()
					:row()
				t:add(`{iwidth}x{iheight}`)
					:tooltip(Strings.formatByteCount(Long.fromNumber(ilength)))
					:color(Color.lightGray)
					:left()
					:growX()
					:row()
				t:tableCons(function(b)
					b:left()
					b:defaults():size(f32((size - 10) / 4))
					local istyle = Styles.emptyi
					b:button(Icon.pencil, istyle, function()
						Vars.ui:showTextInput("@save.rename", "@patch.path", 1000, image.path, function(res: string)
							if string.sub(res, -4) ~= ".png" then
								res ..= ".png"
							end

							if not DataAsset.validPath(res) then
								Vars.ui:showErrorMessage("@asset.path.invalid")
								return
							end

							local fi = Fi.new(res)
							local name = fi:nameWithoutExtension()
							local path = fi:pathWithoutExtension()
							local other = getImages():find(function(p)
								return p ~= image
									and not p:isGenerated()
									and (
										JavaString.equalsIgnoreCase(p.path, path)
										or JavaString.equalsIgnoreCase(p.name, name)
									)
							end)
							if other ~= nil then
								Vars.ui:showErrorMessage(exists(other))
							else
								--move and rename associated atlas region
								if
									TextureAtlas.AtlasRegion.instanceOf(region)
									and region.name == regionPrefix .. image.name
								then
									Core.atlas:mapRegion(regionPrefix .. image.name, nil)
									Core.atlas:mapRegion(regionPrefix .. name, region)
									region.name = regionPrefix .. name
								end

								image:setPath(fi:path())
								image.name = name
								diag:rebuild()
							end
						end)
					end)
					b:button(Icon.info, istyle, showInfo)
					b:button(Icon.export, istyle, function()
						FileChooser.export(image.name, "png", function(out)
							image:getCacheFileNoNull():copyTo(out)
						end)
					end)
					b:button(Icon.trash, istyle, function()
						Vars.ui:showConfirm("@asset.image.delete.confirm", function()
							Core.atlas:mapRegion(regionPrefix .. image.name, nil)
							Core.atlas:getDrawables():remove(regionPrefix .. image.name)
							getImages():remove(image)
							diag:rebuild()
						end)
					end):padTop(2)
				end):growX()
			end)
			:pad(4)
			:width(size)
			:uniformY()
		i += 1
		if i % cols == 0 then
			inner:row()
		end
	end

	if inner:getChildren():isEmpty() then
		inner:center():add("@none.found"):pad(10)
	end
end

return MapImagesView
