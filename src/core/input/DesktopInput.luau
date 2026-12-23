--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/input/DesktopInput.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: a gesture's touchDown is touchDownGesture, as InputHandler says.

-- The handler for a mouse and a keyboard.
--
-- - lastCtrlGroup counts from 0, as upstream's does; controlGroups and controlGroupBindings are from 1.
-- - mode is nil until something sets it, as upstream's is null.
-- - Key bindings read the settings, so Binding loads with the first handler (InputHandler).
local Angles = require("../arc/math/Angles")
local Call = require("../gen/Call")
local Color = require("../arc/graphics/Color")
local Core = require("../arc/Core")
local Draw = require("../arc/graphics/g2d/Draw")
local EntityProcess = require("../entities/EntityProcess")
local EventType = require("../game/EventType")
local Events = require("../arc/Events")
local Graphics: any = require("../arc/Graphics")
local Groups = require("../gen/Groups")
local Icon = require("../gen/Icon")
local InputHandler: any = require("./InputHandler")
local IntSeq = require("../arc/struct/IntSeq")
local KeyCode: any = require("../arc/input/KeyCode")
local Lines = require("../arc/graphics/g2d/Lines")
local Mathf = require("../arc/math/Mathf")
local Num = require("../java/Num")
local Pal = require("../graphics/Pal")
local PlaceMode = require("./PlaceMode")
local Styles: any = require("../ui/Styles")
local Time = require("../arc/util/Time")
local Tmp = require("../arc/util/Tmp")
local UI = require("../core/UI")
local Vars: any = require("../Vars")
local Vec2 = require("../arc/math/geom/Vec2")
local World = require("../core/World")

local none, breaking, placing = PlaceMode.none, PlaceMode.breaking, PlaceMode.placing
local SystemCursor = Graphics.Cursor.SystemCursor
local f32 = Num.f32
local tilesize = Vars.tilesize
local maxLength = 100

-- Set as the first handler is made.
local Binding: any = nil

local DesktopInput: any = setmetatable({}, InputHandler)
DesktopInput.__index = DesktopInput

local function is(x: any, name: string): boolean
	return EntityProcess.is(x, name)
end

-- Java's Math.round(float).
local function round(x: number): number
	return math.floor(x + 0.5)
end

function DesktopInput.construct(self: any)
	Binding = (require :: any)("./Binding")
	InputHandler.construct(self)

	self.movement = Vec2.new()
	-- Current cursor type.
	self.cursorType = SystemCursor.arrow
	-- Position where the player started dragging a line.
	self.selectX, self.selectY, self.schemX, self.schemY = -1, -1, -1, -1
	-- Last known line positions.
	self.lastLineX, self.lastLineY, self.schematicX, self.schematicY = 0, 0, 0, 0
	-- Whether selecting mode is active.
	self.mode = nil
	-- Animation scale for line.
	self.selectScale = 0
	-- Selected build plan for movement.
	self.splan = nil
	-- Whether player is currently deleting removal plans.
	self.deleting, self.shouldShoot, self.panning, self.movedPlan = false, false, false, false
	-- Mouse pan speed.
	self.panScale, self.panSpeed, self.panBoostSpeed = f32(0.005), 4.5, 15
	-- Delta time between consecutive clicks.
	self.selectMillis = 0
	-- Previously selected tile.
	self.prevSelected = nil

	-- Most recently selected control group by index
	self.lastCtrlGroup = 0
	-- Time of most recent control group selection
	self.lastCtrlGroupSelectMillis = 0

	-- Time of most recent payload pickup/drop key press
	self.lastPayloadKeyTapMillis = 0
	-- Time of most recent payload pickup/drop key hold
	self.lastPayloadKeyHoldMillis = 0

	self.buildPlanMouseOffsetX, self.buildPlanMouseOffsetY = 0, 0
	self.changedCursor, self.pressedCommandRect = false, false
end

function DesktopInput.new(): any
	local self: any = setmetatable({}, DesktopInput)
	DesktopInput.construct(self)
	return self
end

function DesktopInput.showHint(self: any): boolean
	local player = Vars.player
	return Vars.ui.hudfrag:shown()
		and Core.settings:getBool("hints")
		and self.selectPlans:isEmpty()
		and not player:dead()
		and (
			not self.isBuilding and not Core.settings:getBool("buildautopause")
			or player.unit:isBuilding()
			or not player:dead() and not player.unit.spawnedByCore
		)
end

function DesktopInput.reset(self: any)
	InputHandler.reset(self)
	self.shouldShoot = false
	self.deleting = false
end

function DesktopInput.buildUI(self: any, group: any)
	--building and respawn hints
	group:fill(function(t: any)
		t.color.a = 0
		t:visible(function(): boolean
			t.color.a = Mathf.lerpDelta(t.color.a, Mathf.num(self:showHint()), f32(0.15))
			return t.color.a > f32(0.001)
		end)
		t:bottom()
		t:table(Styles.black6, function(b: any)
			local str = ""
			b:defaults():left()
			b:label(function(): string
				if not self:showHint() then
					return str
				end
				str = ""
				local bundle, player = Core.bundle, Vars.player
				local unit = player.unit
				if not self.isBuilding and not Core.settings:getBool("buildautopause") and not unit:isBuilding() then
					str ..= bundle:format("enablebuilding", { Binding.pauseBuilding.value.key:toString() })
				elseif unit:isBuilding() then
					str ..= bundle:format(
						if self.isBuilding then "pausebuilding" else "resumebuilding",
						{ Binding.pauseBuilding.value.key:toString() }
					)
					str ..= "\n" .. bundle:format("cancelbuilding", { Binding.clearBuilding.value.key:toString() })
					str ..= "\n" .. bundle:format("selectschematic", { Binding.schematicSelect.value.key:toString() })
				end
				if not player:dead() and not unit.spawnedByCore then
					str ..= (if str ~= "" then "\n" else "") .. bundle:format(
						"respawn",
						{ Binding.respawn.value.key:toString() }
					)
				end
				return str
			end):style(Styles.outlineLabel)
		end):margin(10)
	end)

	--schematic controls
	group:fill(function(t: any)
		t:visible(function(): boolean
			return Vars.ui.hudfrag:shown() and self.lastSchematic ~= nil and not self.selectPlans:isEmpty()
		end)
		t:bottom()
		t:table(Styles.black6, function(b: any)
			b:defaults():left()
			b:label(function(): string
				return Core.bundle:format(
					"schematic.flip",
					{ Binding.schematicFlipX.value.key:toString(), Binding.schematicFlipY.value.key:toString() }
				)
			end)
				:style(Styles.outlineLabel)
				:visibleBoolp(function(): boolean
					return Core.settings:getBool("hints")
				end)
			b:row()
			b:tableCons(function(a: any)
				a:button("@schematic.add", Icon.save, function()
					self:showSchematicSave()
				end)
					:colspan(2)
					:size(250, 50)
					:disabledBoolf(function(): boolean
						return self.lastSchematic == nil or self.lastSchematic.file ~= nil
					end)
			end)
		end):margin(6)
	end)
end

function DesktopInput.drawTop(self: any)
	local input, scene = Core.input, Core.scene
	if self.cursorType ~= SystemCursor.arrow and scene:hasMouse() then
		self.cursorType = SystemCursor.arrow
		Core.graphics:cursor(self.cursorType)
	end

	Lines.stroke(1)
	local cursorX = self:tileX(input:mouseX())
	local cursorY = self:tileY(input:mouseY())
	local schemX, schemY = self.schemX, self.schemY

	--draw break selection
	if self.mode == breaking then
		self:drawBreakSelection(
			self.selectX,
			self.selectY,
			cursorX,
			cursorY,
			if not (input:keyDown(Binding.schematicSelect) and schemX ~= -1 and schemY ~= -1)
				then maxLength
				else Vars.maxSchematicSize,
			false
		)
	end

	if not scene:hasKeyboard() and self.mode ~= breaking then
		if input:keyDown(Binding.schematicSelect) and schemX ~= -1 and schemY ~= -1 then
			self:drawSelection(schemX, schemY, cursorX, cursorY, Vars.maxSchematicSize)
		elseif input:keyDown(Binding.rebuildSelect) then
			self:drawRebuildSelection(schemX, schemY, cursorX, cursorY)
		end
	end

	Draw.reset()
end

function DesktopInput.drawBottom(self: any)
	local cursorX = self:tileX(Core.input:mouseX())
	local cursorY = self:tileY(Core.input:mouseY())

	--draw plan being moved
	local splan = self.splan
	if splan ~= nil then
		local valid = self:validPlace(splan.x, splan.y, splan.block, splan.rotation, splan)
		if splan.block.rotate and splan.block.drawArrow then
			self:drawArrow(splan.block, splan.x, splan.y, splan.rotation, valid)
		end

		splan.block:drawPlan(splan, self.allPlansField, valid)

		self:drawSelected(
			splan.x,
			splan.y,
			splan.block,
			if self:getPlan(splan.x, splan.y, splan.block.size, splan) ~= nil then Pal.remove else Pal.accent
		)
	end

	--draw hover plans
	if self.mode == none and not self:isPlacing() then
		local plan = self:getPlan(cursorX, cursorY)
		if plan ~= nil then
			self:drawSelected(plan.x, plan.y, if plan.breaking then plan:tile():block() else plan.block, Pal.accent)
		end
	end

	local selectPlans = self.selectPlans

	--draw schematic plans
	for i = 0, selectPlans.size - 1 do
		local plan = selectPlans:get(i)
		plan.animScale = 1
		self:drawPlan(plan)
	end

	--draw schematic plans - over version, cached results
	for i = 0, selectPlans.size - 1 do
		local plan = selectPlans:get(i)
		--use cached value from previous invocation
		self:drawOverPlan(plan, plan.cachedValid)
	end

	if Vars.player:isBuilder() then
		local block = self.block
		--draw things that may be placed soon
		if self.mode == placing and block ~= nil then
			local linePlans = self.linePlans
			for i = 0, linePlans.size - 1 do
				local plan = linePlans:get(i)
				if i == linePlans.size - 1 and plan.block.rotate and plan.block.drawArrow then
					self:drawArrow(block, plan.x, plan.y, plan.rotation)
				end
				self:drawPlan(linePlans:get(i))
			end
			-- drawPlan has just worked out whether each can be placed, where upstream asks again
			for i = 0, linePlans.size - 1 do
				local plan = linePlans:get(i)
				self:drawOverPlan(plan, plan.cachedValid)
			end
		elseif self:isPlacing() then
			local rot = if block == nil then self.rotation else block:planRotation(self.rotation)
			if block.rotate and block.drawArrow then
				self:drawArrow(block, cursorX, cursorY, rot)
			end
			Draw.color()
			local valid = self:validPlace(cursorX, cursorY, block, rot)
			self:drawPlan(cursorX, cursorY, block, rot)
			block:drawPlace(cursorX, cursorY, rot, valid)

			if block.saveConfig then
				Draw.mixcol(
					if not valid then Pal.breakInvalid else Color.white,
					f32((if not valid then f32(0.4) else f32(0.24)) + Mathf.absin(Time.globalTime, 6, f32(0.28)))
				)
				local bplan = self.bplan
				bplan:set(cursorX, cursorY, rot, block)
				bplan.config = block.lastConfig
				block:drawPlanConfig(bplan, self.allPlansField)
				bplan.config = nil
				Draw.reset()
			end

			self:drawOverlapCheck(block, cursorX, cursorY, valid)
		end
	end

	Draw.reset()
end

-- The control group of controlGroupBindings[i + 1]: makes it, or selects it.
local function controlGroup(self: any, i: number)
	local input = Core.input
	local controlGroups, selectedUnits = self.controlGroups, self.selectedUnits

	--create control group if it doesn't exist yet
	if controlGroups[i + 1] == nil then
		controlGroups[i + 1] = IntSeq.new()
	end

	local group = controlGroups[i + 1]
	local creating = input:keyDown(Binding.createControlGroup)

	--clear existing if making a new control group
	--if any of the control group edit buttons are pressed take the current selection
	if creating then
		group:clear()

		local selectedUnitIds = selectedUnits:mapInt(function(u: any): number
			return u.id
		end)
		if Core.settings:getBool("distinctcontrolgroups", true) then
			for n = 1, #InputHandler.controlGroupBindings do
				local cg = controlGroups[n]
				if cg ~= nil then
					cg:removeAll(selectedUnitIds)
				end
			end
		end
		group:addAll(selectedUnitIds)
	end

	--remove invalid units
	local j = 0
	while j < group.size do
		local u = Groups.unit:getByID(group:get(j))
		if u == nil or not u:isCommandable() or not u:isValid() then
			group:removeIndex(j)
			j -= 1
		end
		j += 1
	end

	--replace the selected units with the current control group
	if not group:isEmpty() and not creating then
		selectedUnits:clear()
		self.commandBuildings:clear()

		group:each(function(id: number)
			local unit = Groups.unit:getByID(id)
			if unit ~= nil then
				selectedUnits:add(unit)
			end
		end)

		--double tap to center camera
		if self.lastCtrlGroup == i and Time.timeSinceMillis(self.lastCtrlGroupSelectMillis) < 400 then
			local totalX, totalY = 0, 0
			for _, unit in selectedUnits do
				totalX = f32(totalX + unit.x)
				totalY = f32(totalY + unit.y)
			end
			self.panning = true
			Core.camera.position:set(f32(totalX / selectedUnits.size), f32(totalY / selectedUnits.size))
		end
		self.lastCtrlGroup = i
		self.lastCtrlGroupSelectMillis = Time.millis()
	end
end

-- What the keys of command mode do.
local function commandKeys(self: any)
	local input, camera = Core.input, Core.camera
	local selectedUnits, commandBuildings = self.selectedUnits, self.commandBuildings
	local data = Vars.player.team:data()

	if input:keyTap(Binding.selectAllUnits) then
		selectedUnits:clear()
		commandBuildings:clear()
		if input:keyDown(Binding.selectAcrossScreen) then
			local r = camera:bounds(Tmp.r1)
			selectedUnits:set(self:selectedCommandUnits(r.x, r.y, r.width, r.height):removeAll(function(u: any): boolean
				return not u.type.controlSelectGlobal
			end))
		else
			for _, unit in data.units do
				if unit:isCommandable() and unit.type.controlSelectGlobal then
					selectedUnits:add(unit)
				end
			end
		end
	end

	if input:keyTap(Binding.selectAllUnitTransport) then
		selectedUnits:clear()
		commandBuildings:clear()
		if input:keyDown(Binding.selectAcrossScreen) then
			local r = camera:bounds(Tmp.r1)
			selectedUnits:set(self:selectedCommandUnits(r.x, r.y, r.width, r.height, function(u: any): boolean
				return is(u, "PayloadComp")
			end))
		else
			for _, unit in data.units do
				if unit:isCommandable() and is(unit, "PayloadComp") then
					selectedUnits:add(unit)
				end
			end
		end
	end

	if input:keyTap(Binding.selectAllUnitFactories) then
		selectedUnits:clear()
		commandBuildings:clear()
		for _, build in data.buildings do
			if build:isCommandable() then
				commandBuildings:add(build)
			end
		end
		if input:keyDown(Binding.selectAcrossScreen) then
			camera:bounds(Tmp.r1)
			commandBuildings:retainAll(function(b: any): boolean
				local size = b:hitSize()
				return Tmp.r1:overlaps(f32(b.x - f32(size / 2)), f32(b.y - f32(size / 2)), size, size)
			end)
		end
	end

	for i, key in InputHandler.controlGroupBindings do
		if input:keyTap(key) then
			controlGroup(self, i - 1)
		end
	end
end

function DesktopInput.update(self: any)
	InputHandler.update(self)

	local input, scene, camera = Core.input, Core.scene, Core.camera
	local player, state, ui, net = Vars.player, Vars.state, Vars.ui, Vars.net

	if net:active() and input:keyTap(Binding.playerList) then
		local focus = scene:getKeyboardFocus()
		if focus == nil or focus:isDescendantOf(ui.listfrag.content) or focus:isDescendantOf(ui.minimapfrag.elem) then
			ui.listfrag:toggle()
		end
	end

	local locked = self:locked()
	local panCam = false
	local camSpeed = f32((if not input:keyDown(Binding.boost) then self.panSpeed else self.panBoostSpeed) * Time.delta)
	local detached = Core.settings:getBool("detach-camera", false)

	if not scene:hasField() and not scene:hasDialog() then
		if input:keyTap(Binding.debugHitboxes) then
			Core.settings:toggle("drawhitboxes")
		end

		if
			input:keyTap(Binding.teleportCursor)
			and (state.rules.editor or state.rules.infiniteResources)
			and not net:client()
		then
			if player:dead() then
				camera.position:set(input:mouseWorld())
			else
				player.unit:set(input:mouseWorld())
			end
		end

		if input:keyTap(Binding.detachCamera) then
			detached = not detached
			Core.settings:put("detach-camera", detached)
			if not detached then
				self.panning = false
			end
			self.spectating = nil
		end

		if input:keyDown(Binding.pan) then
			panCam = true
			self.panning = true
			self.spectating = nil
		end

		if
			math.abs(input:axis(Binding.moveX)) > 0
			or math.abs(input:axis(Binding.moveY)) > 0
			or input:keyDown(Binding.mouseMove)
		then
			self.panning = false
			self.spectating = nil
		end
	end

	self.panning = self.panning or detached

	if not locked then
		if
			(player:dead() or state:isPaused() or detached)
			and not ui.chatfrag:shown()
			and not scene:hasField()
			and not scene:hasDialog()
		then
			if input:keyDown(Binding.mouseMove) then
				panCam = true
			end

			camera.position:add(
				Tmp.v1:setZero():add(input:axis(Binding.moveX), input:axis(Binding.moveY)):nor():scl(camSpeed)
			)
		elseif (not player:dead() or self.spectating ~= nil) and not self.panning then
			--TODO do not pan
			local corePanTeam = if state.won then state.rules.waveTeam else player.team
			local lastCore = corePanTeam:data().lastCore
			local panTarget = if state.gameOver
					and not state.rules.pvp
					and lastCore ~= nil
				then lastCore
				elseif self.spectating ~= nil then self.spectating
				else player

			camera.position:lerpDelta(panTarget, if Core.settings:getBool("smoothcamera") then f32(0.08) else 1)
		end

		if panCam then
			local position, graphics, panScale = camera.position, Core.graphics, self.panScale
			position.x = f32(
				position.x
					+ f32(Mathf.clamp(f32(f32(input:mouseX() - graphics:getWidth() / 2) * panScale), -1, 1) * camSpeed)
			)
			position.y = f32(
				position.y
					+ f32(Mathf.clamp(f32(f32(input:mouseY() - graphics:getHeight() / 2) * panScale), -1, 1) * camSpeed)
			)
		end
	end

	self.shouldShoot = not scene:hasMouse() and not locked and not state:isEditor()

	if
		not locked
		and self.block == nil
		and not scene:hasField()
		and not scene:hasDialog()
		--disable command mode when player unit can boost and command mode binding is the same
		and not (
			not player:dead()
			and player.unit.type.canBoost
			and Binding.commandMode.value.key == Binding.boost.value.key
		)
	then
		if Core.settings:getBool("commandmodehold") then
			self.commandMode = input:keyDown(Binding.commandMode)
		elseif input:keyTap(Binding.commandMode) then
			self.commandMode = not self.commandMode
		end
	else
		self.commandMode = false
	end

	--validate commanding units
	self.selectedUnits:removeAll(function(u: any): boolean
		return not u:allowCommand() or not u:isValid() or u.team ~= player.team
	end)

	if self.commandMode and not scene:hasField() and not scene:hasDialog() then
		commandKeys(self)
	end

	if not scene:hasMouse() and not locked and state.rules.possessionAllowed then
		if input:keyDown(Binding.control) and input:keyTap(Binding.select) then
			local on = self:selectedUnit()
			local build = self:selectedControlBuild()
			if on ~= nil then
				Call.unitControl(player, on)
				self.shouldShoot = false
				self.recentRespawnTimer = 1
			elseif build ~= nil then
				Call.buildingControlSelect(player, build)
				self.recentRespawnTimer = 1
			end
		end
	end

	if not player:dead() and not state:isPaused() and not scene:hasField() and not locked then
		self:updateMovement(player.unit)

		if input:keyTap(Binding.respawn) then
			self.controlledType = nil
			self.recentRespawnTimer = 1
			self.droppingItem = false
			Call.unitClear(player)
		end
	end

	if state:isGame() and not scene:hasDialog() and not scene:hasField() then
		if input:keyTap(Binding.minimap) then
			ui.minimapfrag:toggle()
		end
		if input:keyTap(Binding.planetMap) and state:isCampaign() then
			ui.planet:toggle()
		end
		if input:keyTap(Binding.research) and state:isCampaign() then
			ui.research:toggle()
		end
		if input:keyTap(Binding.schematicMenu) then
			ui.schematics:toggle()
		end

		if input:keyTap(Binding.toggleBlockStatus) then
			Core.settings:put("blockstatus", not Core.settings:getBool("blockstatus"))
		end

		if input:keyTap(Binding.togglePowerLines) then
			if Core.settings:getInt("lasersopacity") == 0 then
				Core.settings:put("lasersopacity", Core.settings:getInt("preferredlaseropacity", 100))
			else
				Core.settings:put("preferredlaseropacity", Core.settings:getInt("lasersopacity"))
				Core.settings:put("lasersopacity", 0)
			end
		end
	end

	if state:isMenu() or scene:hasDialog() then
		if not input:keyDown(Binding.select) then
			player.shooting = false
		end
		if self.mode == breaking and not input:keyDown(Binding.breakBlock) then
			self.mode = none
		end
		if self.mode == placing and not input:keyDown(Binding.select) then
			self.mode = none
		end

		return
	end

	--zoom camera
	if
		(not scene:hasScroll() or input:keyDown(Binding.diagonalPlacement))
		and not ui.chatfrag:shown()
		and not ui.consolefrag:shown()
		and math.abs(input:axisTap(Binding.zoom)) > 0
		and not input:keyDown(Binding.rotatePlaced)
		and (
			input:keyDown(Binding.diagonalPlacement)
			or not Binding.zoom.value:equals(Binding.rotate.value)
			or (
				(not player:isBuilder() or not self:isPlacing() or not self.block.rotate)
				and self.selectPlans:isEmpty()
			)
		)
	then
		Vars.renderer:scaleCamera(input:axisTap(Binding.zoom))
	end

	if input:keyTap(Binding.select) and not scene:hasMouse() then
		local selected = Vars.world:tileWorld(input:mouseWorldX(), input:mouseWorldY())
		if selected ~= nil then
			Call.tileTap(player, selected)
		end
	end

	if input:keyTap(Binding.ping) and not scene:hasMouse() and not scene:hasKeyboard() then
		if input:ctrl() then
			ui:showTextInput("", "@ping.text", Vars.maxPingTextLength, "", function(result: string)
				Call.pingLocation(Vars.player, input:mouseWorldX(), input:mouseWorldY(), UI.formatIcons(result))
			end)
		else
			Call.pingLocation(Vars.player, input:mouseWorldX(), input:mouseWorldY(), nil)
		end
	end

	if input:keyRelease(Binding.select) and self.commandRect then
		self:selectUnitsRect()
	end

	if player:dead() or locked then
		self.cursorType = SystemCursor.arrow
		if not locked then
			self:pollInputNoPlayer()
		end
	else
		self:pollInputPlayer()
	end

	if input:keyRelease(Binding.select) then
		player.shooting = false
	end

	if not scene:hasMouse() and not ui.minimapfrag:shown() then
		Core.graphics:cursor(self.cursorType)
		self.changedCursor = self.cursorType ~= SystemCursor.arrow
	else
		self.cursorType = SystemCursor.arrow
		if self.changedCursor then
			Core.graphics:cursor(SystemCursor.arrow)
			self.changedCursor = false
		end
	end
end

function DesktopInput.useSchematic(self: any, schem: any, checkHidden: boolean?)
	self.block = nil
	self.schematicX = self:tileX(self:getMouseX())
	self.schematicY = self:tileY(self:getMouseY())

	self.selectPlans:clear()
	self.selectPlans:addAll(
		Vars.schematics:toPlans(
			schem,
			self.schematicX,
			self.schematicY,
			if checkHidden == nil then true else checkHidden
		)
	)
	self.mode = none
end

function DesktopInput.isBreaking(self: any): boolean
	return self.mode == breaking
end

function DesktopInput.buildPlacementUI(_self: any, table_: any)
	table_:left():margin(0):defaults():size(48):left()

	local function campaign(): boolean
		return Vars.state:isCampaign()
	end

	table_
		:button(Icon.paste, Styles.clearNonei, function()
			Vars.ui.schematics:show()
		end)
		:tooltip("@schematics")

	table_
		:button(Icon.book, Styles.clearNonei, function()
			Vars.ui.database:show()
		end)
		:tooltip("@database")

	table_
		:button(Icon.tree, Styles.clearNonei, function()
			Vars.ui.research:show()
		end)
		:visibleBoolp(campaign)
		:tooltip("@research")

	table_
		:button(Icon.map, Styles.clearNonei, function()
			Vars.ui.planet:show()
		end)
		:visibleBoolp(campaign)
		:tooltip("@planetmap")
end

function DesktopInput.pollInputNoPlayer(self: any)
	local input = Core.input
	if input:keyTap(Binding.select) and not Core.scene:hasMouse() then
		self.tappedOne = false

		local selected = self:tileAt(input:mouseX(), input:mouseY())

		if self.commandMode then
			self.commandRect = true
			self.commandRectX = input:mouseWorldX()
			self.commandRectY = input:mouseWorldY()
		elseif selected ~= nil then
			self:tileTapped(selected.build)
		end
	end
end

--player input: for controlling the player unit (will crash if the unit is not present)
function DesktopInput.pollInputPlayer(self: any)
	local input, scene = Core.input, Core.scene
	local player, ui = Vars.player, Vars.ui
	if scene:hasField() then
		return
	end

	local selected = self:tileAt(input:mouseX(), input:mouseY())
	local cursorX = self:tileX(input:mouseX())
	local cursorY = self:tileY(input:mouseY())
	local rawCursorX, rawCursorY = World.toTile(input:mouseWorld().x), World.toTile(input:mouseWorld().y)
	local selectPlans, linePlans = self.selectPlans, self.linePlans

	--automatically pause building if the current build queue is empty
	if Core.settings:getBool("buildautopause") and self.isBuilding and not player.unit:isBuilding() then
		self.isBuilding = false
		self.buildWasAutoPaused = true
	end

	if not selectPlans:isEmpty() then
		local shiftX, shiftY = rawCursorX - self.schematicX, rawCursorY - self.schematicY

		selectPlans:each(function(s: any)
			s.x += shiftX
			s.y += shiftY
		end)

		self.schematicX += shiftX
		self.schematicY += shiftY
	end

	if
		input:keyTap(Binding.deselect)
		and not ui.minimapfrag:shown()
		and not self:isPlacing()
		and player.unit.plans:isEmpty()
		and not self.commandMode
	then
		player.unit.mineTile = nil
	end

	if input:keyTap(Binding.clearBuilding) and not player:dead() then
		player.unit:clearBuilding()
	end

	if
		(input:keyTap(Binding.schematicSelect) or input:keyTap(Binding.rebuildSelect))
		and not scene:hasKeyboard()
		and self.mode ~= breaking
	then
		self.schemX = rawCursorX
		self.schemY = rawCursorY
	end

	if input:keyTap(Binding.clearBuilding) or self:isPlacing() then
		self.lastSchematic = nil
		selectPlans:clear()
	end

	if
		not scene:hasKeyboard()
		and self.selectX == -1
		and self.selectY == -1
		and self.schemX ~= -1
		and self.schemY ~= -1
	then
		if input:keyRelease(Binding.schematicSelect) then
			self.lastSchematic = Vars.schematics:create(self.schemX, self.schemY, rawCursorX, rawCursorY)
			self:useSchematic(self.lastSchematic)
			if selectPlans:isEmpty() then
				self.lastSchematic = nil
			end
			if not input:keyDown(Binding.rebuildSelect) then
				self.schemX = -1
				self.schemY = -1
			end
		elseif input:keyRelease(Binding.rebuildSelect) then
			self:rebuildArea(self.schemX, self.schemY, rawCursorX, rawCursorY)
			if not input:keyDown(Binding.schematicSelect) then
				self.schemX = -1
				self.schemY = -1
			end
		end
	end

	if not selectPlans:isEmpty() then
		if input:keyTap(Binding.schematicFlipX) then
			self:flipPlans(selectPlans, true)
		end

		if input:keyTap(Binding.schematicFlipY) then
			self:flipPlans(selectPlans, false)
		end
	end

	if self.splan ~= nil then
		local splan = self.splan
		local x = round(f32(f32(input:mouseWorld().x + self.buildPlanMouseOffsetX) / tilesize))
		local y = round(f32(f32(input:mouseWorld().y + self.buildPlanMouseOffsetY) / tilesize))
		if splan.x ~= x or splan.y ~= y then
			splan.x = x
			splan.y = y
			self.movedPlan = true
		end
	end

	if self.block == nil or self.mode ~= placing then
		linePlans:clear()
	end

	if input:keyTap(Binding.pauseBuilding) then
		self.isBuilding = not self.isBuilding
		self.buildWasAutoPaused = false

		if self.isBuilding then
			player.shooting = false
		end
	end

	if
		self:isPlacing()
		and self.mode == placing
		and (
			cursorX ~= self.lastLineX
			or cursorY ~= self.lastLineY
			or input:keyTap(Binding.diagonalPlacement)
			or input:keyRelease(Binding.diagonalPlacement)
		)
	then
		self:updateLine(self.selectX, self.selectY)
		self.lastLineX = cursorX
		self.lastLineY = cursorY
	end

	if input:keyRelease(Binding.select) and not scene:hasMouse() then
		local plan = self:getPlan(cursorX, cursorY)

		if plan ~= nil and not self.movedPlan then
			--move selected to front
			local plans = player.unit.plans
			local index = plans:indexOf(plan, true)
			if index ~= -1 then
				plans:removeIndex(index)
				plans:addFirst(plan)
			end
		end
	end

	if input:keyTap(Binding.select) and not scene:hasMouse() then
		self.tappedOne = false
		local plan = self:getPlan(cursorX, cursorY)

		if input:keyDown(Binding.breakBlock) then
			self.mode = none
		elseif not selectPlans:isEmpty() then
			self:flushPlans(selectPlans)
			self.movedPlan = true
		elseif self:isPlacing() then
			self.selectX = cursorX
			self.selectY = cursorY
			self.lastLineX = cursorX
			self.lastLineY = cursorY
			self.mode = placing
			self:updateLine(self.selectX, self.selectY)
		elseif
			plan ~= nil
			and not plan.breaking
			and self.mode == none
			and not plan.initialized
			and plan.progress <= 0
		then
			self.splan = plan
			self.movedPlan = false
			self.buildPlanMouseOffsetX = f32(plan.x * tilesize - input:mouseWorld().x)
			self.buildPlanMouseOffsetY = f32(plan.y * tilesize - input:mouseWorld().y)
		elseif plan ~= nil and plan.breaking then
			self.deleting = true
		elseif self.commandMode then
			self.commandRect = true
			self.commandRectX = input:mouseWorldX()
			self.commandRectY = input:mouseWorldY()
		elseif not self:checkConfigTap() and selected ~= nil and not self:tryRepairDerelict(selected) then
			--only begin shooting if there's no cursor event
			if
				not self:tryTapPlayer(input:mouseWorld().x, input:mouseWorld().y)
				and not self:tileTapped(selected.build)
				and not player.unit:activelyBuilding()
				and not self.droppingItem
				and not (self:tryStopMineTile(selected) or (not Core.settings:getBool("doubletapmine") or selected == self.prevSelected and Time.timeSinceMillis(
					self.selectMillis
				) < 500) and self:tryBeginMine(selected))
				and not scene:hasKeyboard()
			then
				player.shooting = self.shouldShoot
			end
		elseif not scene:hasKeyboard() then --if it's out of bounds, shooting is just fine
			player.shooting = self.shouldShoot
		end
		self.selectMillis = Time.millis()
		self.prevSelected = selected
	elseif input:keyTap(Binding.deselect) and self:isPlacing() then
		self.block = nil
		self.mode = none
	elseif input:keyTap(Binding.deselect) and not selectPlans:isEmpty() then
		selectPlans:clear()
		self.lastSchematic = nil
	elseif
		input:keyTap(Binding.breakBlock)
		and not scene:hasMouse()
		and player:isBuilder()
		and not self.commandMode
	then
		--is recalculated because setting the mode to breaking removes potential multiblock cursor offset
		self.deleting = false
		self.mode = breaking
		self.selectX = self:tileX(input:mouseX())
		self.selectY = self:tileY(input:mouseY())
		self.schemX = rawCursorX
		self.schemY = rawCursorY
	end

	if input:keyDown(Binding.select) and self.mode == none and not self:isPlacing() and self.deleting then
		local plan = self:getPlan(cursorX, cursorY)
		if plan ~= nil and plan.breaking then
			player.unit.plans:remove(plan)
		end
	else
		self.deleting = false
	end

	if self.mode == placing and self.block ~= nil then
		if
			not self.overrideLineRotation
			and not input:keyDown(Binding.diagonalPlacement)
			and (self.selectX ~= cursorX or self.selectY ~= cursorY)
			and Num.toInt(input:axisTap(Binding.rotate)) ~= 0
		then
			self.rotation =
				Num.imod(Num.toInt(f32(f32(Angles.angle(self.selectX, self.selectY, cursorX, cursorY) + 45) / 90)), 4)
			self.overrideLineRotation = true
		end
	else
		self.overrideLineRotation = false
	end

	if input:keyRelease(Binding.breakBlock) and input:keyDown(Binding.schematicSelect) and self.mode == breaking then
		self.lastSchematic = Vars.schematics:create(self.schemX, self.schemY, rawCursorX, rawCursorY)
		self.schemX = -1
		self.schemY = -1
	end

	if input:keyRelease(Binding.breakBlock) or input:keyRelease(Binding.select) then
		if self.mode == placing and self.block ~= nil then --touch up while placing, place everything in selection
			if input:keyDown(Binding.boost) then
				self:flushPlansReverse(linePlans)
			else
				self:flushPlans(linePlans)
			end

			linePlans:clear()
			Events.fire(EventType.LineConfirmEvent.new())
		elseif self.mode == breaking then --touch up while breaking, break everything in selection
			self:removeSelection(
				self.selectX,
				self.selectY,
				cursorX,
				cursorY,
				if not input:keyDown(Binding.schematicSelect) then maxLength else Vars.maxSchematicSize
			)
			if self.lastSchematic ~= nil then
				self:useSchematic(self.lastSchematic)
				self.lastSchematic = nil
			end
		end
		self.selectX = -1
		self.selectY = -1

		self:tryDropItems(if selected == nil then nil else selected.build, input:mouseWorld().x, input:mouseWorld().y)

		local splan = self.splan
		if splan ~= nil then
			if self:getPlan(splan.x, splan.y, splan.block.size, splan) ~= nil then
				player.unit.plans:remove(splan, true)
			end

			if input:ctrl() then
				self.inv:hide()
				self.config:hideConfig()
				self.planConfig:showConfig(splan)
			else
				self.planConfig:hide()
			end

			self.splan = nil
		end

		self.mode = none
	end

	--deselect if not placing
	if not self:isPlacing() and self.mode == placing then
		self.mode = none
	end

	if player.shooting and not self:canShoot() then
		player.shooting = false
	end

	if self:isPlacing() and player:isBuilder() then
		self.cursorType = SystemCursor.hand
		self.selectScale = Mathf.lerpDelta(self.selectScale, 1, f32(0.2))
	else
		self.selectScale = 0
	end

	if not input:keyDown(Binding.diagonalPlacement) and math.abs(Num.toInt(input:axisTap(Binding.rotate))) > 0 then
		self.rotation = Mathf.modInt(self.rotation + Num.toInt(input:axisTap(Binding.rotate)), 4)

		if self.splan ~= nil then
			self.splan.rotation = Mathf.modInt(self.splan.rotation + Num.toInt(input:axisTap(Binding.rotate)), 4)
		end

		if self:isPlacing() and self.mode == placing then
			self:updateLine(self.selectX, self.selectY)
		elseif not selectPlans:isEmpty() and not ui.chatfrag:shown() then
			self:rotatePlans(selectPlans, Mathf.sign(input:axisTap(Binding.rotate)))
		end
	end

	local cursor = self:tileAt(input:mouseX(), input:mouseY())

	self.cursorType = SystemCursor.arrow

	if cursor ~= nil then
		local build = cursor.build
		if build ~= nil and build:interactable(player.team) then
			self.cursorType = build:getCursor()
		end

		if self:canRepairDerelict(cursor) and not player:dead() and player.unit:canBuild() then
			self.cursorType = ui.repairCursor
		end

		if (self:isPlacing() and player:isBuilder()) or not selectPlans:isEmpty() then
			self.cursorType = SystemCursor.hand
		end

		if not self:isPlacing() and self:canMine(cursor) then
			self.cursorType = ui.drillCursor
		end

		if self.commandMode and self.selectedUnits:any() then
			local canAttack = build ~= nil and not build:inFogTo(player.team) and build.team ~= player.team

			if not canAttack then
				local unit = self:selectedEnemyUnit(input:mouseWorldX(), input:mouseWorldY())
				if unit ~= nil then
					canAttack = self.selectedUnits:containsBoolf(function(u: any): boolean
						return u:canTarget(unit)
					end)
				end
			end

			if canAttack then
				self.cursorType = ui.targetCursor
			end

			if input:keyTap(Binding.commandQueue) and Binding.commandQueue.value.key.type ~= KeyCode.KeyType.mouse then
				self:commandTap(input:mouseX(), input:mouseY(), true)
			end
		end

		if self:getPlan(cursor.x, cursor.y) ~= nil and self.mode == none then
			self.cursorType = SystemCursor.hand
		end

		if self:canTapPlayer(input:mouseWorld().x, input:mouseWorld().y) then
			self.cursorType = ui.unloadCursor
		end

		-- The tap may have taken the building, so it is read again.
		if
			cursor.build ~= nil
			and cursor:interactable(player.team)
			and not self:isPlacing()
			and math.abs(input:axisTap(Binding.rotate)) > 0
			and input:keyDown(Binding.rotatePlaced)
			and cursor:block().rotate
			and cursor:block().quickRotate
		then
			Call.rotateBlock(player, cursor.build, input:axisTap(Binding.rotate) > 0)
		end
	end
end

function DesktopInput.tap(self: any, x: number, y: number, count: number, button: any): boolean
	if Core.scene:hasMouse() or not self.commandMode then
		return false
	end

	self.tappedOne = true

	--click: select a single unit
	if button == KeyCode.mouseLeft then
		if count >= 2 then
			self:selectTypedUnits()
		else
			self:tapCommandUnit()
		end
	end

	return InputHandler.tap(self, x, y, count, button)
end

function DesktopInput.touchDownGesture(self: any, x: number, y: number, pointer: number, button: any): boolean
	if Core.scene:hasMouse() or not self.commandMode then
		return false
	end

	if button == KeyCode.mouseRight then
		self:commandTap(x, y)
	end

	if button == Binding.commandQueue.value.key then
		self:commandTap(x, y, true)
	end

	return InputHandler.touchDownGesture(self, x, y, pointer, button)
end

function DesktopInput.selectedBlock(self: any): boolean
	return self:isPlacing() and self.mode ~= breaking
end

function DesktopInput.getMouseX(_self: any): number
	return Core.input:mouseX()
end

function DesktopInput.getMouseY(_self: any): number
	return Core.input:mouseY()
end

function DesktopInput.updateState(self: any)
	InputHandler.updateState(self)

	if Vars.state:isMenu() then
		self.lastSchematic = nil
		self.droppingItem = false
		self.mode = none
		self.block = nil
		self.splan = nil
		self.selectPlans:clear()
	end
end

function DesktopInput.panCamera(self: any, position: any)
	if not self:locked() then
		self.panning = true
		Core.camera.position:set(position)
	end
end

function DesktopInput.updateMovement(self: any, unit: any)
	local input, player = Core.input, Vars.player
	local movement = self.movement
	local omni = unit.type.omniMovement

	local speed = unit:speed()
	local xa = input:axis(Binding.moveX)
	local ya = input:axis(Binding.moveY)
	local boosted = is(unit, "MechComp") and unit:isFlying()

	if Core.settings:getBool("detach-camera") then
		local targetPos = Core.camera.position

		movement:set(targetPos):sub(player):limit(speed)

		if player:within(targetPos, 15) then
			movement:setZero()
			unit.vel:approachDelta(Vec2.ZERO, f32(f32(unit:speed() * unit.type.accel) / 2))
		end
	else
		movement:set(xa, ya):nor():scl(speed)
		if input:keyDown(Binding.mouseMove) then
			movement:add(input:mouseWorld():sub(player):scl(f32(f32(1 / 25) * speed))):limit(speed)
		end
	end

	local mouseAngle = Angles.mouseAngle(unit.x, unit.y)
	local aimCursor = omni and player.shooting and unit.type:hasWeapons() and unit.type.faceTarget and not boosted

	if aimCursor then
		unit:lookAt(mouseAngle)
	else
		unit:lookAt(unit:prefRotation())
	end

	unit:movePref(movement)

	unit:aim(input:mouseWorldX(), input:mouseWorldY(), true)
	unit:controlWeapons(true, player.shooting and not boosted)

	player.boosting = input:keyDown(Binding.boost)
	player.mouseX = unit.aimX
	player.mouseY = unit.aimY

	--update payload input
	if is(unit, "PayloadComp") then
		-- Whether the key was held long enough to go again.
		local function held(key: any): boolean
			return input:keyDown(key)
				and Time.timeSinceMillis(self.lastPayloadKeyHoldMillis) > 20
				and Time.timeSinceMillis(self.lastPayloadKeyTapMillis) > 200
		end

		if input:keyTap(Binding.pickupCargo) then
			self:tryPickupPayload()
			self.lastPayloadKeyTapMillis = Time.millis()
		end

		if held(Binding.pickupCargo) then
			self:tryPickupPayload()
			self.lastPayloadKeyHoldMillis = Time.millis()
		end

		if input:keyTap(Binding.dropCargo) then
			self:tryDropPayload()
			self.lastPayloadKeyTapMillis = Time.millis()
		end

		if held(Binding.dropCargo) then
			self:tryDropPayload()
			self.lastPayloadKeyHoldMillis = Time.millis()
		end
	end
end

return DesktopInput
