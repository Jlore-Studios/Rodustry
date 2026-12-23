--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/editor/MapEditorDialog.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the field pane is paneField; a host can rest (Threads.rest) between its dialogs.

-- The map editor's screen: its tools, teams and brush on the left, the map in the middle, the blocks on the right, and
-- its menu.
--
-- The translation:
--   - Table has a method pane, so the field is paneField.
--   - show() and hide() are Dialog's too, with a stage and an action.
--   - createDialog's Object... is a list of { name, description, icon, listener }.
--   - rebuildBlockSelection() and rebuildBlockSelection(searchText) are one.
local Actions = require("../arc/scene/actions/Actions")
local Align = require("../arc/util/Align")
local BaseDialog: any = require("../ui/dialogs/BaseDialog")
local BuildVisibility = require("../world/meta/BuildVisibility")
local ButtonGroup: any = require("../arc/scene/ui/ButtonGroup")
local Class = require("../java/Class")
local Color = require("../arc/graphics/Color")
local Core = require("../arc/Core")
local CoreBlock: any = require("../world/blocks/storage/CoreBlock")
local Dialog: any = require("../arc/scene/ui/Dialog")
local EditorTool = require("./EditorTool")
local Env = require("../world/meta/Env")
local FileChooser = require("../ui/FileChooser")
local GameState = require("../core/GameState")
local GameStats = require("../game/GameStats")
local Gamemode = require("../game/Gamemode")
local Groups: any = require("../gen/Groups")
local Icon = require("../gen/Icon")
local ImageButton: any = require("../arc/scene/ui/ImageButton")
local JavaString = require("../java/JavaString")
local JsonIO = require("../io/JsonIO")
local KeyCode = require("../arc/input/KeyCode")
local Label: any = require("../arc/scene/ui/Label")
local Log = require("../arc/util/Log")
local Map = require("../maps/Map")
local MapEditor = require("./MapEditor")
local MapGenerateDialog: any = require("./MapGenerateDialog")
local MapInfoDialog: any = require("./MapInfoDialog")
local MapIO = require("../io/MapIO")
local MapLoadDialog: any = require("./MapLoadDialog")
local MapPlayDialog: any = require("../ui/dialogs/MapPlayDialog")
local MapResizeDialog: any = require("./MapResizeDialog")
local MapView: any = require("./MapView")
local Mathf = require("../arc/math/Mathf")
local Num = require("../java/Num")
local OS = require("../arc/util/OS")
local OverlayFloor: any = require("../world/blocks/environment/OverlayFloor")
local Pal = require("../graphics/Pal")
local Pixmap = require("../arc/graphics/Pixmap")
local Rules = require("../game/Rules")
local ScrollPane: any = require("../arc/scene/ui/ScrollPane")
local SectorGenerateDialog: any = require("./SectorGenerateDialog")
local Seq = require("../arc/struct/Seq")
local Slider: any = require("../arc/scene/ui/Slider")
local StringMap = require("../arc/struct/StringMap")
local Strings = require("../arc/util/Strings")
local Styles = require("../ui/Styles")
local Table: any = require("../arc/scene/ui/layout/Table")
local Team = require("../game/Team")
local Teams = require("../game/Teams")
local Tex = require("../gen/Tex")
local TextureRegionDrawable = require("../arc/scene/style/TextureRegionDrawable")
local Threads = require("../arc/util/Threads")
local Throwable = require("../java/Throwable")
local Time = require("../arc/util/Time") :: any
local Tmp = require("../arc/util/Tmp")
local Touchable = require("../arc/scene/event/Touchable")
local UnitTypes = require("../content/UnitTypes") :: any
local Vars = require("../Vars") :: any

local f32 = Num.f32
local tilesize = 8

local MapEditorDialog: any = setmetatable({}, Dialog)
MapEditorDialog.__index = MapEditorDialog
MapEditorDialog.__newindex = Dialog.__newindex

export type MapEditorDialog = any

type Argument = { name: string, description: string, icon: any, listener: () -> () }

-- What a pcall caught, unless it's a path the port lacks, which must not pass for a failed read.
local function caught(thrown: any): any
	local e = Throwable.of(thrown)
	if string.find(e:printStackTrace(), "[Nn]ot yet ported") then
		error(thrown, 0)
	end
	return e
end

-- Runs it, and logs what it throws and shows that it's what kept the map from loading.
local function trying(run: () -> ())
	local ok, thrown = (pcall :: any)(run)
	if not ok then
		local e = caught(thrown)
		Vars.ui:showException("@editor.errorload", e)
		Log.errThrowable(e)
	end
end

local function createDialog(self: any, title: string, arguments: { Argument })
	local dialog = BaseDialog.new(title)

	local h = 90

	dialog.cont:defaults():size(360, h):padBottom(5):padRight(5):padLeft(5)

	for _, argument in arguments do
		local button = dialog.cont
			:button(argument.name, function()
				argument.listener()
				dialog:hide()
				self.menu:hide()
			end)
			:left()
			:margin(0)
			:get()

		button:clearChildren()
		button:image(argument.icon):padLeft(10)
		button
			:tableCons(function(t)
				t:add(argument.name):growX():wrap()
				t:row()
				t:add(argument.description):color(Color.gray):growX():wrap()
			end)
			:growX()
			:pad(10)
			:padLeft(5)

		button:row()

		dialog.cont:row()
	end

	dialog:addCloseButton()
	dialog:show()
end

local function editInGame(self: any)
	self.menu:hide()
	Vars.ui:loadAnd(function()
		local state, player = Vars.state, Vars.player
		self.lastSavedRules = state.rules
		self:hide()
		--only reset the player; logic.reset() will clear entities, which we do not want
		state.teams = Teams.new()
		player:reset()
		state.rules = Gamemode.editor:apply(self.lastSavedRules:copy())
		state.rules.limitMapArea = false
		state.rules.sector = nil
		state.rules.fog = false
		state.map = Map.new(
			StringMap.of("name", "Editor Playtesting", "width", Vars.editor:width(), "height", Vars.editor:height())
		)
		state:set(GameState.State.playing)
		Vars.world:endMapLoad()
		player:clearUnit()

		for _, unit in Groups.unit do
			if unit.spawnedByCore then
				unit:remove()
			end
		end

		Groups.weather:clear()
		Vars.logic:play()

		local center = self.view:project(f32(Core.graphics:getWidth() / 2), f32(Core.graphics:getHeight() / 2))

		local best = player:bestCore()

		player:set(center.x * tilesize, center.y * tilesize)
		local type_ = if best ~= nil
			then best.block.unitType
			elseif state.rules:hasEnv(Env.scorching) then UnitTypes.evoke
			else UnitTypes.alpha
		local unit = type_:spawn(Vars.editor.drawTeam, player.x, player.y)
		unit.spawnedByCore = true
		player:setUnit(unit)
		player:set(unit)

		Core.camera.position:set(unit.x, unit.y)
	end)
end

local function playtest(self: any)
	self.menu:hide()
	local map = self:save()

	if map ~= nil then
		--skip dialog, play immediately when shift clicked
		if Core.input:shift() then
			self:hide()
			--auto pick best fit
			Vars.control:playMap(
				map,
				map:applyRules(
					if Gamemode.survival:valid(map)
						then Gamemode.survival
						elseif Gamemode.attack:valid(map) then Gamemode.attack
						else Gamemode.sandbox
				),
				true
			)
		else
			self.playtestDialog.playListener = function()
				self:hide()
			end
			self.playtestDialog:showMap(map, true)
		end
	end
end

-- Runs the map for that many seconds, without its units.
local function simulate(seconds: number)
	local state, world = Vars.state, Vars.world
	local deltaScl = 2
	local steps = Mathf.ceil(f32(f32(seconds * 60) / deltaScl))
	local oldDelta = Time.delta
	Time.delta = deltaScl

	local builds = Seq.new()
	Time.clear()

	world.tiles:eachTile(function(t)
		if t.build ~= nil and t:isCenter() and t:block().update and t.build:allowUpdate() then
			builds:add(t.build)
			t.build:updateProximity()
		end
	end)

	for _ = 1, steps do
		for _, data in state.teams:getActive() do
			if data.team:rules().fillItems and data.cores.size > 0 then
				local core = data.cores:first()
				Vars.content:items():each(function(it)
					if it:isOnPlanet(Vars.state:getPlanet()) and not it:isHidden() then
						core.items:set(it, core:getMaximumAccepted(it))
					end
				end)
			end
		end
		Time.update()
		for _, build in builds do
			build:update()
		end
		Groups.powerGraph:update()
		Groups.bullet:update() --needed for mass drivers...
	end

	--spawned units will cause havoc, so clear them
	Groups.unit:clear()

	Time.clear()
	Time.delta = oldDelta
end

local function showSimulate()
	local dialog = BaseDialog.new("Simulate")

	local seconds = 60 * 1

	dialog.cont:add("Seconds: ")
	dialog.cont
		:field(tostring(seconds), function(text)
			seconds = Strings.parseInt(text, 1)
		end)
		:valid(function(s)
			return Strings.parseInt(s, 9999999) < 10 * 60
		end)

	dialog:addCloseButton()

	dialog.buttons
		:button("@ok", Icon.ok, function()
			Vars.ui:loadAnd(function()
				simulate(seconds)
			end)

			dialog:hide()
		end)
		:size(210, 64)

	dialog:show()
end

local function publish(self: any)
	local editor, platform, ui = Vars.editor, Vars.platform, Vars.ui
	local builtin = Vars.maps:all():find(function(m): boolean
		return m:name() == JavaString.trim(editor.tags:get("name", ""))
	end)

	if editor.tags:containsKey("steamid") and builtin ~= nil and not builtin.custom then
		platform:viewListingID(editor.tags:get("steamid"))
		return
	end

	local map = self:save()

	if editor.tags:containsKey("steamid") and map ~= nil then
		platform:viewListing(map)
		return
	end

	if map == nil then
		return
	end

	if JavaString.length(map.tags:get("description", "")) < 4 then
		ui:showErrorMessage("@editor.nodescription")
		return
	end

	local valid = false
	for _, g in Gamemode.all do
		if g:valid(map) then
			valid = true
			break
		end
	end
	if not valid then
		ui:showErrorMessage("@map.nospawn")
		return
	end

	platform:publish(map)
end

local function tryExit(self: any)
	Vars.ui:showConfirm("@confirm", "@editor.unsaved", function()
		--clears data patches
		Vars.logic:reset()
		self:hide()
	end)
end

local function importMap(self: any)
	local ui, editor = Vars.ui, Vars.editor
	createDialog(self, "@editor.import", {
		{
			name = "@editor.importmap",
			description = "@editor.importmap.description",
			icon = Icon.download,
			listener = function()
				self.loadDialog:show()
			end,
		},
		{
			name = "@editor.importfile",
			description = "@editor.importfile.description",
			icon = Icon.file,
			listener = function()
				FileChooser.open({ Vars.mapExtension }):submit(function(file)
					ui:loadAnd(function()
						Vars.maps:tryCatchMapError(function()
							if MapIO.isImage(file) then
								ui:showInfo("@editor.errorimage")
							else
								editor:beginEdit(MapIO.createMap(file, true))
							end
						end)
					end)
				end)
			end,
		},
		{
			name = "@editor.importimage",
			description = "@editor.importimage.description",
			icon = Icon.fileImage,
			listener = function()
				FileChooser.open({ "png" }):submit(function(file)
					ui:loadAnd(function()
						trying(function()
							local pixmap = Pixmap.new(file)
							--if you want to bypass the limit, use mods or the console; larger maps are not supported
							if pixmap.width > MapResizeDialog.maxSize or pixmap.height > MapResizeDialog.maxSize then
								error(
									`Exception: Image is too large (maximum size is {MapResizeDialog.maxSize}x{MapResizeDialog.maxSize})`,
									0
								)
							end
							editor:beginEdit(pixmap)
							pixmap:dispose()
						end)
					end)
				end)
			end,
		},
	})
end

local function exportMap(self: any)
	local editor = Vars.editor
	createDialog(self, "@editor.export", {
		{
			name = "@editor.exportfile",
			description = "@editor.exportfile.description",
			icon = Icon.file,
			listener = function()
				FileChooser.export(editor.tags:get("name", "unknown"), Vars.mapExtension, function(file)
					MapIO.writeMap(file, editor:createMap(file))
				end)
			end,
		},
		{
			name = "@editor.exportimage",
			description = "@editor.exportimage.description",
			icon = Icon.fileImage,
			listener = function()
				FileChooser.export(editor.tags:get("name", "unknown"), "png", function(file)
					local out = MapIO.writeImage(editor:tiles())
					file:writePng(out)
					out:dispose()
				end)
			end,
		},
	})
end

local function doInput(self: any)
	local view, editor, input = self.view, Vars.editor, Core.input
	if input:ctrl() then
		--alt mode select
		for i = 0, #view:getTool().altModes - 1 do
			if i + 1 < #KeyCode.numbers and input:keyTap(KeyCode.numbers[i + 2]) then
				view:getTool().mode = i
			end
		end
	else
		for _, tool in EditorTool.all do
			if input:keyTap(tool.key) then
				view:setTool(tool)
				break
			end
		end
	end

	if input:keyTap(KeyCode.escape) then
		if not self.menu:isShown() then
			self.menu:show()
		end
	end

	if input:keyTap(KeyCode.r) then
		editor.rotation = Mathf.mod(editor.rotation + 1, 4)
	end

	if input:keyTap(KeyCode.e) then
		editor.rotation = Mathf.mod(editor.rotation - 1, 4)
	end

	--ctrl keys (undo, redo, save)
	if input:ctrl() then
		if input:keyTap(KeyCode.z) then
			if input:shift() then
				editor:redo()
			else
				editor:undo()
			end
		end

		if input:keyTap(KeyCode.y) then
			editor:redo()
		end

		if input:keyTap(KeyCode.s) then
			self:save()
		end

		if input:keyTap(KeyCode.g) then
			view:setGrid(not view:isGrid())
		end
	end
end

function MapEditorDialog.construct(self: any)
	Dialog.construct(self, "")
	self.lastSavedRules = nil
	self.saved = false --currently never read
	self.shownWithMap = false
	self.blocksOut = Seq.new()
	self.paneField = nil
	self.blockSelection = nil

	self:background(Styles.black)

	self.view = MapView.new()
	Threads.rest()
	self.infoDialog = MapInfoDialog.new()
	Threads.rest()
	self.generateDialog = MapGenerateDialog.new(true)
	self.sectorGenDialog = SectorGenerateDialog.new()
	self.playtestDialog = MapPlayDialog.new()

	local menu = BaseDialog.new("@menu")
	self.menu = menu
	menu:addCloseButton()

	local swidth = 180

	menu.cont:tableCons(function(t)
		t:defaults():size(swidth, 60):padBottom(5):padRight(5):padLeft(5)

		t:button("@editor.savemap", Icon.save, function()
			self:save()
		end)

		t:button("@editor.mapinfo", Icon.pencil, function()
			self.infoDialog:show()
			menu:hide()
		end)

		t:row()

		t:button("@editor.generate", Icon.terrain, function()
			local generateDialog = self.generateDialog
			generateDialog:show(function(filters)
				generateDialog:applyToEditor(filters)
			end)
			menu:hide()
		end)

		t:button("@editor.resize", Icon.resize, function()
			self.resizeDialog:show()
			menu:hide()
		end)

		t:row()

		t:button("@editor.import", Icon.download, function()
			importMap(self)
		end)

		t:button("@editor.export", Icon.upload, function()
			exportMap(self)
		end)

		t:row()

		t:button("@editor.ingame", Icon.right, function()
			editInGame(self)
		end)

		t:button("@editor.playtest", Icon.play, function()
			playtest(self)
		end)
	end)

	menu.cont:row()

	if Vars.steam then
		menu.cont
			:button("@editor.publish.workshop", Icon.link, function()
				publish(self)
			end)
			:padTop(-3)
			:size(swidth * 2 + 10, 60)
			:update(function(b)
				local tags = Vars.editor.tags
				b:setText(
					if tags:containsKey("steamid")
						then if tags:get("author", "") == Vars.steamPlayerName
							then "@workshop.listing"
							else "@view.workshop"
						else "@editor.publish.workshop"
				)
			end)

		menu.cont:row()
	end

	menu.cont
		:button("@editor.sectorgenerate", Icon.terrain, function()
			menu:hide()
			self.sectorGenDialog:show()
		end)
		:padTop(if not Vars.steam then -3 else 1)
		:size(swidth * 2 + 10, 60)

	menu.cont:row()

	--this is gated behind a property, because it's (1) not useful to most people, (2) confusing and (3) may crash or otherwise bug out
	if OS.hasProp("mindustry.editor.simulate.button") then
		menu.cont
			:button("Simulate", Icon.logic, function()
				menu:hide()
				showSimulate()
			end)
			:size(swidth * 2 + 10, 60)

		menu.cont:row()
	end

	menu.cont
		:button("@quit", Icon.exit, function()
			tryExit(self)
			menu:hide()
		end)
		:padTop(1)
		:size(swidth * 2 + 10, 60)

	self.resizeDialog = MapResizeDialog.new(function(width, height, shiftX, shiftY)
		local editor = Vars.editor
		if not (editor:width() == width and editor:height() == height and shiftX == 0 and shiftY == 0) then
			Vars.ui:loadAnd(function()
				editor:resize(width, height, shiftX, shiftY)
			end)
		end
	end)

	self.loadDialog = MapLoadDialog.new(function(map)
		Vars.ui:loadAnd(function()
			trying(function()
				Vars.editor:beginEdit(map)
			end)
		end)
	end)

	self:setFillParent(true)

	self:clearChildren()
	self:margin(0)

	self:update(function()
		if self:hasKeyboard() then
			doInput(self)
		end
	end)

	self:shown(function()
		self.saved = true
		if not Core.settings:getBool("landscape") then
			Vars.platform:beginForceLandscape()
		end
		Vars.editor:clearOp()
		Core.scene:setScrollFocus(self.view)
		if not self.shownWithMap then
			--clear units, rules and other unnecessary stuff
			Vars.logic:reset()
			Vars.state.rules = Rules.new()
			Vars.editor:beginEdit(200, 200)
		end
		self.shownWithMap = false

		Time.runTask(10, function()
			Vars.platform:updateRPC()
		end)
	end)

	self:hidden(function()
		Vars.editor:clearOp()
		Vars.platform:updateRPC()
		if not Core.settings:getBool("landscape") then
			Vars.platform:endForceLandscape()
		end
	end)

	self:shown(function()
		self:build()
	end)
end

function MapEditorDialog.new(): MapEditorDialog
	local self = setmetatable({}, MapEditorDialog) :: any
	MapEditorDialog.construct(self)
	return self
end

function MapEditorDialog.resumeEditing(self: MapEditorDialog)
	local state = Vars.state
	state:set(GameState.State.menu)
	self.shownWithMap = true
	self:show()
	state.rules = if self.lastSavedRules == nil then Rules.new() else self.lastSavedRules
	self.lastSavedRules = nil
	self.saved = false
	Vars.editor.renderer:recache()
end

function MapEditorDialog.resumeAfterPlaytest(self: MapEditorDialog, map: any)
	self:beginEditMap(map.file)
end

-- Returns the saved map, or nil if it has no name or is a built-in one's.
function MapEditorDialog.save(self: MapEditorDialog): any
	local state, editor, ui, maps = Vars.state, Vars.editor, Vars.ui, Vars.maps
	local isEditor = state.rules.editor
	state.rules.editor = false
	state.rules.allowEditRules = false
	state.rules.objectiveFlags:clear()
	state.rules.objectives:each(function(objective)
		objective:reset()
	end)
	state.stats = GameStats.new()
	local name = JavaString.trim(editor.tags:get("name", ""))
	editor.tags:put("rules", JsonIO.write(state.rules))
	editor.tags:remove("width")
	editor.tags:remove("height")

	Vars.player:clearUnit()

	--remove player unit
	local unit = Groups.unit:find(function(u): boolean
		return u.spawnedByCore
	end)
	if unit ~= nil then
		unit:remove()
	end

	local returned = nil

	if name == "" then
		self.infoDialog:show()
		Core.app:post(function()
			ui:showErrorMessage("@editor.save.noname")
		end)
	else
		local map = maps:all():find(function(m): boolean
			return JavaString.equalsIgnoreCase(m:name(), name)
		end)
		if map ~= nil and not map.custom and not map.workshop then
			self:handleSaveBuiltin(map)
		else
			local workshop = false
			--try to preserve Steam ID
			if map ~= nil and map.tags:containsKey("steamid") then
				editor.tags:put("steamid", map.tags:get("steamid"))
				workshop = true
			end
			returned = maps:saveMap(editor.tags, false)
			if workshop then
				returned.workshop = workshop
			end
			ui:showInfoFade("@editor.saved")
		end
	end

	self.menu:hide()
	self.saved = true
	state.rules.editor = isEditor
	return returned
end

-- Called when a built-in map save is attempted.
function MapEditorDialog.handleSaveBuiltin(_self: MapEditorDialog, _map: any)
	Vars.ui:showErrorMessage("@editor.save.overwrite")
end

-- show(), and Dialog's show(stage, action).
function MapEditorDialog.show(self: MapEditorDialog, ...: any): any
	if select("#", ...) > 0 then
		return Dialog.show(self, ...)
	end
	return Dialog.show(self, Core.scene, Actions.sequence(Actions.alpha(1)))
end

-- hide(), and Dialog's hide(action).
function MapEditorDialog.hide(self: MapEditorDialog, ...: any)
	if select("#", ...) > 0 then
		Dialog.hide(self, ...)
		return
	end
	Dialog.hide(self, Actions.sequence(Actions.alpha(0)))
end

function MapEditorDialog.dispose(_self: MapEditorDialog)
	Vars.editor.renderer:dispose()
end

function MapEditorDialog.beginEditMap(self: MapEditorDialog, file: any)
	Vars.ui:loadAnd(function()
		local ok, thrown = (pcall :: any)(function()
			self.shownWithMap = true
			Vars.editor:beginEdit(MapIO.createMap(file, true))
			self:show()
		end)
		if not ok then
			local e = caught(thrown)
			Log.errThrowable(e)
			Vars.ui:showException("@editor.errorload", e)
		end
	end)
end

function MapEditorDialog.getView(self: MapEditorDialog): any
	return self.view
end

function MapEditorDialog.getGenerateDialog(self: MapEditorDialog): any
	return self.generateDialog
end

function MapEditorDialog.resetSaved(self: MapEditorDialog)
	self.saved = false
end

function MapEditorDialog.hasPane(self: MapEditorDialog): boolean
	return Core.scene:getScrollFocus() == self.paneField or Core.scene:getKeyboardFocus() ~= self
end

-- The tools, the teams and the brush.
local function buildTools(self: any, mid: any)
	local size = if Vars.mobile then 50 else 58
	local view, editor, mobile = self.view, Vars.editor, Vars.mobile

	mid:top()

	local tools = Table.new():top()

	local group = ButtonGroup.new()
	local lastTable: any = nil

	local function addTool(tool: EditorTool.EditorTool)
		local button = ImageButton.new(Vars.ui:getIcon(tool.name), Styles.squareTogglei)
		button:clicked(function()
			view:setTool(tool)
			if lastTable ~= nil then
				lastTable:remove()
			end
		end)
		button:update(function()
			button:setChecked(view:getTool() == tool)
		end)
		group:add(button)

		if #tool.altModes > 0 then
			button:clickedCons(function(l)
				if not mobile then
					--desktop: rightclick
					l:setButton(KeyCode.mouseRight)
				end
			end, function(e)
				--need to double tap
				if mobile and e:getTapCount() < 2 then
					return
				end

				if lastTable ~= nil then
					lastTable:remove()
				end

				local modes = Table.new(Styles.black9)
				modes:defaults():size(300, 70)

				for i, name in tool.altModes do
					local mode = i - 1

					modes
						:buttonCons(function(b)
							b:left()
							b:marginLeft(6)
							b:setStyle(Styles.flatTogglet)
							b:add(Core.bundle:get("toolmode." .. name)):left()
							b:row()
							b:add(Core.bundle:get("toolmode." .. name .. ".description")):color(Color.lightGray):left()
						end, function()
							tool.mode = if tool.mode == mode then -1 else mode
							modes:remove()
						end)
						:update(function(b)
							b:setChecked(tool.mode == mode)
						end)
					modes:row()
				end

				modes:update(function()
					local v = button:localToStageCoordinates(Tmp.v1:setZero())
					modes:setPosition(v.x, v.y, Align.topLeft)
					if not self:isShown() then
						modes:remove()
						lastTable = nil
					end
				end)

				modes:pack()
				modes:act(Core.graphics:getDeltaTime())

				self:addChild(modes)
				lastTable = modes
			end)
		end

		local mode = Label.new("")
		mode:setColor(Pal.remove)
		mode:update(function()
			mode:setText(if tool.mode == -1 then "" else `M{tool.mode + 1} `)
		end)
		mode:setAlignment(Align.bottomRight, Align.bottomRight)
		mode.touchableField = Touchable.disabled

		tools:stack({ button, mode })
	end

	tools:defaults():size(size, size)

	tools:button(Icon.menu, Styles.flati, function()
		self.menu:show()
	end)

	local grid = tools
		:button(Icon.grid, Styles.squareTogglei, function()
			view:setGrid(not view:isGrid())
		end)
		:get()

	addTool(EditorTool.zoom)

	tools:row()

	local undo = tools
		:button(Icon.undo, Styles.flati, function()
			editor:undo()
		end)
		:get()
	local redo = tools
		:button(Icon.redo, Styles.flati, function()
			editor:redo()
		end)
		:get()

	addTool(EditorTool.pick)

	tools:row()

	undo:setDisabledBoolp(function()
		return not editor:canUndo()
	end)
	redo:setDisabledBoolp(function()
		return not editor:canRedo()
	end)

	undo:update(function()
		undo:getImage():setColor(if undo:isDisabled() then Color.gray else Color.white)
	end)
	redo:update(function()
		redo:getImage():setColor(if redo:isDisabled() then Color.gray else Color.white)
	end)
	grid:update(function()
		grid:setChecked(view:isGrid())
	end)

	addTool(EditorTool.line)
	addTool(EditorTool.pencil)
	addTool(EditorTool.eraser)

	tools:row()

	addTool(EditorTool.fill)
	addTool(EditorTool.spray)

	local rotate = tools
		:button(Icon.right, Styles.flati, function()
			editor.rotation = (editor.rotation + 1) % 4
		end)
		:get()
	rotate:getImage():update(function()
		rotate:getImage():setRotation(editor.rotation * 90)
		rotate:getImage():setOrigin(Align.center)
	end)

	tools:row()

	tools:image(Tex.whiteui, Pal.gray):colspan(3):height(4):width(size * 3 + 3):row()

	local teamgroup = ButtonGroup.new()

	for i, team in Team.baseTeams do
		local button = ImageButton.new(Tex.whiteui, Styles.clearNoneTogglei)
		button:margin(4)
		button:getImageCell():grow()
		button:getStyle().imageUpColor = team.color
		button:clicked(function()
			editor.drawTeam = team
		end)
		button:update(function()
			button:setChecked(editor.drawTeam == team)
		end)
		teamgroup:add(button)
		tools:add(button)

		if i % 3 == 0 then
			tools:row()
		end
	end

	mid:add(tools):top():padBottom(-6)

	mid:row()

	mid:table(Tex.underline, function(t: any)
		local slider = Slider.new(0, #MapEditor.brushSizes - 1, 1, false)
		slider:moved(function(f)
			editor.brushSize = MapEditor.brushSizes[Num.toInt(f) + 1]
		end)
		for j, brush in MapEditor.brushSizes do
			if brush == editor.brushSize then
				slider:setValue(j - 1)
			end
		end

		local label = Label.new("@editor.brush")
		label:setAlignment(Align.center)
		label.touchableField = Touchable.disabled

		t:top():stack({ slider, label }):width(size * 3 - 20):padTop(4)
		t:row()
	end)
		:padTop(5)
		:growX()
		:top()

	mid:row()

	mid:check("@editor.showblocks", editor.showBuildings, function(b)
		editor.showBuildings = b
		editor.renderer:recacheShadows()
	end)
		:pad(2)
		:growX()
		:with(Table.left)
		:row()
	mid:check("@editor.showterrain", editor.showTerrain, function(b)
		editor.showTerrain = b
		editor.renderer:recacheTerrain()
	end)
		:pad(2)
		:growX()
		:with(Table.left)
		:row()
	mid:check("@editor.showfloor", editor.showFloor, function(b)
		editor.showFloor = b
	end)
		:pad(2)
		:growX()
		:with(Table.left)
		:row()

	if not mobile then
		mid:button("@editor.center", Icon.move, Styles.flatt, function()
			view:center()
		end)
			:growX()
			:margin(9)
	end
end

local function rebuildBlockSelection(self: any, searchText: string)
	local blockSelection = self.blockSelection
	blockSelection:clear()

	local blocksOut = self.blocksOut
	blocksOut:clear()
	blocksOut:addAll(Vars.content:blocks())
	-- The blocks' order: what's to be compared, false before true, and then by id.
	local function key(b: any): number
		return (if CoreBlock.instanceOf(b) then 0 else 4)
			+ (if b:synthetic() then 2 else 0)
			+ (if OverlayFloor.instanceOf(b) then 1 else 0)
	end
	blocksOut:sort(function(b1: any, b2: any): number
		local k1, k2 = key(b1), key(b2)
		if k1 ~= k2 then
			return k1 - k2
		end
		return b1.id - b2.id
	end)

	local i = 0
	local search = JavaString.toLowerCase((string.gsub(JavaString.trim(searchText), " +", " ")))

	for _, block in blocksOut do
		local region = block.uiIcon

		if
			not Core.atlas:isFound(region)
			or not block.inEditor
			or block.buildVisibility == BuildVisibility.debugOnly
			or (searchText ~= "" and string.find(JavaString.toLowerCase(block.localizedName), search, 1, true) == nil)
		then
			continue
		end

		local button = ImageButton.new(Tex.whiteui, Styles.clearNoneTogglei)
		button:getStyle().imageUp = TextureRegionDrawable.new(region)
		button:clicked(function()
			Vars.editor.drawBlock = block
		end)
		button:resizeImage(8 * 4)
		button:update(function()
			button:setChecked(Vars.editor.drawBlock == block)
		end)
		blockSelection:add(button):size(50):tooltip(block.localizedName)

		local cols = if Vars.mobile then 4 else 6

		i += 1
		if i % cols == 0 then
			blockSelection:row()
		end
	end

	if i == 0 then
		blockSelection:add("@none.found"):padLeft(54):padTop(10)
	end
end

function MapEditorDialog.rebuildBlockSelection(self: MapEditorDialog, searchText: string?)
	rebuildBlockSelection(self, searchText or "")
end

local function addBlockSelection(self: any, cont: any)
	self.blockSelection = Table.new()
	local pane = ScrollPane.new(self.blockSelection, Styles.smallPane)
	self.paneField = pane
	pane:setFadeScrollBars(false)
	pane:setOverscroll(true, false)
	pane:exited(function()
		if pane:hasScroll() then
			Core.scene:setScrollFocus(self.view)
		end
	end)

	local editor = Vars.editor
	local configTable: any = nil
	local lastBlock: any = nil

	cont:tableCons(function(search)
		search:image(Icon.zoom):padRight(8)
		search
			:field("", function(text)
				rebuildBlockSelection(self, text)
			end)
			:growX()
			:name("editor/search")
			:maxTextLength(Vars.maxNameLength)
			:get()
			:setMessageText("@players.search")
	end)
		:growX()
		:pad(-2)
		:padLeft(6)
	cont:row()
	cont:table(Tex.underline, function(extra: any)
		extra
			:labelWrap(function()
				return editor.drawBlock.localizedName
			end)
			:width(200)
			:center()
	end):growX()
	cont:row()
	cont:collapserCons(function(t: any)
		configTable = t
	end, function(): boolean
		return editor.drawBlock ~= nil and editor.drawBlock.editorConfigurable
	end)
		:with(function(c)
			c:setEnforceMinSize(true)
		end)
		:update(function(col)
			if lastBlock ~= editor.drawBlock then
				configTable:clear()
				if editor.drawBlock ~= nil then
					editor.drawBlock:buildEditorConfig(configTable)
					col:invalidateHierarchy()
				end
				lastBlock = editor.drawBlock
			end
		end)
		:growX()
		:row()
	cont:add(pane):expandY():growX():top():left()

	rebuildBlockSelection(self, "")
end

function MapEditorDialog.build(self: MapEditorDialog)
	self:clearChildren()
	self:tableCons(function(cont)
		cont:left()

		cont:tableCons(function(mid)
			buildTools(self, mid)
		end)
			:margin(0)
			:left()
			:growY()

		cont:tableCons(function(t)
			t:add(self.view):grow()
		end):grow()

		cont:tableCons(function(t)
			addBlockSelection(self, t)
		end)
			:right()
			:growY()
	end):grow()
end

Class.define(MapEditorDialog, {
	name = "mindustry.editor.MapEditorDialog",
	kind = "class",
	super = "arc.scene.ui.Dialog",
	opaque = true,
})

return table.freeze(MapEditorDialog) :: any
