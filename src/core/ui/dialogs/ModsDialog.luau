--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/ui/dialogs/ModsDialog.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: a host's Http.transport fetches, and a version is { major, minor }.

-- The mods that are installed: what is wrong with each, switching them on and off, removing, updating and importing them.
--
-- The translation:
--   - githubImportMod(ModListing) is githubImportListing, and the other two are one: (repo, isJava, forceEnable) or
--     (repo, isJava, release, forceEnable), where release may be nil.
--   - matchesGameVersion(int[]) keeps its name, and matchesGameVersion(String) is matchesGameVersionString.
--   - The mods to update are in their set's order, which in Java is by their identity hash, and so is any order.
local Align = require("../../arc/util/Align")
local BaseDialog = require("./BaseDialog")
local BorderImage = require("../BorderImage")
local Class = require("../../java/Class")
local Color = require("../../arc/graphics/Color")
local Core = require("../../arc/Core")
local Element = require("../../arc/scene/Element")
local EventType = require("../../game/EventType")
local Events = require("../../arc/Events")
local FileChooser = require("../FileChooser")
local Http = require("../../arc/util/Http")
local Icon = require("../../gen/Icon")
local JavaString = require("../../java/JavaString")
local Jval = require("../../arc/util/serialization/Jval")
local KeyCode = require("../../arc/input/KeyCode")
local Log = require("../../arc/util/Log")
local ModBrowserDialog = require("./ModBrowserDialog")
local Mods = require("../../mod/Mods") :: any
local Num = require("../../java/Num")
local Obj = require("../../java/Obj")
local ObjectMap = require("../../arc/struct/ObjectMap")
local ObjectSet = require("../../arc/struct/ObjectSet")
local Pal = require("../../graphics/Pal")
local Scl = require("../../arc/scene/ui/layout/Scl")
local Seq = require("../../arc/struct/Seq")
local Streams = require("../../arc/util/io/Streams")
local Strings = require("../../arc/util/Strings")
local Styles = require("../Styles") :: any
local Tex = require("../../gen/Tex") :: any
local TextureRegion = require("../../arc/graphics/g2d/TextureRegion") :: any
local TextureRegionDrawable = require("../../arc/scene/style/TextureRegionDrawable") :: any
local Throwable = require("../../java/Throwable")
local Time = require("../../arc/util/Time")
local Tooltip = require("../../arc/scene/ui/Tooltip")
local UnlockableContent = require("../../ctype/UnlockableContent")
local Vars = require("../../Vars") :: any
local Version = require("../../core/Version") :: any

local f32 = Num.f32
local ModState = Mods.ModState
local MIN_INT = -2147483648

local ModsDialog: any = setmetatable({}, BaseDialog)
ModsDialog.__index = ModsDialog
ModsDialog.__newindex = (BaseDialog :: any).__newindex

export type ModsDialog = any

function ModsDialog.construct(self: any)
	BaseDialog.construct(self, "@mods")
	-- Protected, as all of these but browser are.
	self.modImportProgress = 0
	self.cancelledImport = false
	self.currentContent = nil
	self.downloads = nil
	self.modDetails = nil
	self.scroll = 0
	--only records mods that have a valid repo!
	self.modToListing = ObjectMap.new()
	self.withUpdates = ObjectSet.new()
	self.updaterElement = nil

	self:addCloseButton()

	if Vars.mods:list():containsBoolf(function(m: any): boolean
		return m:failed()
	end) then
		self.buttons:button("@mods.restore", Icon.power, function()
			for _, m in Vars.mods:list():copy() do
				if m:failed() then
					Vars.mods:setEnabled(m, true)
				end
			end
			self:setup()
		end)
	else --no room for both buttons on mobile
		self.buttons
			:button("@mods.guide", Icon.link, function()
				Core.app:openURI(Vars.modGuideURL)
			end)
			:size(210, 64)
	end

	if not Vars.mobile then
		self.buttons:button("@mods.openfolder", Icon.link, function()
			Core.app:openFolder(Vars.modDirectory:absolutePath())
		end)
	end

	self:shown(function()
		self:setup()

		self.withUpdates:clear()
		self:refreshModUpdates()
	end)
	self:onResize(function()
		self:setup()
	end)

	Events.on(EventType.ResizeEvent, function(_event: any)
		if self.currentContent ~= nil then
			self.currentContent:hide()
			self.currentContent = nil
		end
	end)

	self:hidden(function()
		if Vars.mods:requiresReload() then
			Vars.mods:reload()
		end

		if self.updaterElement ~= nil then
			self.updaterElement:remove()
			self.updaterElement = nil
		end
	end)

	self.browser = ModBrowserDialog.new()
end

function ModsDialog.new(): ModsDialog
	local self = setmetatable({}, ModsDialog)
	ModsDialog.construct(self)
	return self
end

function ModsDialog.refreshModUpdates(self: ModsDialog)
	local repoToMod = ObjectMap.new()
	for _, mod in Vars.mods:getMods() do
		local repo = mod:getRepo()
		if not mod:hasSteamID() and repo ~= nil then
			repoToMod:put(repo, mod)
		end
	end

	self.browser:getModList(function(list: any)
		self.withUpdates:clear()
		for _, entry in list do
			local mod = repoToMod:get(entry.repo)
			if mod ~= nil then
				self.modToListing:put(mod, entry)
				local release = entry:getMatchingRelease()
				--Only compare to the release that fits the current version the client is using, if one exists; don't look for updates that don't match the version
				if
					Strings.checkNewerSemver(
						if release == nil then entry.version else release.version,
						mod.meta.version
					)
				then
					self.withUpdates:add(mod)
				end
			end
		end

		if self.withUpdates.size > 0 then
			self:setup()
		end
	end)
end

function ModsDialog.hasUpdate(self: ModsDialog, mod: any): boolean
	return self.withUpdates:contains(mod)
end

-- What "@mod.import" asks: a file, or a repository.
local function showImport(self: ModsDialog)
	local dialog = BaseDialog.new("@mod.import")

	local bstyle = Styles.flatt

	dialog.cont:table(Tex.button, function(t: any)
		t:defaults():size(300, 70)
		t:margin(12)

		t:button("@mod.import.file", Icon.file, bstyle, function()
			dialog:hide()

			FileChooser.open({ "zip", "jar" }):submitMulti(function(files: { any })
				for _, file in files do
					local ok, thrown = pcall(function()
						Vars.mods:importMod(file)
					end)
					if not ok then
						local e = Throwable.of(thrown)
						local message = e:getMessage()
						Vars.ui:showException(
							if message ~= nil
									and string.find(string.lower(message), "writable dex", 1, true) ~= nil
								then "@error.moddex"
								else "",
							e
						)
						Log.errThrowable(e)
					end
				end

				self:setup()
			end)
		end):margin(12)

		t:row()

		t:button("@mod.import.github", Icon.github, bstyle, function()
			dialog:hide()

			local last = Core.settings:getString("lastmod", "")
			Vars.ui:showTextInput("@mod.import.github", "", 64, last, function(text: string)
				--clean up the text in case somebody inputs a URL or adds random spaces
				text = string.gsub(JavaString.trim(text), " ", "")
				local prefix = "https://github.com/"
				if string.sub(text, 1, #prefix) == prefix then
					text = string.sub(text, #prefix + 1)
				end

				Core.settings:put("lastmod", text)
				local listing = self.browser:getCachedMod(text)
				if listing ~= nil then
					--auto-choose release when a listing is found
					self:githubImportListing(listing)
				else
					--this will auto-detect whether it's java, then grab latest release unconditionally
					--TODO: would be nice to grab version-appropriate release but I don't want to copy-paste browser logic for this
					self:githubImportMod(text, false, nil, true)
				end
			end)
		end):margin(12)
	end)
	dialog:addCloseButton()

	dialog:show()
end

local function getStateText(item: any): string?
	if item:isOutdated() then
		return "@mod.incompatiblemod"
	elseif item:isBlacklisted() then
		return "@mod.blacklisted"
	elseif not item:isSupported() then
		return "@mod.incompatiblegame"
	elseif item.state == ModState.circularDependencies then
		return "@mod.circulardependencies"
	elseif item.state == ModState.incompleteDependencies then
		return "@mod.incompletedependencies"
	elseif item:hasUnmetDependencies() then
		return "@mod.unmetdependencies"
	elseif item:hasContentErrors() then
		return "@mod.erroredcontent"
	elseif item.meta.hidden then
		return "@mod.multiplayer.compatible"
	end
	return nil
end

local function getStateDetails(item: any): string?
	if item:isOutdated() then
		return "@mod.incompatiblemod.details"
	elseif item:isBlacklisted() then
		return "@mod.blacklisted.details"
	elseif not item:isSupported() then
		return Core.bundle:format("mod.requiresversion.details", { item.meta.minGameVersion })
	elseif item.state == ModState.circularDependencies then
		return "@mod.circulardependencies.details"
	elseif item.state == ModState.incompleteDependencies then
		return Core.bundle:format("mod.incompletedependencies.details", { item.missingDependencies:toString(", ") })
	elseif item:hasUnmetDependencies() then
		return Core.bundle:format("mod.missingdependencies.details", { item.missingDependencies:toString(", ") })
	elseif item:hasContentErrors() then
		return "@mod.erroredcontent.details"
	end
	return nil
end

-- A mod's button in the list.
local function addMod(self: ModsDialog, cont: any, mod: any, w: number, h: number)
	cont:buttonCons(
		function(t: any)
			t:top():left()
			t:margin(12)

			local stateDetails = getStateDetails(mod)
			if stateDetails ~= nil then
				t:addListener(Tooltip.new(function(f: any)
					f:background(Styles.black8):margin(4):add(stateDetails):growX():width(400):wrap()
				end))
			end

			t:defaults():left():top()
			t:tableCons(function(title1: any)
				title1:left()

				title1:add(BorderImage.new()):size(h - 8):padTop(-8):padLeft(-8):padRight(8):with(function(b: any)
					if mod.iconTexture ~= nil then
						b:setDrawable(TextureRegion.new(mod.iconTexture))
					else
						b:setDrawable(Tex.nomap)
						--if the texture gets loaded with a delay, update it
						b:update(function()
							if mod.iconTexture ~= nil then
								b:setDrawable(TextureRegion.new(mod.iconTexture))
								--stop updating
								b:update(nil)
							end
						end)
					end
					b:border(Pal.accent)
				end)

				title1
					:tableCons(function(text: any)
						local hideDisabled = not mod:isSupported()
							or mod:hasUnmetDependencies()
							or mod:hasContentErrors()
						local shortDesc = mod.meta:shortDescription()

						local under
						if mod:enabled() or hideDisabled then
							under = if #shortDesc > 0 then "[lightgray]" .. shortDesc else ""
						else
							under = Core.bundle:get(if mod:failed() then "mod.failed" else "mod.disabled")
						end
						text:add("[accent]" .. Strings.stripColors(mod.meta.displayName) .. "\n" .. under)
							:ellipsis(true)
							:top()
							:width(300)
							:growX()
							:left()

						text:row()

						local state = getStateText(mod)
						if state ~= nil then
							text:labelWrapString(state):growX():row()
						end
					end)
					:top()
					:growX()

				title1:add():growX()
			end)
				:growX()
				:growY()
				:left()

			t:tableCons(function(right: any)
				right:right()
				right
					:button(if mod:enabled() then Icon.downOpen else Icon.upOpen, Styles.clearNonei, function()
						Vars.mods:setEnabled(mod, not mod:enabled())
						self:setup()
					end)
					:size(50)
					:disabled(not mod:isSupported())

				right
					:button(if mod:hasSteamID() then Icon.link else Icon.trash, Styles.clearNonei, function()
						if not mod:hasSteamID() then
							Vars.ui:showConfirm("@confirm", "@mod.remove.confirm", function()
								Vars.mods:removeMod(mod)
								self.withUpdates:remove(mod)
								self:setup()
							end)
						else
							Vars.platform:viewListing(mod)
						end
					end)
					:size(50)

				if Vars.steam and not mod:hasSteamID() then
					right:row()
					right
						:button(Icon.export, Styles.clearNonei, function()
							Vars.platform:publish(mod)
						end)
						:size(50)
				end
			end)
				:growX()
				:right()
				:padRight(-8)
				:padTop(-8)
		end,
		Styles.grayt,
		function()
			self:showMod(mod)
		end
	)
		:size(w, h)
		:growX()
		:pad(4)
		:padTop(8)
		:row()

	if self:hasUpdate(mod) then
		cont:buttonCons(
			function(b: any)
				b:margin(6)
				b:left()
				b:image(Icon.download):color(Color.lightGray):size(Vars.iconMed):padRight(8)
				local list = self.modToListing:get(mod)
				b:add(Core.bundle:format("mods.update.available", {
					if list == nil then "<unknown>" else list.version or "null",
				}))
			end,
			Styles.grayt,
			function()
				self:githubImportMod(mod:getRepo(), mod:isJava(), nil, false)
			end
		)
			:width(w)
			:height(48)
			:padTop(-4)
			:row()
	end
end

-- Updates every mod that has an update, one after another.
local function updateAll(self: ModsDialog)
	local queue = self.withUpdates:toSeq()

	local index = 0

	--TODO: this is an awful hack that forces mods to be downloaded in sequence
	--handling callbacks in the functions is extremely tedious, so this is the cleanest method I could find
	self.cancelledImport = false
	if self.updaterElement ~= nil then
		self.updaterElement:remove()
	end
	self.updaterElement = Element.new()

	self.updaterElement:update(function()
		if index >= queue.size or self.cancelledImport then
			self.updaterElement:remove()
		elseif not Vars.ui.loadfrag:shown() then --loading not shown, queue next one
			local next_ = queue:get(index)
			index += 1

			self:githubImportMod(next_:getRepo(), next_:isJava(), nil, false)
		end
	end)
	self:addChild(self.updaterElement)
end

function ModsDialog.setup(self: ModsDialog)
	local h = 110
	local full = f32(Core.graphics:getWidth() / Scl.scl(f32(1.05)))
	local w = math.min(f32(full - Scl.scl(28)), 520)

	local cont = self.cont
	cont:clear()
	cont:defaults():width(math.min(full, 556)):pad(4)
	cont:add("@mod.reloadrequired")
		:visibleBoolp(function(): boolean
			return Vars.mods:requiresReload()
		end)
		:center()
		:get()
		:setAlignment(Align.center)
	cont:row()

	cont:tableCons(function(buttons: any)
		buttons:left():defaults():growX():height(60):uniformX()

		local style = Styles.flatBordert
		local margin = 12

		buttons
			:button("@mod.import", Icon.add, style, function()
				showImport(self)
			end)
			:margin(margin)

		buttons
			:button("@mods.browser", Icon.menu, style, function()
				self.browser:show()
			end)
			:margin(margin)
	end):width(w)

	cont:row()

	if not Vars.mods:list():isEmpty() then
		local anyDisabled = false
		local pane: any = nil

		local function rebuild(query: string)
			local list = pane
			list:clear()
			local any = false
			for _, mod in Vars.mods:list() do
				if Strings.matches(query, mod.meta.displayName) then
					any = true
					if not mod:enabled() and not anyDisabled and Vars.mods:list().size > 0 then
						anyDisabled = true
						list:row()
						list:image():growX():height(4):pad(6):color(Pal.gray):row()
					end

					addMod(self, list, mod, w, h)
				end
			end

			if not any then
				list:add("@none.found"):color(Color.lightGray):pad(4)
			end
		end

		if not Vars.mobile or Core.graphics:isPortrait() then
			cont:tableCons(function(search: any)
				search:image(Icon.zoom):padRight(8)
				search:field("", rebuild):growX()
			end)
				:fillX()
				:padBottom(4)
		end

		cont:row()
		cont:paneCons(function(table1: any)
			pane = table1:margin(10):top()
			rebuild("")
		end)
			:scrollX(false)
			:update(function(s: any)
				self.scroll = s:getScrollY()
			end)
			:get()
			:setScrollYForce(self.scroll)

		cont:row()

		if self.withUpdates.size > 1 then
			cont:buttonCons(
				function(b: any)
					b:margin(6)
					b:image(Icon.download):size(Vars.iconMed):padRight(8)
					b:add("@mods.update.all")
					b:image(Icon.download):size(Vars.iconMed):padLeft(8)
				end,
				Styles.grayt,
				function()
					updateAll(self)
				end
			)
				:padTop(8)
				:width(w)
				:height(60)
				:padTop(12)
				:row()
		end
	else
		cont:table(Styles.black6, function(t: any)
			t:add("@mods.none")
		end):height(80)
	end

	cont:row()
end

-- Private.
function ModsDialog.showMod(self: ModsDialog, mod: any)
	local modDetails = BaseDialog.new(mod.meta.displayName)
	self.modDetails = modDetails

	modDetails:addCloseButton()

	if not Vars.mobile then
		modDetails.buttons:button("@mods.openfolder", Icon.link, function()
			Core.app:openFolder(mod.file:absolutePath())
		end)
	end

	if mod:getRepo() ~= nil then
		local showImport_ = not mod:hasSteamID()
		modDetails.buttons:button("@mods.github.open", Icon.link, function()
			Core.app:openURI("https://github.com/" .. mod:getRepo())
		end)
		if Vars.mobile and showImport_ then
			modDetails.buttons:row()
		end
		if showImport_ then
			modDetails.buttons:button("@mods.browser.reinstall", Icon.download, function()
				self:viewReleases(mod:getRepo(), mod:isJava(), true)
			end)
		end
	end

	modDetails.cont
		:paneCons(function(desc: any)
			desc:center()
			desc:defaults():padTop(10):left()

			desc:add("@editor.name"):padRight(10):color(Color.gray):padTop(0)
			desc:row()
			desc:add(mod.meta.displayName):growX():wrap():padTop(2)
			desc:row()
			if mod.meta.author ~= nil then
				desc:add("@editor.author"):padRight(10):color(Color.gray)
				desc:row()
				desc:add(mod.meta.author):growX():wrap():padTop(2)
				desc:row()
			end
			if mod.meta.version ~= nil then
				desc:add("@mod.version"):padRight(10):color(Color.gray):top()
				desc:row()
				desc:add(mod.meta.version):growX():wrap():padTop(2)
				desc:row()
			end
			if mod.meta.description ~= nil then
				desc:add("@editor.description"):padRight(10):color(Color.gray):top()
				desc:row()
				desc:add(mod.meta.description):growX():wrap(true):padTop(2)
				desc:row()
			end

			local state = getStateDetails(mod)

			if state ~= nil then
				desc:add("@mod.disabled"):padTop(13):padBottom(-6):row()
				desc:add(state):growX():wrap():row()
			end
		end)
		:width(math.min(f32(Core.graphics:getWidth() / Scl.scl(1)), 600))

	local all = Seq.new()
	for _, contents in Vars.content:getContentMap() do
		for _, c in contents do
			if c.minfo.mod == mod and Obj.instanceOf(c, UnlockableContent) and not c:isHidden() then
				all:add(c)
			end
		end
	end
	if all:any() then
		modDetails.cont:row()
		modDetails.cont
			:button("@mods.viewcontent", Icon.book, function()
				local d = BaseDialog.new(mod.meta.displayName)
				d.cont
					:paneCons(function(cs: any)
						local i = 0
						for _, c in all do
							cs:button(TextureRegionDrawable.new(c.uiIcon), Styles.flati, Vars.iconMed, function()
								Vars.ui.content:show(c)
							end)
								:size(50)
								:with(function(im: any)
									local click = im:getClickListener()
									im:update(function()
										im:getImage().color:lerp(
											if not click:isOver() then Color.lightGray else Color.white,
											f32(f32(0.4) * Time.delta)
										)
									end)
								end)
								:tooltip(c.localizedName)

							i += 1
							local columns = Num.toInt(math.min(f32(Core.graphics:getWidth() / Scl.scl(110)), 14))
							if Num.imod(i, columns) == 0 then
								cs:row()
							end
						end
					end)
					:grow()
				d:addCloseButton()
				d:show()
				self.currentContent = d
			end)
			:size(300, 50)
			:pad(4)
	end

	modDetails:show()
end

-- Protected. Imports the zip that was downloaded.
function ModsDialog.handleMod(self: ModsDialog, repo: string, result: any, forceEnable: boolean)
	local ok, thrown = (pcall :: any)(function()
		local file = Vars.tmpDirectory:child(string.gsub(repo, "/", "") .. ".zip")
		local len = result:getContentLength()

		local stream = file:write(false)
		local copied, failure = (pcall :: any)(
			Streams.copyProgress,
			result:getResultAsStream(),
			stream,
			len,
			4096,
			function(p: number)
				if self.cancelledImport then
					error(Throwable.new("java.lang.RuntimeException", "cancelled"), 0)
				end
				if len > 0 then
					self.modImportProgress = p
				end
			end
		)
		stream:close()
		if not copied then
			error(failure, 0)
		end

		if self.cancelledImport then
			return
		end

		local mod = Vars.mods:importMod(file, forceEnable)
		mod:setRepo(repo)
		file:delete()
		Core.app:post(function()
			local same = self.withUpdates:toSeq():find(function(l: any): boolean
				return l:getRepo() == repo
			end)
			if same ~= nil then
				self.withUpdates:remove(same)
			end

			local shown, e = pcall(function()
				self:setup()
				Vars.ui.loadfrag:hide()
				if self.downloads ~= nil then
					self.downloads:hide()
				end
				if self.modDetails ~= nil then
					self.modDetails:hide()
				end
			end)
			if not shown then
				Vars.ui:showException(Throwable.of(e))
			end
		end)
	end)
	if not ok then
		if self.cancelledImport then
			return
		end
		self:showModError(Throwable.of(thrown))
	end
end

-- Protected.
function ModsDialog.importFail(self: ModsDialog, t: any)
	Core.app:post(function()
		self:showModError(t)
	end)
end

function ModsDialog.showModError(_self: ModsDialog, failure: any)
	local ui = Vars.ui
	ui.loadfrag:hide()

	local message = failure:getMessage()
	if
		failure.className == "java.lang.NoSuchMethodError"
		or Strings.getCauses(failure):containsBoolf(function(t: any): boolean
			local text = t:getMessage()
			return text ~= nil
				and (
					string.find(text, "trust anchor", 1, true) ~= nil
					or string.find(text, "SSL", 1, true) ~= nil
					or string.find(text, "protocol", 1, true) ~= nil
				)
		end)
	then
		ui:showErrorMessage("@feature.unsupported")
	elseif getmetatable(failure) == Http.HttpStatusException then
		ui:showErrorMessage(
			Core.bundle:format("connectfail", { Strings.capitalize(string.lower(failure.status.name)) })
		)
	elseif message ~= nil and string.find(string.lower(message), "writable dex", 1, true) ~= nil then
		ui:showException("@error.moddex", failure)
	else
		ui:showException(failure)
	end
end

function ModsDialog.viewReleases(self: ModsDialog, repo: string, isJava: boolean, reinstall: boolean)
	local load = BaseDialog.new("")
	load.cont:add("[accent]" .. Core.bundle:get("mods.browser.fetching"))
	load:show()
	Http.get(Vars.ghApi .. "/repos/" .. repo .. "/releases", function(res: any)
		local json = Jval.read(res:getResultAsString())
		local releases = json:asArray() :: any

		Core.app:post(function()
			load:hide()

			if releases.size == 0 then
				if reinstall and not isJava then
					self:githubImportMod(repo, isJava, nil, false)
				else
					Vars.ui:showInfo("@mods.browser.noreleases")
				end
			else
				self:showReleases(repo, isJava, reinstall, releases)
			end
		end)
	end, function(t: any)
		Core.app:post(function()
			self:showModError(t)
			load:hide()
		end)
	end)
end

-- viewReleases' dialog of the releases, a Seq of Jvals.
function ModsDialog.showReleases(self: ModsDialog, repo: string, isJava: boolean, reinstall: boolean, releases: any)
	local downloads = BaseDialog.new("@mods.browser.releases")
	self.downloads = downloads
	downloads.cont
		:paneCons(function(p: any)
			if reinstall and not isJava then
				p:table(Tex.whiteui:tint(Pal.darkestGray), function(t: any)
					t:add("@mods.browser.current"):top():left():growX():wrap():pad(5):padBottom(15)
					t:row()
					t:tableCons(function(b: any)
						b:defaults():size(150, 54):pad(2)
						b:button("@mods.github.open", Icon.link, function()
							Core.app:openURI("https://github.com/" .. repo)
						end)
						b:button("@mods.browser.add", Icon.download, function()
							self:githubImportMod(repo, isJava, nil, false)
						end)
					end):right()
				end)
					:margin(5)
					:growX()
					:pad(5)
				p:row()
			end

			for j = 0, releases.size - 1 do
				local release = releases:get(j)

				p
					:table(Tex.whiteui:tint(Pal.darkestGray), function(t: any)
						t:add(
							"[accent]"
								.. (release:getString("name") or "null")
								.. (if j == 0 then " " .. Core.bundle:get("mods.browser.latest") else "")
						)
							:top()
							:left()
							:growX()
							:wrap()
							:pad(5)
						t:row()
						local date =
							string.gsub(JavaString.substring(release:getString("published_at"), 0, 10), "%-", "/")
						t:add(date):top():left():growX():wrap():pad(5):color(Color.gray)
						t:row()
						t:tableCons(function(b: any)
							b:defaults():size(150, 54):pad(2)
							b:button("@mods.github.open-release", Icon.link, function()
								Core.app:openURI(release:getString("html_url"))
							end)
							b:button("@mods.browser.add", Icon.download, function()
								local id = string.match(release:getString("url"), "[^/]*$")
								self:githubImportMod(repo, isJava, id, true)
							end)
						end):right()
					end)
					:margin(5)
					:growX()
					:pad(5)

				if j < releases.size - 1 then
					p:row()
				end
			end
		end)
		:width(500)
		:scrollX(false)
		:fillY()
	downloads.buttons
		:button("@back", Icon.left, function()
			downloads:clear()
			downloads:hide()
		end)
		:size(150, 54)
		:pad(2)
	local function hide()
		downloads:hide()
	end
	downloads:keyDown(KeyCode.escape, hide)
	downloads:keyDown(KeyCode.back, hide)
	downloads:show()
end

-- githubImportMod(ModListing).
function ModsDialog.githubImportListing(self: ModsDialog, mod: any)
	local matchingRelease = mod:getMatchingRelease()
	self:githubImportMod(mod.repo, mod.hasJava, if matchingRelease == nil then nil else matchingRelease.id, true)
end

function ModsDialog.githubImportMod(self: ModsDialog, repo: string, isJava: boolean, ...: any)
	local release: string?, forceEnable: boolean = nil, false
	if select("#", ...) == 1 then
		forceEnable = ...
	else
		release, forceEnable = ...
	end

	local loadfrag = Vars.ui.loadfrag
	self.modImportProgress = 0
	self.cancelledImport = false
	loadfrag:show(Core.bundle:format("mods.downloading", { repo }))
	loadfrag:setProgress(function(): number
		return self.modImportProgress
	end)
	loadfrag:setButton(function()
		Vars.ui.loadfrag:hide()
		self.cancelledImport = true
	end)

	if isJava then
		self:githubImportJavaMod(repo, release, forceEnable)
	else
		Http.get(Vars.ghApi .. "/repos/" .. repo, function(res: any)
			if self.cancelledImport then
				return
			end
			local json = Jval.read(res:getResultAsString())
			local mainBranch = json:getString("default_branch")
			local language = json:getString("language", "<none>")

			--this is a crude heuristic for class mods; only required for direct github import
			--TODO make a more reliable way to distinguish java mod repos
			if language == "Java" or language == "Kotlin" or language == "Groovy" or language == "Scala" then
				self:githubImportJavaMod(repo, release, forceEnable)
			else
				self:githubImportBranch(mainBranch, repo, release, forceEnable)
			end
		end, function(t: any)
			self:importFail(t)
		end)
	end
end

function ModsDialog.githubImportJavaMod(self: ModsDialog, repo: string, release: string?, forceEnable: boolean)
	local function importFail(t: any)
		self:importFail(t)
	end
	--grab latest release
	Http.get(Vars.ghApi .. "/repos/" .. repo .. "/releases/" .. (release or "latest"), function(res: any)
		if self.cancelledImport then
			return
		end
		local json = Jval.read(res:getResultAsString())
		local assets = (json:get("assets") :: any):asArray()

		local function isJar(j: any): boolean
			return string.sub(j:getString("name"), -4) == ".jar"
		end
		--prioritize dexed jar, as that's what Sonnicon's mod template outputs
		local dexedAsset = assets:find(function(j: any): boolean
			return string.sub(j:getString("name"), 1, 5) == "dexed" and isJar(j)
		end)
		local asset = if dexedAsset == nil then assets:find(isJar) else dexedAsset

		if asset ~= nil then
			--grab actual file
			local url = asset:getString("browser_download_url")

			Http.get(url, function(result: any)
				if self.cancelledImport then
					return
				end
				self:handleMod(repo, result, forceEnable)
			end, importFail)
		else
			error(
				Throwable.new(
					"arc.util.ArcRuntimeException",
					"No JAR file found in releases. Make sure you have a valid jar file in the mod's latest Github Release."
				),
				0
			)
		end
	end, importFail)
end

function ModsDialog.githubImportBranch(
	self: ModsDialog,
	branch: string,
	repo: string,
	release: string?,
	forceEnable: boolean
)
	local function importFail(t: any)
		self:importFail(t)
	end
	local function import(result: any)
		if self.cancelledImport then
			return
		end
		self:handleMod(repo, result, forceEnable)
	end
	-- What a request for a zip brings: the zip, or where it is.
	local function follow(loc: any)
		if self.cancelledImport then
			return
		end
		local location = loc:getHeader("Location")
		if location ~= nil then
			Http.get(location, import, importFail)
		else
			self:handleMod(repo, loc, forceEnable)
		end
	end

	if release ~= nil then
		Http.get(Vars.ghApi .. "/repos/" .. repo .. "/releases/" .. release, function(res: any)
			if self.cancelledImport then
				return
			end
			local zipUrl = Jval.read(res:getResultAsString()):getString("zipball_url") :: string
			Http.get(zipUrl, follow, importFail)
		end)
	else
		Http.get(Vars.ghApi .. "/repos/" .. repo .. "/zipball/" .. branch, follow, importFail)
	end
end

local function parsed(major: number, minor: number): { number }?
	if major == MIN_INT or minor == MIN_INT then
		return nil
	end
	return { major, minor }
end

-- {major, minor} parsed from a leading/trailing "[v{major}]" or "[v{major}.{minor}]" tag, or nil if none is found at
-- either end (or the numbers are unparseable).
function ModsDialog.parseVersionTag(str: string?): { number }?
	if str == nil then
		return nil
	end

	local from = 1
	while true do
		local first, last, major, rest = (string.find :: any)(str, "%[[vb](%d+)(%.?%d*)%]", from)
		if first == nil then
			return nil
		end
		if rest == "." then
			from = first + 1
			continue
		end
		if first == 1 or last == #str then
			local number = Strings.parseInt(major)
			--any major version below 15 is likely a major-version tag like [v7] and should be ignored
			if number < 15 then
				return nil
			end
			return parsed(number, if rest ~= "" then Strings.parseInt(string.sub(rest, 2)) else 0)
		end
		from = last + 1
	end
end

function ModsDialog.parseVersion(str: string?): { number }?
	if str == nil or str == "" then
		return nil
	end

	local dot = string.find(str, ".", 1, true)
	local majorStr = if dot == nil then str else string.sub(str, 1, dot - 1)
	local minorStr = if dot == nil then nil else string.sub(str, dot + 1)

	if majorStr == "" or (minorStr ~= nil and (minorStr == "" or string.find(minorStr, ".", 1, true) ~= nil)) then
		return nil
	end

	return parsed(Strings.parseInt(majorStr), if minorStr ~= nil then Strings.parseInt(minorStr) else 0)
end

-- Whether the specified release name and its tags match the current game build (e.g. "Bingus Mod [v160]" should only match
-- build 160).
function ModsDialog.matchesGameVersionString(releaseTitle: string?): boolean
	return ModsDialog.matchesGameVersion(ModsDialog.parseVersionTag(releaseTitle))
end

function ModsDialog.matchesGameVersion(tag: { number }?): boolean
	--version not specified, matches anything.
	if tag == nil then
		return true
	end
	--must match exactly; custom builds (-1) do not match.
	--for revisions, either match if the revision is unspecified (v160 -> matches ALL 160.x builds), OR, if it is specified, match the exact version (the mod author must have had a good reason for it)
	return Version.build == tag[1] and (tag[2] == 0 or Version.revision == tag[2])
end

Class.define(ModsDialog, {
	name = "mindustry.ui.dialogs.ModsDialog",
	kind = "class",
	super = "mindustry.ui.dialogs.BaseDialog",
	opaque = true,
})

return table.freeze(ModsDialog) :: any
