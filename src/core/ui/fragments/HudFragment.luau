--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/ui/fragments/HudFragment.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the field shown is shownField, upstream's debug table, which nothing turns on, is left out, the owner of a campaign on a server asks it for the next wave, and a sector that is lost there shows none of it (OwnedCampaign).

-- What is on the screen in a game: the waves and what they wait for, the player's health and status effects, the core's
-- items, the minimap, the editor's teams and blocks, the messages that pass by, and the other fragments.
local Actions = require("../../arc/scene/actions/Actions")
local Align = require("../../arc/util/Align")
local Bar = require("../Bar")
local Binding = require("../../input/Binding") :: any
local Bits = require("../../arc/struct/Bits")
local Blocks = require("../../content/Blocks") :: any
local BuildVisibility = require("../../world/meta/BuildVisibility") :: any
local Call = require("../../gen/Call") :: any
local Class = require("../../java/Class")
local ClickListener = require("../../arc/scene/event/ClickListener")
local Color = require("../../arc/graphics/Color")
local Core = require("../../arc/Core") :: any
local CoreItemsDisplay = require("../CoreItemsDisplay")
local Draw = require("../../arc/graphics/g2d/Draw")
local Drawf = require("../../graphics/Drawf")
local Element = require("../../arc/scene/Element")
local EntityProcess = require("../../entities/EntityProcess")
local Events = require("../../arc/Events")
local EventType = require("../../game/EventType") :: any
local Fill = require("../../arc/graphics/g2d/Fill")
local ForceFieldAbility = require("../../entities/abilities/ForceFieldAbility")
local GameState = require("../../core/GameState")
local HandCursorListener = require("../../arc/scene/event/HandCursorListener")
local Icon = require("../../gen/Icon") :: any
local Image = require("../../arc/scene/ui/Image")
local ImageButton = require("../../arc/scene/ui/ImageButton")
local IntFormat = require("../IntFormat")
local Integer = require("../../java/Integer")
local Interp = require("../../arc/math/Interp") :: any
local JavaString = require("../../java/JavaString")
local KeyCode = require("../../arc/input/KeyCode")
local Mathf = require("../../arc/math/Mathf")
local Minimap = require("../Minimap")
local Num = require("../../java/Num")
local Obj = require("../../java/Obj")
local ObjectSet = require("../../arc/struct/ObjectSet")
local OS = require("../../arc/util/OS")
local OverlayFloor = require("../../world/blocks/environment/OverlayFloor")
local OwnedCampaign = require("../../net/OwnedCampaign")
local Packets = require("../../net/Packets") :: any
local Pal = require("../../graphics/Pal")
local PlacementFragment = require("./PlacementFragment")
local RemoveOre = require("../../world/blocks/environment/RemoveOre")
local RemoveWall = require("../../world/blocks/environment/RemoveWall")
local Scaling = require("../../arc/util/Scaling")
local Scl = require("../../arc/scene/ui/layout/Scl")
local ScrollPane = require("../../arc/scene/ui/ScrollPane")
local Seq = require("../../arc/struct/Seq")
local ShieldArcAbility = require("../../entities/abilities/ShieldArcAbility")
local Sounds = require("../../gen/Sounds")
local Stack = require("../../arc/scene/ui/layout/Stack")
local StatusEffects = require("../../content/StatusEffects") :: any
local Structs = require("../../arc/util/Structs")
local Styles = require("../Styles") :: any
local Table = require("../../arc/scene/ui/layout/Table")
local Team = require("../../game/Team") :: any
local Tex = require("../../gen/Tex") :: any
local TextureRegionDrawable = require("../../arc/scene/style/TextureRegionDrawable")
local Time = require("../../arc/util/Time")
local Tmp = require("../../arc/util/Tmp")
local Tooltip = require("../../arc/scene/ui/Tooltip")
local Touchable = require("../../arc/scene/event/Touchable")
local UI = require("../../core/UI")
local Vars = require("../../Vars") :: any
local World = require("../../core/World")

local f32 = Num.f32
local State = GameState.State

local dsize, pauseHeight = 65, 36

-- Java's Float.MAX_VALUE.
local FLOAT_MAX = Num.intBitsToFloat(0x7f7fffff)

local HudFragment = {}
HudFragment.__index = HudFragment

export type HudFragment = any

local favoriteBlocks: any = ObjectSet.new()
local lastFavorited: string? = nil

-- Java's Boolean.compare.
local function compareBool(a: boolean, b: boolean): number
	return if a == b then 0 elseif a then 1 else -1
end

function HudFragment.new(): HudFragment
	local self: any = setmetatable({}, HudFragment)
	self.blockfrag = PlacementFragment.new()
	self.coreItems = CoreItemsDisplay.new()
	self.shownField = true

	self.flip = nil

	self.hudText = ""
	self.showHudText = false

	self.lastUnlockTable = nil
	self.lastUnlockLayout = nil
	self.lastToast = 0
	self.pauseDisableDur = 0

	self.blocksOut = Seq.new()
	self.hudLabel = nil
	self.coreAttackTime = 0
	return self
end

-- The editor's list of blocks waits for the first frame that shows it, and is there before that one is drawn. Only an editor's
-- world shows it, and it is some 420 buttons, 15 MB. UI.init sets it; Java builds the list with the rest.
HudFragment.blocksWait = false

function HudFragment.addBlockSelection(self: HudFragment, cont: any)
	local blockSelection = Table.new()
	local pane: any = ScrollPane.new(blockSelection, Styles.smallPane)
	pane:setFadeScrollBars(false)
	local built, last = not self.blocksWait, Vars.state.rules.planet
	pane:update(function()
		if pane:hasScroll() then
			local result = Core.scene:getHoverElement()
			if result == nil or not result:isDescendantOf(pane) then
				Core.scene:setScrollFocus(nil)
			end
		end

		if not built or Vars.state.rules.planet ~= last then
			built, last = true, Vars.state.rules.planet
			self:rebuildBlockSelection(blockSelection, "")
		end
	end)

	local configTable: any = nil
	local lastBlock: any = nil

	cont:tableCons(function(search: any)
		search:image(Icon.zoom):padRight(8)
		search
			:field("", function(text: string)
				self:rebuildBlockSelection(blockSelection, text)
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
	cont:collapser(function(t: any)
		configTable = t
	end, function(): boolean
		local block = Vars.control.input.block
		return block ~= nil and block.editorConfigurable
	end)
		:with(function(c)
			c:setEnforceMinSize(true)
		end)
		:update(function(col)
			local block = Vars.control.input.block
			if lastBlock ~= block then
				configTable:clear()
				if block ~= nil then
					block:buildEditorConfig(configTable)
					col:invalidateHierarchy()
				end
				lastBlock = block
			end
		end)
		:growX()
		:row()
	cont:add(pane):expandY():top():left()

	if built then
		self:rebuildBlockSelection(blockSelection, "")
	end
end

local function loadFavorites()
	favoriteBlocks = Core.settings:getJson("editor-block-favorites", ObjectSet, "string", ObjectSet.new)
end

local function saveFavorites()
	Core.settings:putJson("editor-block-favorites", "string", favoriteBlocks)
end

local function isFavorite(block: any): boolean
	return favoriteBlocks:contains(block.name)
end

local function toggleFavorite(block: any)
	if favoriteBlocks:contains(block.name) then
		favoriteBlocks:remove(block.name)
		Sounds.uiFavorite:play(0.35, 0.67, 0)
	else
		favoriteBlocks:add(block.name)
		lastFavorited = block.name
		Sounds.uiFavorite:play(0.6, 2, 0)
	end
	saveFavorites()
end

function HudFragment.rebuildBlockSelection(self: HudFragment, blockSelection: any, searchText: string)
	blockSelection:clear()

	local blocksOut = self.blocksOut
	local removeOre, removeWall = Blocks.removeOre, Blocks.removeWall
	blocksOut:clear()
	-- Favorites first
	for _, block in Vars.content:blocks() do
		if isFavorite(block) then
			blocksOut:add(block)
		end
	end

	for _, block in Vars.content:blocks() do
		if not isFavorite(block) then
			blocksOut:add(block)
		end
	end
	blocksOut:sort(function(b1: any, b2: any): number
		-- These two block should stay at the top
		if b1 == removeOre or b1 == removeWall then
			return -1
		end
		if b2 == removeOre or b2 == removeWall then
			return 1
		end
		local fav = compareBool(isFavorite(b2), isFavorite(b1))
		if fav ~= 0 then
			return fav
		end
		local synth = compareBool(b1:synthetic(), b2:synthetic())
		if synth ~= 0 then
			return synth
		end
		local ore = compareBool(
			Obj.instanceOf(b1, OverlayFloor) and b1 ~= removeOre,
			Obj.instanceOf(b2, OverlayFloor) and b2 ~= removeOre
		)
		if ore ~= 0 then
			return ore
		end
		return Integer.compare(b1.id, b2.id)
	end)

	local searched = JavaString.toLowerCase((string.gsub(JavaString.trim(searchText), " +", " ")))
	local i = 0

	for _, block in blocksOut do
		local region = block.uiIcon

		if
			not Core.atlas:isFound(region)
			or (not block.inEditor and not Obj.instanceOf(block, RemoveWall) and not Obj.instanceOf(block, RemoveOre))
			or not block:isOnPlanet(Vars.state.rules.planet)
			or block.buildVisibility == BuildVisibility.debugOnly
			or (
				searchText ~= ""
				and not (block == removeOre or block == removeWall)
				and string.find(JavaString.toLowerCase(block.localizedName), searched, 1, true) == nil
			)
		then
			continue
		end

		local function favorite()
			if block == removeOre or block == removeWall then
				return
			end
			toggleFavorite(block)
			self:rebuildBlockSelection(blockSelection, searchText)
			Vars.control.input.block = block
		end

		local button: any = ImageButton.new(Tex.whiteui, Styles.clearNoneTogglei)
		button:getStyle().imageUp = TextureRegionDrawable.new(region)
		button:clicked(function()
			Vars.control.input.block = block
		end)
		-- Pc input for favorites
		button:clicked(KeyCode.mouseRight, favorite)
		-- Mobile double-click for favorites
		local double: any = ClickListener.new()
		function double.clicked(listener: any, _event: any, _x: number, _y: number)
			if Vars.mobile and listener:getTapCount() == 2 then
				favorite()
			end
		end
		button:addListener(double)
		button:resizeImage(8 * 4)
		button:update(function()
			button:setChecked(Vars.control.input.block == block)
		end)

		local stack: any = Stack.new()
		stack:add(button)
		if isFavorite(block) then
			local favIcon: any = Image.new(Icon.star)
			favIcon:setColor(Color.gold)
			favIcon:setOrigin(Align.center)

			if block.name == lastFavorited then
				favIcon.color.a = 0
				favIcon:setScale(0)
				favIcon:addAction(
					Actions.parallel(
						Actions.scaleTo(0.7, 0.7, 0.2),
						Actions.alpha(1, 0.2),
						Actions.run(function()
							lastFavorited = nil
						end)
					)
				)
			else
				favIcon:setScale(0.7)
			end

			local overlay: any = Table.new():align(Align.topRight)
			overlay.touchableField = Touchable.disabled
			overlay:add(favIcon):size(2):pad(12)

			stack:add(overlay)
		end
		blockSelection:add(stack):size(48):tooltip(block.localizedName)

		i += 1
		if i % 6 == 0 then
			blockSelection:row()
		end
	end

	if i == 0 then
		blockSelection:add("@none.found"):padLeft(54):padTop(10)
	end
end

local function skipWave()
	if OwnedCampaign.ask ~= nil then
		OwnedCampaign.ask({ type = "skipWave" })
	elseif Vars.net:client() and Vars.player.admin then
		Call.adminRequest(Vars.player, Packets.AdminAction.wave, nil)
	else
		Vars.logic:skipWave()
	end
end

function HudFragment.build(self: HudFragment, parent: any)
	loadFavorites()
	--warn about guardian/boss waves
	Events.on(EventType.WaveEvent, function()
		local state = Vars.state
		local max = 10
		local winWave = if state.rules.winWave > 0 then state.rules.winWave else Integer.MAX_VALUE
		for i = state.wave - 1, math.min(state.wave + max, winWave - 2) do
			for _, group in state.rules.spawns do
				if group.effect == StatusEffects.boss and group:getSpawned(i) > 0 then
					local diff = (i + 2) - state.wave

					--increments at which to warn about incoming guardian
					if diff == 1 or diff == 2 or diff == 5 or diff == 10 then
						self:showToast(
							Icon.warning,
							group.type:emoji()
								.. " "
								.. Core.bundle:format(
									"wave.guardianwarn" .. (if diff == 1 then ".one" else ""),
									{ diff }
								)
						)
					end

					return
				end
			end
		end
	end)

	Events.on(EventType.SectorCaptureEvent, function(e: any)
		if e.sector:isBeingPlayed() then
			Vars.ui:announce("@sector.capture.current", 5)
		else
			self:showToast(Core.bundle:format("sector.capture", { e.sector:name() }))
		end
	end)

	Events.on(EventType.SectorLoseEvent, function(e: any)
		self:showToast(Icon.warning, Core.bundle:format("sector.lost", { e.sector:name() }))
	end)

	Events.on(EventType.SectorInvasionEvent, function(e: any)
		self:showToast(Icon.warning, Core.bundle:format("sector.attacked", { e.sector:name() }))
	end)

	Events.on(EventType.ResetEvent, function()
		self.coreItems:resetUsed()
		self.coreItems:clear()
		if self.hudLabel ~= nil then
			self.hudLabel.color.a = 0
		end
		self.showHudText = false
	end)

	local function lost(): string
		return if Vars.state.gameOver and Vars.state:isCampaign() then "@sector.curlost" else "@paused"
	end

	--paused table
	parent:fill(function(t: any)
		local sidePad = dsize * 5 + 4
		t.name = "paused"
		t:top():visible(function(): boolean
			return Vars.state:isPaused()
				and self:shown()
				and not Vars.netServer:isWaitingForPlayers()
				and not (Vars.mobile and Core.graphics:isPortrait())
		end)
		t.touchableField = Touchable.disabled
		t:table(Styles.black6, function(top: any)
			top:label(lost):style(Styles.outlineLabel):pad(8)
			top:spacerX(function(): number
				return f32(f32(sidePad + Core.scene.marginLeft) - Core.scene.marginRight)
			end)
		end)
			:height(pauseHeight)
			:growX()
			:padLeft(sidePad)
	end)

	--pause disabled table
	parent:fill(function(t: any)
		t.name = "pause-disabled"
		t:top():visible(function(): boolean
			local state = Vars.state
			return self.pauseDisableDur > 0
				and self:shown()
				and not Vars.mobile
				and not Vars.netServer:isWaitingForPlayers()
				and not state:isPaused()
				and not (state.gameOver and state:isCampaign())
		end)
		t.touchableField = Touchable.disabled
		t:update(function()
			t.color.a = if t.color.a > 0 and self.pauseDisableDur > 0
				then f32(t.color.a - f32(Time.delta / self.pauseDisableDur))
				else 1
			if t.color.a <= 0 then
				self.pauseDisableDur = 0
			end
		end)
		t:table(Styles.black6, function(top: any)
			top:label(function(): string
				return "@pause.disabled"
			end)
				:style(Styles.outlineLabel)
				:pad(8)
		end)
			:height(pauseHeight)
			:growX()
	end)

	--left/right gutter areas
	parent:fillDrawRect(function()
		local w, h = Core.graphics:getWidth(), Core.graphics:getHeight()
		Draw.color()
		if Core.scene.marginLeft > 0 then
			Tex.paneRight:draw(0, 0, Core.scene.marginLeft, h)
		end

		if Core.scene.marginRight > 0 then
			Tex.paneLeft:draw(f32(w - Core.scene.marginRight), 0, Core.scene.marginRight, h)
		end
	end)

	--"waiting for players"
	parent:fill(function(t: any)
		t.name = "waiting"
		t:visible(function(): boolean
			return Vars.netServer:isWaitingForPlayers() and Vars.state:isPaused() and self:shown()
		end)
		t.touchableField = Touchable.disabled
		t:table(Styles.black6, function(top: any)
			top:add("@waiting.players"):style(Styles.outlineLabel):pad(18)
		end)
	end)

	--minimap + position
	parent:fill(function(t: any)
		t.name = "minimap/position"
		t:visible(function(): boolean
			return Core.settings:getBool("minimap") and self:shown()
		end)
		--minimap
		t:add(Minimap.new()):name("minimap")
		t:row()
		--position
		t:label(function(): string
			local player, input = Vars.player, Core.input
			return (if Core.settings:getBool("position") then player:tileX() .. "," .. player:tileY() .. "\n" else "")
				.. (
					if Core.settings:getBool("mouseposition")
						then "[lightgray]" .. World.toTile(input:mouseWorldX()) .. "," .. World.toTile(
							input:mouseWorldY()
						)
						else ""
				)
		end)
			:visibleBoolp(function(): boolean
				return Core.settings:getBool("position") or Core.settings:getBool("mouseposition")
			end)
			:touchable(Touchable.disabled)
			:style(Styles.outlineLabel)
			:name("position")
		t:top():right()
	end)

	Vars.ui.hints:build(parent)

	--menu at top left
	parent:fill(function(cont: any)
		cont.name = "overlaymarker"
		cont:top():left()

		if Vars.mobile then
			--for better inset visuals
			cont:rect(function(x: number, y: number, w: number, _h: number)
				if Core.scene.marginTop > 0 then
					Draw.color()
					Tex.paneRight:draw(x, y, w, Core.scene.marginTop)
				end
			end)
				:fillX()
				:row()

			--paused in portrait mode
			cont:label(lost)
				:style(Styles.outlineLabel)
				:labelAlign(Align.center)
				:visibleBoolp(function(): boolean
					return Vars.state:isPaused()
						and self.shownField
						and not Vars.netServer:isWaitingForPlayers()
						and Core.graphics:isPortrait()
				end)
				:touchable(Touchable.disabled)
				:height(20)
				:padTop(-40)
				:fillX()

			cont:row()

			cont
				:tableCons(function(select_: any)
					select_.name = "mobile buttons"
					select_:left()
					select_:defaults():size(dsize):left()
					select_:background(Styles.black6)

					local style = Styles.clearNonei

					select_
						:button(Icon.menu, style, function()
							Vars.ui.paused:show()
						end)
						:name("menu")
					self.flip = select_
						:button(Icon.upOpen, style, function()
							if Core.settings:getBool("console") then
								Vars.ui.consolefrag:toggleMobile()
							else
								self:toggleMenus()
							end
						end)
						:update(function(i)
							if Core.settings:getBool("console") then
								i:getStyle().imageUp = Icon.terminal
								self.shownField = true --force shown when console is enabled, because there is no other way to show/hide
							else
								i:getStyle().imageUp = if self.shownField then Icon.downOpen else Icon.upOpen
							end
						end)
						:get()
					self.flip.name = "flip"

					select_
						:button(Icon.paste, style, function()
							Vars.ui.schematics:show()
						end)
						:name("schematics")

					select_
						:button(Icon.pause, style, function()
							local state = Vars.state
							if Vars.net:active() then
								Vars.ui.listfrag:toggle()
							elseif not state.rules.pauseDisabled then
								state:set(if state:isPaused() then State.playing else State.paused)
							end
						end)
						:name("pause")
						:update(function(i)
							local state = Vars.state
							if Vars.net:active() then
								i:setDisabled(false)
								i:getStyle().imageUp = Icon.players
							else
								i:setDisabled(state.rules.pauseDisabled or (state:isCampaign() and state.afterGameOver))
								i:getStyle().imageUp = if state:isPaused() then Icon.play else Icon.pause
							end
						end)

					select_
						:button(Icon.chat, style, function()
							local ui = Vars.ui
							if Vars.net:active() and Vars.mobile then
								if ui.chatfrag:shown() then
									ui.chatfrag:hide()
								else
									ui.chatfrag:toggle()
								end
							elseif Vars.state:isCampaign() then
								ui.research:show()
							else
								ui.database:show()
							end
						end)
						:name("chat")
						:update(function(i)
							if Vars.net:active() and Vars.mobile then
								i:getStyle().imageUp = Icon.chat
							elseif Vars.state:isCampaign() then
								i:getStyle().imageUp = Icon.tree
							else
								i:getStyle().imageUp = Icon.book
							end
						end)

					select_:image():color(Pal.gray):width(4):fillY()
					--there is no back button on iOS, so the menu has to be shown at all times.
				end)
				:visibleBoolp(function(): boolean
					return OS.isIos or not Vars.control.input.logicHideHud
				end)

			cont:row()
			cont:image():height(4):color(Pal.gray):fillX()
			cont:row()
		end

		cont:update(function()
			local input, scene = Core.input, Core.scene
			if
				input:keyTap(Binding.toggleMenus)
				and not Vars.ui.chatfrag:shown()
				and not scene:hasDialog()
				and not scene:hasField()
			then
				Core.settings:getBoolOnce("ui-hidden", function()
					Vars.ui:announce(Core.bundle:format("showui", { Binding.toggleMenus.value.key:toString(), 11 }))
				end)
				self:toggleMenus()
			end

			if
				input:keyTap(Binding.skipWave)
				and self:canSkipWave()
				and not scene:hasDialog()
				and not scene:hasField()
			then
				skipWave()
			end
		end)

		local wavesMain: any, editorMain: any = Table.new(), Table.new()

		--this may seem insane, but adding an empty element of a specific height to this stack fixes layout issues on mobile.
		local spacer: any = Element.new()
		spacer.visibleField = false
		spacer.touchableField = Touchable.disabled
		function spacer.getPrefHeight(): number
			return Scl.scl(123)
		end

		cont:stack({ wavesMain, editorMain, spacer }):name("waves/editor")

		wavesMain:visible(function(): boolean
			return self:shown() and not Vars.state:isEditor()
		end)
		wavesMain:top():left().name = "waves"

		wavesMain
			:tableCons(function(s: any)
				--wave info button with text
				s:add(self:makeStatusTable()):grow():name("status")

				local rightStyle: any = ImageButton.ImageButtonStyle.new()
				rightStyle.over = Tex.buttonRightOver
				rightStyle.down = Tex.buttonRightDown
				rightStyle.up = Tex.buttonRight
				rightStyle.disabled = Tex.buttonRightDisabled
				rightStyle.imageDisabledColor = Color.clear
				rightStyle.imageUpColor = Color.white

				--table with button to skip wave
				s:button(Icon.play, rightStyle, 30, skipWave)
					:growY()
					:fillX()
					:right()
					:width(40)
					:disabledBoolf(function(): boolean
						return not self:canSkipWave()
					end)
					:name("skip")
					:get()
					:toBack()
			end)
			:width(dsize * 5 + 4)
			:name("statustable")

		wavesMain:row()

		self:addInfoTable(wavesMain:table():width(dsize * 5 + 4):left():get())

		editorMain.name = "editor"
		editorMain
			:table(Tex.buttonEdge4, function(t: any)
				t.name = "teams"

				t:top()
					:tableCons(function(teams: any)
						teams:left()
						for _, team in Team.baseTeams do
							local button = teams
								:button(Tex.whiteui, Styles.clearNoneTogglei, 33, function()
									Call.setPlayerTeamEditor(Vars.player, team)
								end)
								:size(45)
								:margin(6)
								:get()
							button:getImageCell():grow()
							button:getStyle().imageUpColor = team.color
							button:update(function()
								button:setChecked(Vars.player.team == team)
							end)
						end

						teams
							:button(Icon.downOpen, Styles.emptyi, function()
								Core.settings:put(
									"editor-blocks-shown",
									not Core.settings:getBool("editor-blocks-shown")
								)
							end)
							:size(45)
							:update(function(m)
								m:getStyle().imageUp = if Core.settings:getBool("editor-blocks-shown")
									then Icon.upOpen
									else Icon.downOpen
							end)
					end)
					:top()
					:left()
					:row()

				t:collapser(function(into: any)
					self:addBlockSelection(into)
				end, function(): boolean
					return Core.settings:getBool("editor-blocks-shown")
				end)
			end)
			:width(dsize * 5 + 4)
			:top()
		if Vars.mobile then
			-- what has these methods is a MobileInput
			editorMain:row():spacerY(function(): number
				local mob = Vars.control.input
				if mob.hasSchematic ~= nil and Core.settings:getBool("editor-blocks-shown") then
					if Core.graphics:isPortrait() then
						return f32(f32(Core.graphics:getHeight() / 2) / Scl.scl(1))
					end
					if mob:hasSchematic() then
						return 156
					end
					if mob:showCancel() then
						return 50
					end
				end
				return 0
			end)
		end

		editorMain:row():add():growY()
		editorMain:visible(function(): boolean
			return self:shown() and Vars.state:isEditor()
		end)

		--fps display
		cont:tableCons(function(info: any)
			local function client(): boolean
				return Vars.net:client()
			end
			info.name = "fps/ping"
			info.touchableField = Touchable.disabled
			info:top():left():margin(4):visible(function(): boolean
				return Core.settings:getBool("fps") and self:shown()
			end)
			local fps = IntFormat.new("fps")
			local ping = IntFormat.new("ping")
			local tps = IntFormat.new("tps")
			local mem = IntFormat.new("memory")
			local memnative = IntFormat.new("memory2")

			info:label(function(): string
				return fps:get(Core.graphics:getFramesPerSecond())
			end)
				:left()
				:style(Styles.outlineLabel)
				:name("fps")
			info:row()

			if Vars.android then
				info:label(function(): string
					return memnative:get(
						Core.app:getJavaHeap() // 1024 // 1024,
						Core.app:getNativeHeap() // 1024 // 1024
					)
				end)
					:left()
					:style(Styles.outlineLabel)
					:name("memory2")
			else
				info:label(function(): string
					return mem:get(Core.app:getJavaHeap() // 1024 // 1024)
				end)
					:left()
					:style(Styles.outlineLabel)
					:name("memory")
			end
			info:row()

			info:label(function(): string
				return ping:get(Vars.netClient:getPing())
			end)
				:visibleBoolp(client)
				:left()
				:style(Styles.outlineLabel)
				:name("ping")
				:row()
			info:label(function(): string
				return tps:get(if Vars.state.serverTps == -1 then 60 else Vars.state.serverTps)
			end)
				:visibleBoolp(client)
				:left()
				:style(Styles.outlineLabel)
				:name("tps")
				:row()
		end)
			:top()
			:left()
	end)

	--core info
	parent:fill(function(t: any)
		t:top()

		if Core.settings:getBool("macnotch") then
			t:margin(Vars.macNotchHeight)
		end

		t:visible(function(): boolean
			return self:shown()
		end)

		t.name = "coreinfo"

		t:collapser(function(v: any)
			v:add():height(pauseHeight)
		end, function(): boolean
			return not Vars.netServer:isWaitingForPlayers() and (Vars.state:isPaused() or self.pauseDisableDur > 0)
		end):row()

		t:tableCons(function(c: any)
			--core items
			c:top()
				:collapser(self.coreItems, function(): boolean
					return Core.settings:getBool("coreitems") and not Vars.mobile and self:shown()
				end)
				:fillX()
				:row()

			local notifDuration = 240

			Events.run(EventType.Trigger.teamCoreDamage, function()
				self.coreAttackTime = notifDuration
			end)
			Events.on(EventType.ResetEvent, function()
				self.coreAttackTime = 0
			end)

			--'core is under attack' table
			c:collapser(
				function(top: any)
					top:background(Styles.black6)
						:add("@coreattack")
						:pad(8)
						:with(function(co)
							co:tapped(function()
								local control = Vars.control
								if control.lastDamagedCore ~= nil then
									control.input:panCamera(Tmp.v1:set(control.lastDamagedCore))
								end
							end)
							co:addListener(HandCursorListener.new())
						end)
						:update(function(label)
							label.color:set(Color.orange):lerp(Color.scarlet, Mathf.absin(Time.time, 2, 1))
						end)
				end,
				true,
				function(): boolean
					local state = Vars.state
					if state:isMenu() or not Vars.player.team:data():hasCore() then
						self.coreAttackTime = 0
						return false
					end
					if not self:shown() or state:isPaused() then
						return false
					end

					self.coreAttackTime = f32(self.coreAttackTime - Time.delta)
					return self.coreAttackTime > 0
				end
			)
				:touchable(Touchable.disabled)
				:fillX()
				:row()
		end):row()

		local bossText = Core.bundle:get("guardian")
		local maxBosses = 6

		t:tableCons(function(v: any)
			local bar = Bar.new(function(): string
				local bosses = Vars.state.teams.bosses
				local bossb = {}
				for i = 0, math.min(bosses.size, maxBosses) - 1 do
					table.insert(bossb, bosses:get(i).type:emoji())
				end
				if bosses.size > maxBosses then
					table.insert(bossb, "[accent]+[]")
				end
				return table.concat(bossb) .. " " .. bossText
			end, function(): any
				return Pal.health
			end, function(): number
				if Vars.state:boss() == nil then
					return 0
				end
				local max, val = 0, 0
				for _, boss in Vars.state.teams.bosses do
					max = f32(max + boss.maxHealth)
					val = f32(val + boss.health)
				end
				return if max == 0 then 0 else f32(val / max)
			end)
			v:margin(10):add(bar:blink(Color.white):outline(Color.new(0, 0, 0, 0.6), 7)):grow()
		end)
			:fillX()
			:width(320)
			:height(60)
			:name("boss")
			:visibleBoolp(function(): boolean
				return Vars.state.rules.waves
					and Vars.state:boss() ~= nil
					and not (Vars.mobile and Core.graphics:isPortrait())
			end)
			:padTop(7)
			:row()

		t:table(Styles.black3, function(p: any)
			p:margin(4)
				:label(function(): string
					return self.hudText
				end)
				:style(Styles.outlineLabel)
		end)
			:touchable(Touchable.disabled)
			:with(function(p)
				self.hudLabel = p
			end)
			:with(function(p)
				p:visible(function(): boolean
					p.color.a = Mathf.lerpDelta(p.color.a, Mathf.num(self.showHudText), f32(0.2))
					return p.color.a >= f32(0.001)
				end)
			end)
	end)

	--spawner warning
	parent:fill(function(t: any)
		t.name = "nearpoint"
		t.touchableField = Touchable.disabled
		t:table(Styles.black6, function(c: any)
			c:add("@nearpoint")
				:update(function(l)
					l:setColor(Tmp.c1:set(Color.white):lerp(Color.scarlet, Mathf.absin(Time.time, 10, 1)))
				end)
				:labelAlign(Align.center, Align.center)
		end)
			:margin(6)
			:update(function(u)
				u.color.a = Mathf.lerpDelta(u.color.a, Mathf.num(Vars.spawner:playerNear()), f32(0.1))
			end)
			:get().color.a =
			0
	end)

	--'saving' indicator
	parent:fill(function(t: any)
		t.name = "saving"
		t:bottom():visible(function(): boolean
			return Vars.control.saves:isSaving()
		end)
		t:add("@saving"):style(Styles.outlineLabel)
	end)

	self.blockfrag:build(parent)
end

-- @Remote(targets = Loc.both, forward = true, called = Loc.both)
function HudFragment.setPlayerTeamEditor(player: any, team: any)
	if Vars.state:isEditor() and player ~= nil then
		player:setTeam(team)
	end
end

function HudFragment.setHudText(self: HudFragment, text: string)
	self.showHudText = true
	self.hudText = text
end

function HudFragment.toggleHudText(self: HudFragment, shown: boolean)
	self.showHudText = shown
end

function HudFragment.scheduleToast(self: HudFragment, run: () -> ())
	local duration = 3500
	local since = Time.timeSinceMillis(self.lastToast)
	if since > duration then
		self.lastToast = Time.millis()
		run()
	else
		Time.runTask(f32(f32(f32(duration - since) / 1000) * 60), run)
		self.lastToast += duration
	end
end

function HudFragment.hasToast(self: HudFragment): boolean
	return f32(Time.timeSinceMillis(self.lastToast)) < 3500
end

-- container comes down from the top with table_, stays, and goes back up. gone: what is run once it has.
local function slide(container: any, table_: any, gone: (() -> ())?)
	container:top():add(table_)
	container:setTranslation(0, table_:getPrefHeight())
	container:actions({
		Actions.translateBy(0, -table_:getPrefHeight(), 1, Interp.fade),
		Actions.delay(2.5),
		--nesting actions() calls is necessary so the right prefHeight() is used
		Actions.run(function()
			local up = Actions.translateBy(0, table_:getPrefHeight(), 1, Interp.fade)
			container:actions(
				if gone == nil then { up, Actions.remove() } else { up, Actions.run(gone), Actions.remove() }
			)
		end),
	})
end

-- showToast(text), showToast(icon, text) and showToast(icon, size, text).
function HudFragment.showToast(self: HudFragment, a: any, b: any, c: string?)
	local icon: any, size: number, text: string = a, -1, b
	if b == nil then
		icon, text = Icon.ok, a
	elseif c ~= nil then
		size, text = b, c
	end
	if Vars.state:isMenu() then
		return
	end

	self:scheduleToast(function()
		Sounds.uiNotify:play()

		local table_: any = Table.new(Tex.button)
		table_:update(function()
			if Vars.state:isMenu() or not Vars.ui.hudfrag:shown() then
				table_:remove()
			end
		end)
		table_:margin(12)
		local cell = table_:image(icon):pad(3)
		if size > 0 then
			cell:size(size)
		end
		table_:add(text):wrap():width(280):get():setAlignment(Align.center, Align.center)
		table_:pack()

		--create container table which will align and move
		slide(Core.scene:table(), table_)
	end)
end

function HudFragment.showPauseDisabled(self: HudFragment)
	self.pauseDisableDur = 60
end

-- Show unlock notification for a new recipe.
function HudFragment.showUnlock(self: HudFragment, content: any)
	--some content may not have icons... yet
	--also don't play in the tutorial to prevent confusion
	if Vars.state:isMenu() then
		return
	end

	Sounds.uiNotify:play()

	--if there's currently no unlock notification...
	if self.lastUnlockTable == nil then
		self:scheduleToast(function()
			local table_: any = Table.new(Tex.button)
			table_:update(function()
				if Vars.state:isMenu() then
					table_:remove()
					self.lastUnlockLayout = nil
					self.lastUnlockTable = nil
				end
			end)
			table_:margin(12)

			local in_: any = Table.new()

			--create texture stack for displaying
			local image: any = Image.new(content.uiIcon)
			image:setScaling(Scaling.fit)

			in_:add(image):size(8 * 6):pad(2)

			--add to table
			table_:add(in_):padRight(8)
			table_:add("@unlocked")
			table_:pack()

			--create container table which will align and move
			local container = Core.scene:table()
			slide(container, table_, function()
				self.lastUnlockTable = nil
				self.lastUnlockLayout = nil
			end)

			self.lastUnlockTable = container
			self.lastUnlockLayout = in_
		end)
	else
		local layout = self.lastUnlockLayout
		--max column size
		local col = 3
		--max amount of elements minus extra 'plus'
		local cap = col * col - 1

		--get old elements
		local elements = layout:getChildren():copy()
		local esize = elements.size

		--...if it's already reached the cap, ignore everything
		if esize > cap then
			return
		end

		--get size of each element
		local size = f32(48 / math.min(elements.size + 1, col))

		layout:clearChildren()
		layout:defaults():size(size):pad(2)

		for i = 0, esize - 1 do
			layout:add(elements:get(i))

			if i % col == col - 1 then
				layout:row()
			end
		end

		--if there's space, add it
		if esize < cap then
			local image: any = Image.new(content.uiIcon)
			image:setScaling(Scaling.fit)

			layout:add(image)
		else --else, add a specific icon to denote no more space
			layout:image(Icon.add)
		end

		layout:pack()
	end
end

function HudFragment.toggleMenus(self: HudFragment)
	self.shownField = not self.shownField
end

-- The bars beside the player's icon.
local SideBar: any = setmetatable({}, Element)
SideBar.__index = SideBar
SideBar.__newindex = (Element :: any).__newindex
Class.define(SideBar, { name = "mindustry.ui.fragments.HudFragment$SideBar", super = "arc.scene.Element" })

function SideBar.new(amount: () -> number, flash: () -> boolean, flip: boolean, drawBack: boolean?, color: any?): any
	local self: any = setmetatable({}, SideBar);
	(Element :: any).construct(self)
	self.amount = amount
	self.flip = flip
	self.flash = flash
	self.drawBack = drawBack ~= false
	self.last, self.blink, self.value = 0, 0, 0

	self:setColor(color or Pal.health)
	return self
end

local function unbounded(x: number): boolean
	return x ~= x or x == math.huge or x == -math.huge
end

function SideBar.draw(self: any)
	local next_ = f32(self.amount())

	if unbounded(next_) then
		next_ = 1
	end

	if next_ < self.last and self.flash() then
		self.blink = 1
	end

	self.blink = Mathf.lerpDelta(self.blink, 0, f32(0.2))
	self.value = Mathf.lerpDelta(self.value, next_, f32(0.15))
	self.last = next_

	if unbounded(self.value) then
		self.value = 1
	end

	if self.drawBack then
		self:drawInner(Pal.darkishGray, 1)
	end
	self:drawInner(Tmp.c1:set(self.color):lerp(Color.white, self.blink), self.value)
end

function SideBar.drawInner(self: any, color: any, fract: number)
	if fract < 0 then
		return
	end

	fract = Mathf.clamp(fract)
	local x, y, width, height = self.x, self.y, self.width, self.height
	if self.flip then
		x = f32(x + width)
		width = -width
	end

	local stroke = f32(width * f32(0.35))
	local bh = f32(height / 2)
	Draw.color(color, self.parentAlpha)

	local f1, f2 = math.min(f32(fract * 2), 1), f32(f32(fract - 0.5) * 2)

	local bo = f32(-f32(1 - f1) * f32(width - stroke))

	Fill.quad(
		x,
		y,
		f32(x + stroke),
		y,
		f32(f32(x + width) + bo),
		f32(y + f32(bh * f1)),
		f32(f32(f32(x + width) - stroke) + bo),
		f32(y + f32(bh * f1))
	)

	if f2 > 0 then
		local bx = f32(x + f32(f32(width - stroke) * f32(1 - f2)))
		Fill.quad(
			f32(x + width),
			f32(y + bh),
			f32(f32(x + width) - stroke),
			f32(y + bh),
			bx,
			f32(y + f32(height * fract)),
			f32(bx + stroke),
			f32(y + f32(height * fract))
		)
	end

	Draw.reset()

	-- Java moves the element itself for this, and back: what rounding that leaves in x stays.
	if self.flip then
		self.x = f32(x - self.width)
	end
end

function HudFragment.makeStatusTable(self: HudFragment): any
	local table_: any = Table.new(Tex.wavepane)

	local wavef = IntFormat.new("wave")
	local wavefc = IntFormat.new("wave.cap")
	local enemyf = IntFormat.new("wave.enemy")
	local enemiesf = IntFormat.new("wave.enemies")
	local enemycf = IntFormat.new("wave.enemycore")
	local enemycsf = IntFormat.new("wave.enemycores")
	local waitingf = IntFormat.new("wave.waiting", function(i: number): string
		local m = Num.idiv(i, 60)
		local s = Num.imod(i, 60)
		if m > 0 then
			return m .. ":" .. (if s < 10 then "0" else "") .. s
		end
		return tostring(s)
	end)

	table_.touchableField = Touchable.enabled

	table_.name = "waves"

	table_:marginTop(0):marginBottom(4):marginLeft(4)

	local back: any = Element.new()
	function back.draw(e: any)
		local cx, cy = f32(e.x + f32(e.width / 2)), f32(e.y + f32(e.height / 2))
		Draw.color(Pal.darkerGray, e.parentAlpha)
		Fill.poly(cx, cy, 6, f32(e.height / Mathf.sqrt3))
		Draw.reset()
		Drawf.shadow(cx, cy, f32(e.height * f32(1.13)), e.parentAlpha)
	end

	table_
		:stack({
			back,
			Table.new(function(t: any)
				local bw = 40
				local pad = -20
				t:margin(0)
				t:clicked(function()
					local player = Vars.player
					if not player:dead() and Vars.mobile then
						Call.unitClear(player)
						local input = Vars.control.input
						input.recentRespawnTimer = 1
						input.controlledType = nil
						input.droppingItem = false
					end
				end)

				local shieldFrac = 0
				local function playerHasPayloads(): boolean
					local unit = Vars.player.unit
					return EntityProcess.is(unit, "PayloadComp") and not unit.payloads:isEmpty()
				end
				local function playerPayloadCapacityUsed(): number
					local unit = Vars.player.unit
					return if EntityProcess.is(unit, "PayloadComp")
						then f32(unit:payloadUsed() / unit.type.payloadCapacity)
						else 0
				end
				local function always(): boolean
					return true
				end

				--health
				local health = SideBar.new(function(): number
					return if Vars.player:dead() then 0 else Vars.player.unit:healthf()
				end, always, true)
				--shields
				local shields = SideBar.new(function(): number
					return if Vars.player:dead() then 0 else shieldFrac
				end, always, true, false, Pal.accent)
				shields:visible(function(): boolean
					local player = Vars.player
					if player:dead() then
						return false
					end
					shields.drawBack = not playerHasPayloads()

					local ab = Structs.find(player.unit.abilities, function(a: any): boolean
						return Obj.instanceOf(a, ForceFieldAbility) or Obj.instanceOf(a, ShieldArcAbility)
					end)
					if Obj.instanceOf(ab, ForceFieldAbility) then
						shieldFrac = f32(player.unit.shield / ab.max)
						return ab.max > 0
					elseif Obj.instanceOf(ab, ShieldArcAbility) then
						shieldFrac = f32(ab.data / ab.max)
						return ab.max > 0
					else
						return false
					end
				end)
				t:stack({ health, shields }):width(bw):growY():padRight(pad)

				t:imageProv(function(): any
					return Vars.player:icon()
				end)
					:scaling(Scaling.bounded)
					:grow()
					:maxWidth(54)

				t:add(SideBar.new(function(): number
					local player = Vars.player
					return if player:dead()
						then 0
						elseif player:displayAmmo() then player.unit:ammof()
						elseif playerHasPayloads() then playerPayloadCapacityUsed()
						else player.unit:healthf()
				end, function(): boolean
					return not (Vars.player:displayAmmo() or playerHasPayloads())
				end, false))
					:width(bw)
					:growY()
					:padLeft(pad)
					:update(function(b)
						b.color:set(
							if Vars.player:displayAmmo()
								then Pal.ammo
								elseif playerHasPayloads() then Pal.items
								else Pal.health
						)
					end)

				t:getChildren():get(1):toFront()
			end),
		})
		:size(120, 80)
		:padRight(4)

	local lcell: any = nil
	local couldSkip = true

	lcell = table_
		:labelWrap(function(): string
			--update padding depend on whether the button to the right is there
			local can = self:canSkipWave()
			if can ~= couldSkip then
				if self:canSkipWave() then
					lcell:padRight(8)
				else
					lcell:padRight(-42)
				end
				table_:invalidateHierarchy()
				couldSkip = can
			end

			local state, logic, player = Vars.state, Vars.logic, Vars.player
			local rules = state.rules

			--mission overrides everything
			if rules.mission ~= nil and #rules.mission > 0 then
				return rules.mission
			end

			local builder = ""

			--objectives override mission?
			if rules.objectives:any() then
				local first = true
				for _, obj in rules.objectives do
					if not obj:qualified() or obj.hidden then
						continue
					end

					local text = obj:getText()
					if text ~= nil and text ~= "" then
						if not first then
							builder ..= "\n\n[white]"
						end
						builder ..= UI.formatIcons(text)

						first = false
					end
				end

				--TODO: display standard status when empty objective?
				if #builder > 0 then
					return builder
				end
			end

			if not player.team:activateUnitFactories() then
				builder ..= "[lightgray]" .. Core.bundle:format("rules.unitfactoryactivation.objective", {
					"[accent]" .. UI.formatTime(f32(math.max(rules:unitActivationDelay(player.team) - state.tick, 0))),
				}) .. "[white]\n"
			end

			if not rules.waves and rules.attackMode then
				local sum = math.max(
					state.teams.present:sum(function(t: any): number
						return if t.team ~= player.team then t.cores.size else 0
					end),
					1
				)
				return builder .. (if sum > 1 then enemycsf:get(sum) else enemycf:get(sum))
			end

			--do not show status after game over
			if state.afterGameOver and state:isCampaign() then
				return builder
			end

			if not rules.waves and state:isCampaign() then
				builder ..= "[lightgray]" .. Core.bundle:get("sector.curcapture")
			end

			if not rules.waves then
				return builder
			end

			if rules.winWave > 1 and rules.winWave >= state.wave then
				builder ..= wavefc:get(state.wave, rules.winWave)
			else
				builder ..= wavef:get(state.wave)
			end
			builder ..= "\n"

			if state.enemies > 0 then
				if state.enemies == 1 then
					builder ..= enemyf:get(state.enemies)
				else
					builder ..= enemiesf:get(state.enemies)
				end
				builder ..= "\n"
			end

			if rules.waveTimer then
				builder ..= if logic:isWaitingWave()
					then Core.bundle:get("wave.waveInProgress")
					else waitingf:get(Num.toInt(f32(state.wavetime / 60)))
			elseif state.enemies == 0 then
				builder ..= Core.bundle:get("waiting")
			end

			return builder
		end)
		:growX()
		:pad(8)

	table_:row()

	return table_
end

function HudFragment.addInfoTable(_self: HudFragment, table_: any)
	table_.name = "infotable"
	table_:left()

	local count = -1
	table_
		:table()
		:update(function(t)
			local unit = Vars.player.unit
			if EntityProcess.is(unit, "PayloadComp") then
				if count ~= unit:payloadUsed() then
					t:clear()
					unit:contentInfo(t, 8 * 2, 275)
					count = unit:payloadUsed()
				end
			else
				count = -1
				t:clear()
			end
		end)
		:growX()
		:visibleBoolp(function(): boolean
			local unit = Vars.player.unit
			local result = EntityProcess.is(unit, "PayloadComp") and unit:payloadUsed() > 0
			if not result then
				count = -1
			end
			return result
		end)
		:colspan(2)
	table_:row()

	local statuses = Bits.new()

	table_
		:table()
		:update(function(t)
			t:left()
			local player = Vars.player
			local applied = if player:dead() then nil else player.unit:statusBits()
			if not statuses:equals(applied) then
				t:clear()

				if applied ~= nil then
					for _, effect in Vars.content:statusEffects() do
						if applied:get(effect.id) and effect.uiIcon:found() then
							t:image(effect.uiIcon)
								:scaling(Scaling.fit)
								:size(Vars.iconMed)
								:get()
								:addListener(Tooltip.new(function(l: any)
									l:label(function(): string
										if player:dead() then
											return ""
										end
										local duration = player.unit:getDuration(effect)
										return effect.localizedName
											.. " [lightgray]"
											.. (if duration >= FLOAT_MAX then "∞" else UI.formatTime(duration))
									end):style(Styles.outlineLabel)
								end))
						end
					end

					statuses:setBits(applied)
				else
					statuses:clear()
				end
			end
		end)
		:left()
end

function HudFragment.canSkipWave(_self: HudFragment): boolean
	local state, net = Vars.state, Vars.net
	return state.rules.waves
		and state.rules.waveSending
		and ((net:server() or Vars.player.admin or OwnedCampaign.ask ~= nil) or not Vars.net:active())
		and state.enemies == 0
		and not Vars.spawner:isSpawning()
end

function HudFragment.shown(self: HudFragment): boolean
	return self.shownField and not Vars.control.input.logicHideHud and not OwnedCampaign.lost()
end

return HudFragment
