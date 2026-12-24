--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/ui/dialogs/SchematicsDialog.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: SchematicInfoDialog.show(schem) is showSchematic, checkTags takes a schematic or nothing, and SchematicImage's scaling is scalingField; a host can limit how many schematics the player keeps (Schematics.whenRoom); the cards' columns and the tags' rows are counted by what the scene's margins leave.

-- The player's schematics: their pictures, their tags, what is searched for, and what goes in and out as a file or as
-- text. SchematicImage is a schematic's picture, and SchematicInfoDialog says what one needs.
local Align = require("../../arc/util/Align")
local BaseDialog = require("./BaseDialog")
local Binding = require("../../input/Binding")
local Button = require("../../arc/scene/ui/Button")
local Class = require("../../java/Class")
local Color = require("../../arc/graphics/Color")
local Core = require("../../arc/Core")
local Dialog = require("../../arc/scene/ui/Dialog")
local Draw = require("../../arc/graphics/g2d/Draw")
local Elem = require("../../arc/scene/utils/Elem")
local FileChooser = require("../FileChooser")
local Icon = require("../../gen/Icon")
local Iconc = require("../../gen/Iconc")
local Image = require("../../arc/scene/ui/Image")
local JavaString = require("../../java/JavaString")
local KeyCode = require("../../arc/input/KeyCode")
local Lines = require("../../arc/graphics/g2d/Lines")
local Mathf = require("../../arc/math/Mathf")
local Num = require("../../java/Num")
local Obj = require("../../java/Obj")
local ObjectSet = require("../../arc/struct/ObjectSet")
local Pal = require("../../graphics/Pal")
local Room = require("../Room")
local Scaling = require("../../arc/util/Scaling")
local Schematics = require("../../game/Schematics")
local Scl = require("../../arc/scene/ui/layout/Scl")
local Seq = require("../../arc/struct/Seq")
local Strings = require("../../arc/util/Strings")
local Styles = require("../Styles")
local Table = require("../../arc/scene/ui/layout/Table")
local Tex = require("../../gen/Tex")
local TextField = require("../../arc/scene/ui/TextField")
local Texture = require("../../arc/graphics/Texture")
local TextureRegion = require("../../arc/graphics/g2d/TextureRegion")
local TextureRegionDrawable = require("../../arc/scene/style/TextureRegionDrawable")
local Throwable = require("../../java/Throwable")
local Vars = require("../../Vars")

local f32 = Num.f32

local tagh = 42

-- A schematic's picture, which is made once it's drawn.
local SchematicImage: any = setmetatable({}, Image)
SchematicImage.__index = SchematicImage
SchematicImage.__newindex = (Image :: any).__newindex

local function setPreview(self: any)
	self.lastTexture = (Vars :: any).schematics:getPreview(self.schematic)
	self:setDrawable(TextureRegionDrawable.new(TextureRegion.new(self.lastTexture)))
	self:setScaling(Scaling.fit)
end

function SchematicImage.construct(self: any, s: any)
	(Image :: any).construct(self, Tex.clear)
	self.scalingField = 16
	self.thickness = 4
	self.borderColor = Pal.gray
	self.lastTexture = nil
	self.set = false

	self:setScaling(Scaling.fit)
	self.schematic = s

	if (Vars :: any).schematics:hasPreview(s) then
		setPreview(self)
		self.set = true
	end
end

function SchematicImage.new(s: any): any
	local self = setmetatable({}, SchematicImage)
	SchematicImage.construct(self, s)
	return self
end

function SchematicImage.draw(self: any)
	local holder = self.parent.parent
	local checked = Obj.instanceOf(holder, Button) and holder:isOver()

	local wasSet = self.set
	if not self.set then
		Core.app:post(function()
			setPreview(self)
		end)
		self.set = true
	elseif self.lastTexture ~= nil and self.lastTexture:isDisposed() then
		self.set = false
		wasSet = false
	end

	local x, y, width, height = self.x, self.y, self.width, self.height
	local centerX, centerY = f32(x + f32(width / 2)), f32(y + f32(height / 2))
	local background = Core.assets:get("sprites/schematic-background.png", Texture)
	local region = Draw.wrap(background)
	local xr = f32(width / self.scalingField)
	local yr = f32(height / self.scalingField)
	region:setU2(xr)
	region:setV2(yr)
	Draw.color()
	Draw.alpha(self.parentAlpha)
	Draw.rect(region, centerX, centerY, width, height)

	if wasSet then
		(Image :: any).draw(self)
	else
		Draw.rect(Icon.refresh:getRegion(), centerX, centerY, f32(width / 4), f32(height / 4))
	end

	Draw.color(if checked then Pal.accent else self.borderColor)
	Draw.alpha(self.parentAlpha)
	Lines.stroke(Scl.scl(self.thickness))
	Lines.rect(x, y, width, height)
	Draw.reset()
end

Class.define(SchematicImage, {
	name = "mindustry.ui.dialogs.SchematicsDialog$SchematicImage",
	kind = "class",
	super = "arc.scene.ui.Image",
	opaque = true,
})

-- What a schematic is made of. outer is the SchematicsDialog.
local SchematicInfoDialog: any = setmetatable({}, BaseDialog)
SchematicInfoDialog.__index = SchematicInfoDialog
SchematicInfoDialog.__newindex = (BaseDialog :: any).__newindex

function SchematicInfoDialog.new(outer: any): any
	local self: any = setmetatable({}, SchematicInfoDialog);
	(BaseDialog :: any).construct(self, "")
	self.outer = outer
	self:setFillParent(true)
	self:addCloseListener()
	return self
end

-- What a stack of items needs, and what the core has of it.
local function stackText(s: any): string
	local core = Vars.player:core()
	if core == nil or Vars.state:isMenu() or Vars.state.rules.infiniteResources or core.items:has(s.item, s.amount) then
		return `[lightgray]{s.amount}`
	end
	local color = if core.items:has(s.item, s.amount) then "[lightgray]" else "[scarlet]"
	return `{color}{math.min(core.items:get(s.item), s.amount)}[lightgray]/{s.amount}`
end

function SchematicInfoDialog.showSchematic(self: any, schem: any)
	local outer, cont, buttons = self.outer, self.cont, self.buttons
	cont:clear()
	self.title:setText("[[" .. Core.bundle:get("schematic") .. "] " .. schem:name())

	local inner = Table.new()

	inner
		:add(Core.bundle:format("schematic.info", { schem.width, schem.height, schem.tiles.size }))
		:color(Color.lightGray)
		:row()
	inner
		:tableCons(function(tags: any)
			outer:buildTags(schem, tags)
		end)
		:fillX()
		:pad(6)
		:row()
	inner:add(SchematicImage.new(schem)):maxSize(800):row()

	local arr = schem:requirements()
	inner
		:tableCons(function(r: any)
			local i = 0
			for _, s in arr do
				r:image(s.item.uiIcon):left():size(Vars.iconMed)
				r:label(function(): string
					return stackText(s)
				end)
					:padLeft(2)
					:left()
					:padRight(4)

				i += 1
				if i % 4 == 0 then
					r:row()
				end
			end
		end)
		:pad(6)
		:row()
	local cons, prod = f32(schem:powerConsumption() * 60), f32(schem:powerProduction() * 60)
	if not Mathf.zero(cons) or not Mathf.zero(prod) then
		inner
			:tableCons(function(t: any)
				if not Mathf.zero(prod) then
					t:image(Icon.powerSmall):color(Pal.powerLight):padRight(3)
					t:add("+" .. Strings.autoFixed(prod, 2)):color(Pal.powerLight):left()

					if not Mathf.zero(cons) then
						t:add():width(15)
					end
				end

				if not Mathf.zero(cons) then
					t:image(Icon.powerSmall):color(Pal.remove):padRight(3)
					t:add("-" .. Strings.autoFixed(cons, 2)):color(Pal.remove):left()
				end
			end)
			:row()
	end

	if schem:description() ~= "" then
		inner
			:add("[lightgray]" .. schem:description())
			:wrap()
			:padTop(20)
			:growX()
			:maxWidth(500)
			:padLeft(8)
			:padRight(8)
			:row()
	end

	cont:paneCons(function(p: any)
		p:add(inner):growX()
	end)
		:grow()
		:scrollX(false)
		:scrollY(true)

	buttons:clearChildren()
	buttons:defaults():size(if Core.graphics:isPortrait() then 150 else 210, 64)
	buttons:button("@back", Icon.left, function()
		self:hide()
	end)
	buttons:button("@editor.export", Icon.upload, function()
		outer:showExport(schem)
	end)
	buttons:button("@edit", Icon.edit, function()
		outer:showEdit(schem)
	end)

	self:show()
end

Class.define(SchematicInfoDialog, {
	name = "mindustry.ui.dialogs.SchematicsDialog$SchematicInfoDialog",
	kind = "class",
	super = "mindustry.ui.dialogs.BaseDialog",
	opaque = true,
})

local SchematicsDialog: any = setmetatable({}, BaseDialog)
SchematicsDialog.__index = SchematicsDialog
SchematicsDialog.__newindex = (BaseDialog :: any).__newindex

SchematicsDialog.SchematicImage = SchematicImage
SchematicsDialog.SchematicInfoDialog = SchematicInfoDialog

export type SchematicsDialog = any

function SchematicsDialog.construct(self: any)
	BaseDialog.construct(self, "@schematics")
	self.info = SchematicInfoDialog.new(self)
	self.firstSchematic = nil
	self.search = ""
	self.rebuildPane = function() end
	self.rebuildTags = function() end
	self.selectedTags = Seq.new()
	self.checkedTags = false

	self.tags = Core.settings:getJson("schematic-tags", Seq, "java.lang.String", Seq.new)

	local searchField = TextField.new()
	self.searchField = searchField
	searchField:changed(function()
		self.search = searchField:getText()
		self.rebuildPane()
	end)

	searchField:setMessageText("@schematic.search")
	searchField:clicked(KeyCode.mouseRight, function()
		if self.search ~= "" then
			self.search = ""
			searchField:clearText()
			self.rebuildPane()
		end
	end)

	self.shouldPause = true
	self:addCloseButton()
	self.buttons:button("@schematic.import", Icon.download, function()
		self:showImport()
	end)
	self:makeButtonOverlay()
	self:shown(function()
		self.search = ""
		searchField:setText("")
		self:setup()
	end)
	self:onResize(function()
		self:setup()
	end)
end

function SchematicsDialog.new(): SchematicsDialog
	local self = setmetatable({}, SchematicsDialog)
	SchematicsDialog.construct(self)
	return self
end

-- A text in lower case, without the symbols that a search ignores.
local function plain(text: string): string
	return (string.gsub(JavaString.toLowerCase(text), "[`~!@#$%%^&*()%-_=+{}|;:'\",<.>/?]", ""))
end

-- Places a schematic, if they're allowed here.
local function use(self: any, s: any)
	if not Vars.state.rules.schematicsAllowed then
		Vars.ui:showInfo("@schematic.disabled")
	else
		Vars.control.input:useSchematic(s)
		self:hide()
	end
end

-- Runs go if the player may change a schematic, or keep so many more (Schematics.whenRoom).
local function whenRoom(adds: number, go: () -> (), otherwise: (() -> ())?)
	(Vars :: any).schematics:whenRoom(adds, go, otherwise)
end

-- The buttons above a schematic's picture.
local function actions(self: any, buttons: any, s: any)
	buttons:left()
	buttons:defaults():size(50)

	local style = Styles.emptyi

	buttons
		:button(Icon.info, style, function()
			self:showInfo(s)
		end)
		:tooltip("@info.title")
	buttons
		:button(Icon.upload, style, function()
			self:showExport(s)
		end)
		:tooltip("@editor.export")
	buttons
		:button(Icon.pencil, style, function()
			self:showEdit(s)
		end)
		:tooltip("@schematic.edit")

	if s:hasSteamID() then
		buttons
			:button(Icon.link, style, function()
				(Vars :: any).platform:viewListing(s)
			end)
			:tooltip("@view.workshop")
	else
		buttons
			:button(Icon.trash, style, function()
				if s.mod ~= nil then
					Vars.ui:showInfo(Core.bundle:format("mod.item.remove", { s.mod.meta.displayName }))
				else
					Vars.ui:showConfirm("@confirm", "@schematic.delete.confirm", function()
						(Vars :: any).schematics:remove(s)
						self.rebuildPane()
					end)
				end
			end)
			:tooltip("@save.delete")
	end
end

-- A schematic's button, with its picture and its name.
local function schematicButton(self: any, t: any, s: any)
	local sel: any = nil
	sel = t:buttonCons(function(b: any)
		b:top()
		b:margin(0)
		b:tableCons(function(buttons: any)
			actions(self, buttons, s)
		end)
			:growX()
			:height(50)
		b:row()
		b:stack({
			SchematicImage.new(s):setScaling(Scaling.fit),
			Table.new(function(n: any)
				n:top()
				n:table(Styles.black3, function(c: any)
					local label = c:add(s:name())
						:style(Styles.outlineLabel)
						:color(Color.white)
						:top()
						:growX()
						:maxWidth(200 - 8)
						:get()
					label:setEllipsisBool(true)
					label:setAlignment(Align.center)
				end)
					:growX()
					:margin(1)
					:pad(4)
					:maxWidth(Scl.scl(200 - 8))
					:padBottom(0)
			end),
		}):size(200)
	end, function()
		if sel:childrenPressed() then
			return
		end
		if Vars.state:isMenu() then
			self:showInfo(s)
		else
			use(self, s)
		end
	end)
		:pad(4)
		:style(Styles.flati)
		:get()

	sel:getStyle().up = Tex.pane
end

function SchematicsDialog.setup(self: SchematicsDialog)
	if not self.checkedTags then
		self:checkTags()
		self.checkedTags = true
	end

	local cont, searchField, selectedTags = self.cont, self.searchField, self.selectedTags
	cont:top()
	cont:clear()

	cont:tableCons(function(s: any)
		s:left()
		s:image(Icon.zoom)
		s:add(searchField):growX()
		local room = Schematics.room
		if room ~= nil then
			--where a host limits them: how many there are, of how many there may be
			s:label(function(): string
				local count, most = room:count(), room:limit()
				if most == nil then
					return ""
				end
				return `{if count < most then "[lightgray]" else "[scarlet]"}{count}[lightgray]/{most}`
			end):padLeft(8)
		end
	end)
		:fillX()
		:padBottom(4)

	cont:row()

	cont:tableCons(function(into: any)
		into:left()
		into:add("@schematic.tags"):padRight(4)

		--tags (no scroll pane visible)
		into:paneCons(Styles.noBarPane, function(t: any)
			self.rebuildTags = function()
				t:clearChildren()
				t:left()

				t:defaults():pad(2):height(tagh)
				for _, tag in self.tags do
					t:button(tag, Styles.togglet, function()
						if selectedTags:contains(tag) then
							selectedTags:remove(tag)
						else
							selectedTags:add(tag)
						end
						self.rebuildPane()
					end)
						:checked(selectedTags:contains(tag))
						:with(function(c: any)
							c:getLabel():setWrap(false)
						end)
				end
			end
			self.rebuildTags()
		end)
			:fillX()
			:height(tagh)
			:scrollY(false)

		into:button(Icon.pencilSmall, function()
			self:showAllTags()
		end)
			:size(tagh)
			:pad(2)
			:tooltip("@schematic.edittags")
	end)
		:height(tagh)
		:fillX()

	cont:row()

	cont:paneCons(function(t: any)
		t:top()

		t:update(function()
			if
				Core.input:keyTap(Binding.chat)
				and Core.scene:getKeyboardFocus() == searchField
				and self.firstSchematic ~= nil
			then
				use(self, self.firstSchematic)
			end
		end)

		self.rebuildPane = function()
			local cols = math.max(Num.toInt(f32(Room.width() / Scl.scl(230))), 1)

			t:clear()
			local i = 0
			local searchString = plain(self.search)

			self.firstSchematic = nil

			for _, s in (Vars :: any).schematics:all() do
				--make sure *tags* fit
				if selectedTags:any() and not s.labels:containsAll(selectedTags) then
					continue
				end
				--make sure search fits
				if self.search ~= "" and string.find(plain(s:name()), searchString, 1, true) == nil then
					continue
				end
				if self.firstSchematic == nil then
					self.firstSchematic = s
				end

				schematicButton(self, t, s)

				i += 1
				if i % cols == 0 then
					t:row()
				end
			end

			if self.firstSchematic == nil then
				if searchString ~= "" or selectedTags:any() then
					t:add("@none.found")
				else
					t:add("@none"):color(Color.lightGray)
				end
			end
		end

		self.rebuildPane()
	end)
		:grow()
		:scrollX(false)
end

function SchematicsDialog.showInfo(self: SchematicsDialog, schematic: any)
	self.info:showSchematic(schematic)
end

function SchematicsDialog.showImport(self: SchematicsDialog)
	local dialog = BaseDialog.new("@editor.import")
	dialog.cont:paneCons(function(p: any)
		p:margin(10)
		p:table(Tex.button, function(t: any)
			local ui, schematics = Vars.ui, (Vars :: any).schematics
			local style = Styles.flatt
			t:defaults():size(280, 60):left()
			t:row()
			t:button("@load.clipboard", Icon.copy, style, function()
				dialog:hide()
				local function try(run: () -> ())
					local ok, thrown: any = pcall(run :: () -> any)
					if not ok then
						ui:showException(Throwable.of(thrown))
					end
				end
				try(function()
					local s = Schematics.readBase64(Core.app:getClipboardText())
					s:removeSteamID()
					whenRoom(1, function()
						try(function()
							schematics:add(s)
							self:setup()
							ui:showInfoFade("@schematic.saved")
							self:checkTags(s)
							self:showInfo(s)
						end)
					end)
				end)
			end)
				:marginLeft(12)
				:disabledBoolf(function(_b: any): boolean
					local text = Core.app:getClipboardText()
					return text == nil or string.sub(text, 1, #Vars.schematicBaseStart) ~= Vars.schematicBaseStart
				end)
			t:row()
			t:button("@import.file", Icon.download, style, function()
				FileChooser.open({ Vars.schematicExtension }):submitMulti(function(files: { any })
					dialog:hide()

					local last: any = nil

					local function finish()
						if last ~= nil then
							self:showInfo(last)
						end

						self:setup()
					end

					--one after another, up to the first that there is no room for
					local function take(i: number)
						local file = files[i]
						if file == nil then
							finish()
							return
						end
						whenRoom(1, function()
							local ok, thrown = pcall(function()
								local s = Schematics.read(file)
								s:removeSteamID()
								schematics:add(s)
								self:checkTags(s)
								last = s
							end)
							if not ok then
								ui:showException(Throwable.of(thrown))
							end
							take(i + 1)
						end, finish)
					end
					take(1)
				end)
			end):marginLeft(12)
			t:row()
			if (Vars :: any).steam then
				t:button("@workshop.browse", Icon.book, style, function()
					dialog:hide();
					(Vars :: any).platform:openWorkshop()
				end):marginLeft(12)
			end
		end)
	end)

	dialog:addCloseButton()
	dialog:show()
end

function SchematicsDialog.importAndShow(self: SchematicsDialog, file: any)
	whenRoom(1, function()
		local ok, thrown = pcall(function()
			local s = Schematics.read(file)
			s:removeSteamID();
			(Vars :: any).schematics:add(s)
			self:checkTags(s)

			self:setup()
			self:showInfo(s)
		end)
		if not ok then
			Vars.ui:showException(Throwable.of(thrown))
		end
	end)
end

function SchematicsDialog.showExport(_self: SchematicsDialog, s: any)
	local dialog = BaseDialog.new("@editor.export")
	dialog.cont:paneCons(function(p: any)
		p:margin(10)
		p:table(Tex.button, function(t: any)
			local style = Styles.flatt
			t:defaults():size(280, 60):left()
			if (Vars :: any).steam and not s:hasSteamID() then
				t:button("@workshop.share", Icon.book, style, function()
					(Vars :: any).platform:publish(s)
				end):marginLeft(12)
				t:row()
				dialog:hide()
			end
			t:button("@copy.clipboard", Icon.copy, style, function()
				dialog:hide()
				Vars.ui:showInfoFade("@copied")
				Core.app:setClipboardText((Vars :: any).schematics:writeBase64(s))
			end):marginLeft(12)
			t:row()
			t:button("@export.file", Icon.export, style, function()
				dialog:hide()
				FileChooser.export(s:name(), Vars.schematicExtension, function(file: any)
					Schematics.write(s, file)
				end)
			end):marginLeft(12)
		end)
	end)

	dialog:addCloseButton()
	dialog:show()
end

local function showEdit(self: any, s: any)
	local dialog = BaseDialog.new("@schematic.edit")
	local cont, buttons = dialog.cont, dialog.buttons
	dialog:setFillParent(true)
	dialog:addCloseListener()

	cont:margin(30)

	cont:add("@schematic.tags"):padRight(6)
	cont:tableCons(function(tags: any)
		self:buildTags(s, tags, false)
	end)
		:maxWidth(400)
		:fillX()
		:left()
		:row()

	cont:margin(30):add("@name"):padRight(6)
	local nameField = cont:field(s:name(), nil):size(400, 55):left():get()

	cont:row()

	cont:margin(30):add("@editor.description"):padRight(6)
	local descField = cont:area(s:description(), Styles.areaField, function(_t: string) end):size(400, 140):left():get()

	local function accept()
		whenRoom(0, function()
			s.tags:put("name", nameField:getText())
			s.tags:put("description", descField:getText())
			s:save()
			dialog:hide()
			self.rebuildPane()
		end)
	end

	buttons:defaults():size(210, 64):pad(4)
	buttons:button("@ok", Icon.ok, accept):disabledBoolf(function(_b: any): boolean
		return nameField:getText() == ""
	end)
	buttons:button("@cancel", Icon.cancel, function()
		dialog:hide()
	end)

	dialog:keyDown(KeyCode.enter, function()
		if nameField:getText() ~= "" and Core.scene:getKeyboardFocus() ~= descField then
			accept()
		end
	end)
	dialog:show()
end

function SchematicsDialog.showEdit(self: SchematicsDialog, s: any)
	whenRoom(0, function()
		showEdit(self, s)
	end)
end

-- checkTags(): adds all new tags to the global list of tags. checkTags(s): adds any new tags found to it.
function SchematicsDialog.checkTags(self: SchematicsDialog, s: any?)
	local tags = self.tags
	if s == nil then
		--alternatively, unknown tags could be discarded on import?
		local encountered = ObjectSet.new()
		encountered:addAll(tags)
		for _, schem in (Vars :: any).schematics:all() do
			for _, tag in schem.labels do
				if encountered:add(tag) then
					tags:add(tag)
				end
			end
		end
		return
	end

	--TODO remove tags from it instead?
	local any = false
	for _, tag in (s :: any).labels do
		if not tags:contains(tag) then
			tags:add(tag)
			any = true
		end
	end
	if any then
		self.rebuildTags()
	end
end

function SchematicsDialog.tagsChanged(self: SchematicsDialog)
	self.rebuildTags()
	if self.selectedTags:any() then
		self.rebuildPane()
	end

	Core.settings:putJson("schematic-tags", "java.lang.String", self.tags)
end

-- done runs once the schematic has the tag, or has it no more.
function SchematicsDialog.addTag(self: SchematicsDialog, s: any, tag: string, done: (() -> ())?)
	whenRoom(0, function()
		s.labels:add(tag)
		s:save()
		self:tagsChanged()
		if done ~= nil then
			done()
		end
	end)
end

function SchematicsDialog.removeTag(self: SchematicsDialog, s: any, tag: string, done: (() -> ())?)
	whenRoom(0, function()
		s.labels:remove(tag)
		s:save()
		self:tagsChanged()
		if done ~= nil then
			done()
		end
	end)
end

--shows a dialog for creating a new tag
function SchematicsDialog.showNewTag(self: SchematicsDialog, result: (string) -> ())
	Vars.ui:showTextInput("@schematic.addtag", "", "", function(out: string)
		if self.tags:contains(out) then
			Vars.ui:showInfo("@schematic.tagexists")
		else
			self.tags:add(out)
			self:tagsChanged()
			result(out)
		end
	end)
end

function SchematicsDialog.showNewIconTag(self: SchematicsDialog, cons: (string) -> ())
	local dialog = Dialog.new()
	dialog:closeOnBack()
	dialog:setFillParent(true)

	local tags = self.tags
	local function chosen(out: string)
		tags:add(out)
		self:tagsChanged()
		cons(out)
		dialog:hide()
	end

	--TODO: use IconSelectDialog
	dialog.cont
		:paneCons(function(t: any)
			dialog:resized(true, function()
				t:clearChildren()
				t:marginRight(19):marginLeft(12)
				t:defaults():size(48)

				local cols = Num.toInt(math.min(20, f32(Core.graphics:getWidth() / Scl.scl(52))))

				local i = 0
				for _, icon in Vars.accessibleIcons do
					local out = utf8.char(Iconc.codes[icon])
					if tags:contains(out) then
						continue
					end

					t:button(Icon.icons:get(icon), Styles.flati, Vars.iconMed, function()
						chosen(out)
					end)

					i += 1
					if Num.imod(i, cols) == 0 then
						t:row()
					end
				end

				for _, ctype in Vars.defaultContentIcons do
					local all = Vars.content:getBy(ctype):select(function(u: any): boolean
						return not u:isHidden() and u:unlockedNow() and u:hasEmoji()
					end)

					t:row()
					if all:count(function(u: any): boolean
						return not tags:contains(u:emoji())
					end) > 0 then
						t:image():colspan(cols):growX():width(-math.huge):height(3):color(Pal.accent)
					end
					t:row()

					i = 0
					for _, u in all do
						if tags:contains(u:emoji()) then
							continue
						end
						t:button(TextureRegionDrawable.new(u.uiIcon), Styles.flati, Vars.iconMed, function()
							chosen(u:emoji())
						end):tooltip(u.localizedName)

						i += 1
						if Num.imod(i, cols) == 0 then
							t:row()
						end
					end
				end
			end)
		end)
		:scrollX(false)
	dialog.buttons
		:button("@back", Icon.left, function()
			dialog:hide()
		end)
		:size(210, 64)
	dialog:show()
end

-- Runs go if every schematic that has tags may change. None may have any.
local function whenTagsRoom(go: () -> ())
	local any = (Vars :: any).schematics:all():containsBoolf(function(s: any): boolean
		return s.labels:any()
	end)
	if any then
		whenRoom(0, go)
	else
		go()
	end
end

-- Renames a tag, in every schematic too.
local function renameTag(self: any, tag: string, rebuild: () -> ())
	local ui, tags = Vars.ui, self.tags
	ui:showTextInput("@schematic.renametag", "@name", tag, function(result: string)
		--same tag, nothing was renamed
		if result == tag then
			return
		end

		if tags:contains(result) then
			ui:showInfo("@schematic.tagexists")
		else
			whenTagsRoom(function()
				for _, s in (Vars :: any).schematics:all() do
					if s.labels:any() then
						s.labels:replace(tag, result)
						s:save()
					end
				end
				self.selectedTags:replace(tag, result)
				tags:replace(tag, result)
				self:tagsChanged()
				rebuild()
			end)
		end
	end)
end

-- Deletes a tag, from every schematic too.
local function deleteTag(self: any, tag: string, rebuild: () -> ())
	Vars.ui:showConfirm("@schematic.tagdelconfirm", function()
		whenTagsRoom(function()
			for _, s in (Vars :: any).schematics:all() do
				if s.labels:any() then
					s.labels:remove(tag)
					s:save()
				end
			end
			self.selectedTags:remove(tag)
			self.tags:remove(tag)
			self:tagsChanged()
			self.rebuildPane()
			rebuild()
		end)
	end)
end

-- A tag in the list of all of them: moved, picked, renamed or deleted.
local function tagEntry(self: any, dialog: any, tag: string, rebuild: () -> ()): any
	local tags = self.tags
	local si = 40

	return Table.new(Tex.whiteui, function(n: any)
		n:setColor(Pal.gray)
		n:margin(5)

		n:tableCons(function(move: any)
			--move up
			move:button(Icon.upOpen, Styles.emptyi, function()
				local idx = tags:indexOf(tag)
				if idx > 0 then
					tags:swap(idx, idx - 1)
					self:tagsChanged()
					rebuild()
				end
			end)
				:size(si)
				:tooltip("@editor.moveup")
				:row()
			--move down
			move:button(Icon.downOpen, Styles.emptyi, function()
				local idx = tags:indexOf(tag)
				if idx < tags.size - 1 then
					tags:swap(idx, idx + 1)
					self:tagsChanged()
					rebuild()
				end
			end)
				:size(si)
				:tooltip("@editor.movedown")
		end):fillY()

		n:tableCons(function(t: any)
			t:add(tag):left():row()
			local tagged = (Vars :: any).schematics:all():count(function(s: any): boolean
				return s.labels:contains(tag)
			end)
			t:add(Core.bundle:format("schematic.tagged", { tagged }))
				:left()
				:update(function(b: any)
					b:setColor(if b:hasMouse() then Pal.accent else Color.lightGray)
				end)
				:get()
				:clicked(function()
					dialog:hide()
					self.selectedTags:clear()
					self.selectedTags:add(tag)
					self.rebuildTags()
					self.rebuildPane()
				end)
		end)
			:growX()
			:fillY()

		n:tableCons(function(b: any)
			b:margin(2)

			--rename tag
			b:button(Icon.pencil, Styles.emptyi, function()
				renameTag(self, tag, rebuild)
			end)
				:size(si)
				:tooltip("@schematic.renametag")
				:row()
			--delete tag
			b:button(Icon.trash, Styles.emptyi, function()
				deleteTag(self, tag, rebuild)
			end)
				:size(si)
				:tooltip("@save.delete")
		end):fillY()
	end)
end

function SchematicsDialog.showAllTags(self: SchematicsDialog)
	local dialog = BaseDialog.new("@schematic.edittags")
	dialog:addCloseButton()
	dialog.cont
		:paneCons(function(p: any)
			local function rebuild()
				p:clearChildren()
				p:margin(12):defaults():fillX():left()

				local sum = 0
				local current = Table.new():left()

				for _, tag in self.tags do
					local next = tagEntry(self, dialog, tag, rebuild)

					next:pack()
					local w = f32(next:getWidth() + Scl.scl(9))

					if f32(f32(w * 2) + sum) >= f32(Room.width() * f32(0.9)) then
						p:add(current):row()
						current = Table.new()
						current:left()
						sum = 0
					end

					current:add(next):minWidth(210):pad(4)

					sum = f32(sum + w)
				end

				if sum > 0 then
					p:add(current):row()
				end

				p:tableCons(function(t: any)
					t:left():defaults():fillX():height(tagh):pad(2)

					t:button("@schematic.texttag", Icon.add, function()
						self:showNewTag(function(_res: string)
							rebuild()
						end)
					end)
						:wrapLabel(false)
						:get()
						:getLabelCell()
						:padLeft(5)
					t:button("@schematic.icontag", Icon.add, function()
						self:showNewIconTag(function(_res: string)
							rebuild()
						end)
					end)
						:wrapLabel(false)
						:get()
						:getLabelCell()
						:padLeft(5)
				end)
			end

			self:resized(true, rebuild)
		end)
		:scrollX(false)
	dialog:show()
end

-- The dialog that gives a schematic another tag.
local function showAddTag(self: any, schem: any, t: any, name: boolean)
	local dialog = BaseDialog.new("@schematic.addtag")
	dialog:addCloseButton()
	dialog.cont:paneCons(function(p: any)
		self:resized(true, function()
			p:clearChildren()
			p:defaults():fillX():left()

			local sum = 0
			local current = Table.new():left()
			for _, tag in self.tags do
				if schem.labels:contains(tag) then
					continue
				end

				local next = Elem.newButton(tag, function()
					self:addTag(schem, tag, function()
						self:buildTags(schem, t, name)
					end)
					dialog:hide()
				end)
				next:getLabel():setWrap(false)

				next:pack()
				local w = f32(next:getPrefWidth() + Scl.scl(6))

				if f32(w + sum) >= f32(Room.width() * (if Core.graphics:isPortrait() then 1 else f32(0.8))) then
					p:add(current):row()
					current = Table.new()
					current:left()
					current:add(next):height(tagh):pad(2)
					sum = 0
				else
					current:add(next):height(tagh):pad(2)
				end

				sum = f32(sum + w)
			end

			if sum > 0 then
				p:add(current):row()
			end

			local function handleTag(res: string)
				dialog:hide()
				self:addTag(schem, res, function()
					self:buildTags(schem, t, name)
				end)
			end

			p:row()

			p:tableCons(function(v: any)
				v:left():defaults():fillX():height(tagh):pad(2)
				v:button("@schematic.texttag", Icon.add, function()
					self:showNewTag(handleTag)
				end)
					:wrapLabel(false)
					:get()
					:getLabelCell()
					:padLeft(4)
				v:button("@schematic.icontag", Icon.add, function()
					self:showNewIconTag(handleTag)
				end)
					:wrapLabel(false)
					:get()
					:getLabelCell()
					:padLeft(4)
			end)
		end)
	end)
	dialog:show()
end

-- name: whether to say that these are tags. True, if it's left out.
function SchematicsDialog.buildTags(self: SchematicsDialog, schem: any, t: any, name: boolean?)
	local named = name ~= false
	t:clearChildren()

	--sort by order in the main target array. the complexity of this is probably awful
	schem.labels:sortFloatf(function(s: string): number
		return self.tags:indexOf(s)
	end)

	if named then
		t:add("@schematic.tags"):padRight(4)
	end
	t:paneCons(function(s: any)
		s:left()
		s:defaults():pad(3):height(tagh)
		for _, tag in schem.labels do
			s:table(Tex.button, function(i: any)
				i:add(tag):padRight(4):height(tagh):labelAlign(Align.center)
				i:button(Icon.cancelSmall, Styles.emptyi, function()
					self:removeTag(schem, tag, function()
						self:buildTags(schem, t, named)
					end)
				end)
					:size(tagh)
					:padRight(-9)
					:padLeft(-9)
			end)
		end
	end)
		:fillX()
		:left()
		:height(tagh)
		:scrollY(false)

	t:button(Icon.addSmall, function()
		showAddTag(self, schem, t, named)
	end)
		:size(tagh)
		:tooltip("@schematic.addtag")
end

function SchematicsDialog.show(self: SchematicsDialog, ...: any): any
	BaseDialog.show(self, ...)

	if select("#", ...) == 0 and Core.app:isDesktop() and self.searchField ~= nil then
		Core.scene:setKeyboardFocus(self.searchField)
	end

	return self
end

Class.define(SchematicsDialog, {
	name = "mindustry.ui.dialogs.SchematicsDialog",
	kind = "class",
	super = "mindustry.ui.dialogs.BaseDialog",
	opaque = true,
})

return table.freeze(SchematicsDialog) :: any
