--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/ui/dialogs/ModBrowserDialog.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: a host's Http.transport fetches, and icons are read at once.

-- The list of mods that can be downloaded, from upstream's own list of them.
--
-- The translation:
--   - A listing's date is read as Java's SimpleDateFormat reads it: digits in their places, a month or an hour too many
--     carried over, and the time now where it can't be read.
local Align = require("../../arc/util/Align")
local BaseDialog = require("./BaseDialog")
local BorderImage = require("../BorderImage")
local Class = require("../../java/Class")
local Color = require("../../arc/graphics/Color")
local Core = require("../../arc/Core")
local Dialog = require("../../arc/scene/ui/Dialog")
local Http = require("../../arc/util/Http")
local Icon = require("../../gen/Icon")
local JavaString = require("../../java/JavaString")
local Json = require("../../arc/util/serialization/Json")
local KeyCode = require("../../arc/input/KeyCode")
local Log = require("../../arc/util/Log")
local ModListing = require("../../mod/ModListing")
local Num = require("../../java/Num")
local ObjectMap = require("../../arc/struct/ObjectMap")
local Pal = require("../../graphics/Pal")
local Pixmap = require("../../arc/graphics/Pixmap")
local Scl = require("../../arc/scene/ui/layout/Scl")
local Seq = require("../../arc/struct/Seq")
local Strings = require("../../arc/util/Strings")
local Styles = require("../Styles") :: any
local Tex = require("../../gen/Tex") :: any
local Texture = require("../../arc/graphics/Texture") :: any
local TextureRegion = require("../../arc/graphics/g2d/TextureRegion") :: any
local Throwable = require("../../java/Throwable")
local Time = require("../../arc/util/Time")
local Tooltip = require("../../arc/scene/ui/Tooltip")
local Vars = require("../../Vars") :: any
local Version = require("../../core/Version")

local f32 = Num.f32

local ModBrowserDialog: any = setmetatable({}, BaseDialog)
ModBrowserDialog.__index = ModBrowserDialog
ModBrowserDialog.__newindex = (BaseDialog :: any).__newindex

export type ModBrowserDialog = any

function ModBrowserDialog.construct(self: any)
	BaseDialog.construct(self, "@mods.browser")
	-- Protected, as all of these are.
	self.searchtxt = ""
	self.modList = nil
	self.fetchCallbacks = Seq.new()
	self.orderDate = true
	self.fetchingMods = false
	self.textureCache = ObjectMap.new()

	self.cont
		:tableCons(function(t: any)
			t:left()
			t:image(Icon.zoom)
			t:field(self.searchtxt, function(res: string)
				self.searchtxt = res
				self:rebuildBrowser()
			end):growX()
			t:button(Icon.list, Styles.emptyi, 32, function()
				self.orderDate = not self.orderDate
				self:rebuildBrowser()
			end)
				:update(function(b: any)
					b:getStyle().imageUp = if self.orderDate then Icon.list else Icon.star
				end)
				:size(40)
				:get()
				:addListener(Tooltip.new(function(tip: any)
					tip:label(function(): string
						return if self.orderDate then "@mods.browser.sortdate" else "@mods.browser.sortstars"
					end):left()
				end))
		end)
		:fillX()
		:padBottom(4)

	self.cont:row()
	self.cont
		:paneCons(function(tablebrow: any)
			tablebrow:margin(10):top()
			self.browserTable = tablebrow
		end)
		:scrollX(false)
	self:addCloseButton()
	self:makeButtonOverlay()

	local function rebuild()
		self:rebuildBrowser()
	end
	self:onResize(rebuild)

	self:shown(rebuild)
end

function ModBrowserDialog.new(): ModBrowserDialog
	local self = setmetatable({}, ModBrowserDialog)
	ModBrowserDialog.construct(self)
	return self
end

function ModBrowserDialog.getCachedMod(self: ModBrowserDialog, repo: string): any
	if self.modList == nil then
		return nil
	end
	return self.modList:find(function(m: any): boolean
		return JavaString.equalsIgnoreCase(m.repo, repo)
	end)
end

function ModBrowserDialog.getModList(self: ModBrowserDialog, listener: (any) -> ())
	--mods already fetched, use that
	if self.modList ~= nil then
		listener(self.modList)
		return
	end

	--queue more callbacks
	self.fetchCallbacks:add(listener)

	if self.fetchingMods then
		return
	end

	self:getModListInternal(0)
end

-- new SimpleDateFormat("yyyy-MM-dd'T'HH:mm:ss'Z'").parse(text), in seconds, or the time now.
local function dateOf(text: string?): number
	if text ~= nil then
		local y, m, d, h, min, s =
			string.match(text, "^%s*(%-?%d+)%-%s*(%-?%d+)%-%s*(%-?%d+)T%s*(%-?%d+):%s*(%-?%d+):%s*(%-?%d+)Z")
		if y ~= nil then
			local month = (tonumber(m) :: number) - 1
			local year = (tonumber(y) :: number) + month // 12
			month = month % 12 + 1
			-- The days since 1970-01-01, of a year that starts in March.
			if month <= 2 then
				year -= 1
			end
			local era = year // 400
			local ofEra = year - era * 400
			local ofYear = (153 * ((month + 9) % 12) + 2) // 5
			local days = era * 146097 + ofEra * 365 + ofEra // 4 - ofEra // 100 + ofYear - 719469
			return (days + tonumber(d) :: number) * 86400
				+ (tonumber(h) :: number) * 3600
				+ (tonumber(min) :: number) * 60
				+ tonumber(s) :: number
		end
	end
	return Time.millis() / 1000
end

function ModBrowserDialog.getModListInternal(self: ModBrowserDialog, index: number)
	local urls = Vars.modJsonURLs
	if index >= #urls then
		return
	end

	--use a custom instance, since this is run in a new thread
	local json = Json.new()
	self.fetchingMods = true

	Http.get(urls[index + 1], function(response: any)
		local strResult = response:getResultAsString()

		local ok, thrown = pcall(function()
			local mods = json:fromJson(Class.forName("arc.struct.Seq"), Class.of(ModListing.new()), strResult)
			if mods == nil then
				error(Throwable.new("java.lang.NullPointerException", "the list of mods is null"), 0)
			end

			mods:sortComparing(function(m: any): number
				return dateOf(m.lastUpdated)
			end):reverse()
			Core.app:post(function()
				self.fetchingMods = false
				self.modList = mods

				for _, c in self.fetchCallbacks do
					c(mods)
				end
				self.fetchCallbacks:clear()
			end)
		end)
		if not ok then --failed to parse, should not happen
			local e = Throwable.of(thrown)
			Log.errThrowable(e)
			Core.app:post(function()
				self.fetchCallbacks:clear()
				self.fetchingMods = false
				Vars.ui:showException(e)
			end)
		end
	end, function(failure: any)
		if index < #urls - 1 then
			self:getModListInternal(index + 1)
		else
			Core.app:post(function() --failed to fetch (different kind of error)
				self.fetchCallbacks:clear()
				self.fetchingMods = false
				Vars.ui.mods:showModError(failure)
				self:hide()
			end)
		end
	end)
end

function ModBrowserDialog.downloadDependencies(self: ModBrowserDialog, toImport: any, imported: (any) -> ())
	local remaining = toImport:copy()
	self:getModList(function(listings: any)
		for _, l in listings do
			if remaining:contains(l.internalName) then
				remaining:remove(l.internalName)
				Vars.ui.mods:githubImportMod(l.repo, l.hasJava, true)
			end
		end
		toImport:removeAll(remaining)
		imported(toImport)
		self:displayDependencyImportStatus(remaining, toImport)
	end)
end

function ModBrowserDialog.displayDependencyImportStatus(_self: ModBrowserDialog, failed: any, success: any)
	local dialog: any = Dialog.new("")
	local cont = dialog.cont
	dialog:setFillParent(true)
	cont:margin(15)

	cont:add("@mod.dependencies.status"):color(Pal.accent):center()
	cont:row()
	cont:image():width(300):pad(2):height(4):color(Pal.accent)
	cont:row()

	-- One of the two lists.
	local function list(p: any, title: string, color: any, prefix: string, names: any): any
		p:add(title):color(color):wrap():fillX():left():labelAlign(Align.left)
		p:row()
		return p:tableCons(function(t: any)
			for _, d in names do
				t:add(prefix .. d):wrap():growX():left():labelAlign(Align.left)
				t:row()
			end
		end)
			:growX()
			:padBottom(8)
			:padLeft(8)
	end

	cont:paneCons(function(p: any)
		if success:any() then
			list(p, "@mod.dependencies.success", Pal.accent, "[accent] > []", success)
			p:row()
		end

		if failed:any() then
			list(p, "@mod.dependencies.failure", Color.scarlet, "[scarlet] > []", failed)
		end
	end):fillX()
	cont:row()

	if success:any() then
		cont:image():width(300):pad(2):height(4):color(Pal.accent)
		cont:row()
		cont:add("@mods.reloadexit"):center()
		cont:row()

		dialog:hidden(function()
			Log.info("Exiting to reload mods after dependency auto-import.")
			Core.app:exit()
		end)
	end

	cont:button("@ok", function()
		dialog:hide()
	end):size(300, 50)
	dialog:closeOnBack()
	dialog:show()
end

-- Shows a mod's icon from its bytes, or a file of them, once the application gets to it.
function ModBrowserDialog.loadIcon(self: ModBrowserDialog, repo: string, pix: any)
	Core.app:post(function()
		local ok, thrown = pcall(function()
			local tex = Texture.new(pix)
			tex:setFilter(Texture.TextureFilter.linear)
			self.textureCache:put(repo, TextureRegion.new(tex))
			pix:dispose()
		end)
		if not ok then
			Log.errThrowable(Throwable.of(thrown))
		end
	end)
end

-- Reads a mod's icon from the folder that keeps them, or fetches it.
function ModBrowserDialog.requestIcon(self: ModBrowserDialog, mod: any)
	local repo = mod.repo
	local cacheFolder = if Vars.mobile
		then Core.files:cache("modIconCache")
		else Vars.dataDirectory:child("modIconCache")
	cacheFolder:mkdirs()
	local cacheFile = cacheFolder:child(Strings.sanitizeFilename(mod.repo .. "_" .. mod.iconHash) .. ".png")

	if not cacheFile:exists() then --fetch from Github
		local function fetch(res: any)
			local bytes = res:getResult()
			local pix = Pixmap.new(bytes)
			cacheFile:writeBytes(bytes)
			self:loadIcon(repo, pix)
		end

		local repoName = string.gsub(repo, "/", "_")

		Http.get("https://raw.githubusercontent.com/Anuken/MindustryMods/master/icons/" .. repoName)
			:error(function(err: any)
				--github ratelimited the client, try jsdelivr instead
				if not (getmetatable(err) == Http.HttpStatusException and err.status == Http.HttpStatus.NOT_FOUND) then
					Http
						.get("https://cdn.jsdelivr.net/gh/anuken/mindustrymods/icons/" .. repoName)
						:error(function(_err2: any) end) --nothing I can do about it
						:timeout(15000)
						:submit(fetch)
				end
			end)
			:timeout(15000)
			:submit(fetch)
	else --load from cache
		local ok, thrown = pcall(function()
			self:loadIcon(repo, Pixmap.new(cacheFile))
		end)
		if not ok then
			Log.errThrowable(Throwable.of(thrown))
			cacheFile:delete()
		end
	end
end

function ModBrowserDialog.rebuildBrowser(self: ModBrowserDialog)
	local installed = Vars.mods
		:list()
		:map(function(m: any): string?
			return m:getRepo()
		end)
		:asSet()

	local browserTable = self.browserTable
	browserTable:clear()
	browserTable:add("@loading")

	local cols = Num.toInt(math.max(f32(Core.graphics:getWidth() / Scl.scl(480)), 1))

	self:getModList(function(rlistings: any)
		browserTable:clear()
		local i = 0

		local listings = rlistings
		if not self.orderDate then
			listings = rlistings:copy()
			listings:sortComparing(function(m1: any): number
				return -m1.stars
			end)
		end

		for _, mod in listings do
			if
				((mod.hasJava or mod.hasScripts and not mod.iosCompatible) and Vars.ios)
				or (not Strings.matches(self.searchtxt, mod.name) and not Strings.matches(self.searchtxt, mod.repo))
			then
				continue
			end

			local s = 64

			browserTable
				:buttonCons(
					function(con: any)
						con:margin(0)
						con:left()

						local repo = mod.repo
						local last: any = nil
						local image: any = BorderImage.new()
						image:border(if installed:contains(repo) then Pal.accent else Color.lightGray)
						image:setDrawable(Tex.nomap)
						image.pad = Scl.scl(4)
						function image.draw(_: any)
							BorderImage.draw(image)

							--textures are only requested when the rendering happens; this assists with culling
							if not self.textureCache:containsKey(repo) then
								last = Core.atlas:find("nomap")
								self.textureCache:put(repo, last)

								if mod.hasIcon then
									self:requestIcon(mod)
								end
							end

							local next_ = self.textureCache:get(repo)
							if last ~= next_ then
								last = next_
								image:setDrawable(next_)
							end
						end
						con:add(image):size(s):pad(4 * 2)

						local required = ""
						if not Version.isAtLeast(mod.minGameVersion) then
							required = "\n" .. Core.bundle:format("mod.requiresversion", { mod.minGameVersion })
						elseif
							mod.hasJava
							and Strings.parseDouble(mod.minGameVersion, 0) < Vars.minJavaModGameVersion
							and not mod.legacyCompatible
						then
							required = "\n" .. Core.bundle:get("mod.incompatiblemod")
						end
						local infoText = "[accent]"
							.. string.gsub(mod.name, "\n", "")
							.. (if installed:contains(mod.repo)
								then "\n[lightgray]" .. Core.bundle:get("mod.installed")
								else "")
							.. `\n[lightgray]\u{E809} {mod.stars}`
							.. required

						con:add(infoText)
							:width(358)
							:wrap()
							:grow()
							:pad(4, 2, 4, 6)
							:top()
							:left()
							:labelAlign(Align.topLeft)
					end,
					Styles.grayt,
					function()
						self:showListing(mod)
					end
				)
				:width(438)
				:pad(4)
				:growX()
				:left()
				:height(s + 8 * 2)
				:fillY()

			i += 1
			if i % cols == 0 then
				browserTable:row()
			end
		end
	end)
end

-- What clicking a mod in the list shows.
function ModBrowserDialog.showListing(_self: ModBrowserDialog, mod: any)
	local sel = BaseDialog.new(mod.name)
	sel.cont
		:paneCons(function(p: any)
			p
				:add(
					`{mod.description or "null"}\n\n[accent]{Core.bundle:get("editor.author")}[lightgray] {mod.author or "null"}`
				)
				:width(if Vars.mobile then 400 else 500)
				:wrap()
				:pad(4)
				:labelAlign(Align.center, Align.left)
		end)
		:grow()
	sel.buttons:defaults():size(150, 54):pad(2)
	sel.buttons:button("@back", Icon.left, function()
		sel:clear()
		sel:hide()
	end)

	local found = Vars.mods:list():find(function(l: any): boolean
		return mod.repo ~= nil and mod.repo == l:getRepo()
	end)
	sel.buttons:button(
		if found == nil then "@mods.browser.add" else "@mods.browser.reinstall",
		Icon.download,
		function()
			sel:hide()
			Vars.ui.mods:githubImportListing(mod)
		end
	)

	if Core.graphics:isPortrait() then
		sel.buttons:row()
	end

	sel.buttons:button("@mods.github.open", Icon.link, function()
		Core.app:openURI("https://github.com/" .. mod.repo)
	end)

	sel.buttons:button("@mods.browser.view-releases", Icon.zoom, function()
		Vars.ui.mods:viewReleases(mod.repo, mod.hasJava, false)
	end)
	local function hide()
		sel:hide()
	end
	sel:keyDown(KeyCode.escape, hide)
	sel:keyDown(KeyCode.back, hide)
	sel:show()
end

Class.define(ModBrowserDialog, {
	name = "mindustry.ui.dialogs.ModBrowserDialog",
	kind = "class",
	super = "mindustry.ui.dialogs.BaseDialog",
	opaque = true,
})

return table.freeze(ModBrowserDialog) :: any
