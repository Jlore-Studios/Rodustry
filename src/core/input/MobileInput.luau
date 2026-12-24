--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/input/MobileInput.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the clashing names are renamed, as InputHandler's are, and answers about plans are kept (KeptPlans).

-- The handler for a touch screen.
--
-- - The float `target` of a payload keeps its name, payloadTarget: a unit, a building, or a Vec2 to drop at.
-- - touchDown, touchUp, longPress, tap, pan, panStop and zoom take what InputProcessor's and GestureListener's do.
-- - Key bindings read the settings, so Binding loads with the first handler (InputHandler).
local Align = require("../arc/util/Align")
local Building: any = require("../entities/Building")
local Call = require("../gen/Call")
local ControlBlock = require("../world/blocks/ControlBlock")
local Core = require("../arc/Core")
local Draw = require("../arc/graphics/g2d/Draw")
local Drawf = require("../graphics/Drawf")
local EntityCollisions = require("../entities/EntityCollisions")
local EntityProcess = require("../entities/EntityProcess")
local EventType = require("../game/EventType")
local Events = require("../arc/Events")
local Fx = require("../content/Fx")
local Geometry = require("../arc/math/geom/Geometry")
local Icon = require("../gen/Icon")
local InputHandler: any = require("./InputHandler")
local Interp = require("../arc/math/Interp")
local Lines = require("../arc/graphics/g2d/Lines")
local Mathf = require("../arc/math/Mathf")
local Num = require("../java/Num")
local Pal = require("../graphics/Pal")
local PlaceMode = require("./PlaceMode")
local Predict = require("../entities/Predict")
local Scl = require("../arc/scene/ui/layout/Scl")
local Seq = require("../arc/struct/Seq")
local Styles: any = require("../ui/Styles")
local Team = require("../game/Team")
local Tex: any = require("../gen/Tex")
local Time = require("../arc/util/Time")
local Tmp = require("../arc/util/Tmp")
local Units = require("../entities/Units")
local Vars: any = require("../Vars")
local Vec2 = require("../arc/math/geom/Vec2")
local World = require("../core/World")
local BuildPlan = require("../entities/units/BuildPlan")

local none, breaking, placing = PlaceMode.none, PlaceMode.breaking, PlaceMode.placing
local schematicSelect, rebuildSelect = PlaceMode.schematicSelect, PlaceMode.rebuildSelect
local f32 = Num.f32
local tilesize = Vars.tilesize

-- Set as the first handler is made.
local Binding: any = nil

-- Maximum speed the player can pan.
local maxPanSpeed = f32(1.3)

local MobileInput: any = setmetatable({}, InputHandler)
MobileInput.__index = MobileInput

local function is(x: any, name: string): boolean
	return EntityProcess.is(x, name)
end

local r1, r2 = Tmp.r1, Tmp.r2

function MobileInput.construct(self: any)
	Binding = (require :: any)("./Binding")
	InputHandler.construct(self)

	-- Distance to edge of screen to start panning.
	self.edgePan = Scl.scl(60)

	--gesture data
	self.vector, self.movement, self.targetPos = Vec2.new(), Vec2.new(), Vec2.new()
	self.lastZoom = -1

	-- Position where the player started dragging a line.
	self.lineStartX, self.lineStartY, self.lastLineX, self.lastLineY = 0, 0, 0, 0

	-- Animation scale for line.
	self.lineScale = 0
	-- Animation data for crosshair.
	self.crosshairScale = 0
	self.lastTarget = nil
	-- Used for shifting build plans.
	self.shiftDeltaX, self.shiftDeltaY = 0, 0

	-- Place plans to be removed.
	self.removals = Seq.new()
	-- Whether the player is currently shifting all placed tiles.
	self.selecting = false
	-- Various modes that aren't enums for some reason. This should be cleaned up.
	self.lineMode, self.schematicMode, self.rebuildMode, self.queueCommandMode = false, false, false, false
	-- Current place mode.
	self.mode = none
	-- Whether no recipe was available when switching to break mode.
	self.lastBlock = nil
	-- Last placed plan. Used for drawing block overlay.
	self.lastPlaced = nil
	-- Down tracking for panning.
	self.down = false
	-- Whether manual shooting (point with finger) is enabled.
	self.manualShooting = false

	-- Current thing being shot at.
	self.target = nil
	-- Payload target being moved to. Can be a position (for dropping), or a unit/block.
	self.payloadTarget = nil
	-- Unit last tapped, or null if last tap was not on a unit.
	self.unitTapped = nil
	-- Control building last tapped.
	self.buildingTapped = nil

	Events.on(EventType.UnitDestroyEvent, function(e: any)
		if
			e.unit ~= nil
			and e.unit:isPlayer()
			and e.unit:getPlayer():isLocal()
			and e.unit.type.weapons:containsBoolf(function(w: any): boolean
				return w.bullet.killShooter
			end)
		then
			self.manualShooting = false
		end
	end)
end

function MobileInput.new(): any
	local self: any = setmetatable({}, MobileInput)
	MobileInput.construct(self)
	return self
end

--region utility methods

-- Check and assign targets for a specific position.
function MobileInput.checkTargets(self: any, x: number, y: number)
	local player = Vars.player
	if player:dead() then
		return
	end

	local unit = Units.closestEnemy(player.team, x, y, 20, function(u: any): boolean
		return not u.dead
	end)

	if unit ~= nil and player.unit.type.canAttack then
		player.unit.mineTile = nil
		self.target = unit
	else
		local tile = Vars.world:buildWorld(x, y)

		if
			(
				tile ~= nil
				and (player.team ~= tile.team and (tile.team ~= Team.derelict or Vars.state.rules.coreCapture))
				and player.unit.type.canAttack
			) or (tile ~= nil and player.unit.type.canHeal and tile.team == player.team and tile:damaged())
		then
			player.unit.mineTile = nil
			self.target = tile
		end
	end
end

-- Returns whether this tile is in the list of plans, or at least colliding with one.
function MobileInput.hasPlan(self: any, tile: any): boolean
	return self:getPlanTile(tile) ~= nil
end

-- Returns whether this block overlaps any selection plans.
function MobileInput.checkOverlapPlacement(self: any, x: number, y: number, block: any): boolean
	r2:setSize(block.size * tilesize)
	r2:setCenter(f32(x * tilesize + block.offset), f32(y * tilesize + block.offset))

	local function overlaps(plan: any, other: any): boolean
		if other == nil or plan.breaking then
			return false
		end

		r1:setSize(plan.block.size * tilesize)
		r1:setCenter(f32(other:worldx() + plan.block.offset), f32(other:worldy() + plan.block.offset))

		return r2:overlaps(r1)
	end

	for _, plan in self.selectPlans do
		if overlaps(plan, plan:tile()) then
			return true
		end
	end

	local player = Vars.player
	if not player:dead() then
		for _, plan in player.unit.plans do
			if overlaps(plan, Vars.world:tile(plan.x, plan.y)) then
				return true
			end
		end
	end

	return false
end

-- Returns the selection plan that overlaps this tile, or null: upstream's getPlan(Tile).
function MobileInput.getPlanTile(self: any, tile: any): any?
	r2:setSize(tilesize)
	r2:setCenter(tile:worldx(), tile:worldy())

	for _, plan in self.selectPlans do
		local other = plan:tile()

		if other == nil then
			continue
		end

		local block = if not plan.breaking then plan.block else other:block()
		r1:setSize(block.size * tilesize)
		r1:setCenter(f32(other:worldx() + block.offset), f32(other:worldy() + block.offset))

		if r2:overlaps(r1) then
			return plan
		end
	end
	return nil
end

function MobileInput.removePlan(self: any, plan: any)
	self.selectPlans:remove(plan, true)
	if not plan.breaking then
		self.removals:add(plan)
	end
end

function MobileInput.isLinePlacing(self: any): boolean
	return self.mode == placing
		and self.lineMode
		and Mathf.dst(
				self.lineStartX * tilesize,
				self.lineStartY * tilesize,
				Core.input:mouseWorld().x,
				Core.input:mouseWorld().y
			)
			>= 3 * tilesize
end

function MobileInput.isAreaBreaking(self: any): boolean
	return self.mode == breaking
		and self.lineMode
		and Mathf.dst(
				self.lineStartX * tilesize,
				self.lineStartY * tilesize,
				Core.input:mouseWorld().x,
				Core.input:mouseWorld().y
			)
			>= 2 * tilesize
end

--endregion
--region UI and drawing

function MobileInput.buildPlacementUI(self: any, table_: any)
	table_:left():margin(0):defaults():size(48)

	table_
		:button(Icon.hammer, Styles.clearNoneTogglei, function()
			self.mode = if self.mode == breaking then if self.block == nil then none else placing else breaking
			self.lastBlock = self.block
		end)
		:update(function(l: any)
			l:setChecked(self.mode == breaking)
		end)
		:name("breakmode")

	--diagonal swap button
	table_
		:button(Icon.diagonal, Styles.clearNoneTogglei, function()
			Core.settings:put("swapdiagonal", not Core.settings:getBool("swapdiagonal"))
		end)
		:update(function(l: any)
			l:setChecked(Core.settings:getBool("swapdiagonal"))
		end)

	--rotate button
	table_
		:button(Icon.right, Styles.clearNoneTogglei, function()
			if self.block ~= nil and self.block.rotate then
				self.rotation = Mathf.modInt(self.rotation + 1, 4)
			else
				self.schematicMode = not self.schematicMode
				if self.schematicMode then
					self.block = nil
					self.mode = none
				else
					self.rebuildMode = false
				end
			end
		end)
		:update(function(i: any)
			local arrow = self.block ~= nil and self.block.rotate

			i:getImage():setRotationOrigin(if not arrow then 0 else self.rotation * 90, Align.center)
			i:getStyle().imageUp = if arrow then Icon.right else Icon.copy
			i:setChecked(not arrow and self.schematicMode)
		end)

	--confirm button
	table_
		:button(Icon.ok, Styles.clearNoneTogglei, function()
			local player = Vars.player
			local selectPlans = self.selectPlans
			if self.schematicMode then
				self.rebuildMode = not self.rebuildMode
			elseif not player:dead() then
				for _, plan in selectPlans do
					local tile = plan:tile()

					--actually place/break all selected blocks
					if tile ~= nil then
						if not plan.breaking then
							if self:validPlace(plan.x, plan.y, plan.block, plan.rotation, nil, true) then
								local other = self:getPlan(plan.x, plan.y, plan.block.size, nil)
								local copy = plan:copy()
								plan.block:onNewPlan(copy)

								if other == nil then
									player.unit:addBuild(copy)
								elseif
									not other.breaking
									and other.x == plan.x
									and other.y == plan.y
									and other.block.size == plan.block.size
								then
									player.unit.plans:remove(other)
									player.unit:addBuild(copy)
								end
							end

							self.rotation = plan.rotation
						else
							self:tryBreakBlock(tile.x, tile.y)
						end
					end
				end

				--move all current plans to removal array so they fade out
				self.removals:addAll(selectPlans:select(function(r: any): boolean
					return not r.breaking
				end))
				selectPlans:clear()
				self.selecting = false
			end
		end)
		:visibleBoolp(function(): boolean
			return not self.selectPlans:isEmpty() or self.schematicMode or self.rebuildMode
		end)
		:update(function(i: any)
			i:getStyle().imageUp = if self.schematicMode or self.rebuildMode then Icon.wrench else Icon.ok
			i:setChecked(self.rebuildMode)
			i:setDisabledBoolp(function(): boolean
				return Vars.player:dead()
			end)
		end)
		:name("confirmplace")
end

function MobileInput.showCancel(self: any): boolean
	local player = Vars.player
	return not player:dead()
		and (player.unit:isBuilding() or self.block ~= nil or self.mode == breaking or not self.selectPlans:isEmpty())
		and not self:hasSchematic()
		and not Vars.ui.consolefrag:shown()
end

function MobileInput.hasSchematic(self: any): boolean
	return self.lastSchematic ~= nil and not self.selectPlans:isEmpty()
end

function MobileInput.buildUI(self: any, group: any)
	group:fill(function(t: any)
		t:visible(function(): boolean
			return self:showCancel()
		end)
		t:bottom():left()
		t:button(Icon.cancel, Styles.cleari, function()
			local player = Vars.player
			if not player:dead() then
				player.unit:clearBuilding()
			end
			self.selectPlans:clear()
			self.mode = none
			self.block = nil
		end)
			:width(155 / 2)
			:height(50)
			:margin(12)

		t:button(Icon.pause, Styles.clearTogglei, function()
			self.isBuilding = not self.isBuilding
		end)
			:width(155 / 2)
			:checkedBoolf(function(b: any): boolean
				local paused = not self.isBuilding
				b:getStyle().imageUp = if not paused then Icon.pause else Icon.play
				return paused
			end)
			:height(50)
			:margin(12)
	end)

	group:fill(function(t: any)
		t:visible(function(): boolean
			return not self:hasSchematic()
				and not Vars.ui.consolefrag:shown()
				and not (Vars.state:isEditor() and Core.settings:getBool("editor-blocks-shown"))
		end)
		t:bottom():left()

		t:button("@command.queue", Icon.rightOpen, Styles.clearTogglet, function()
			self.queueCommandMode = not self.queueCommandMode
		end)
			:width(155)
			:height(48)
			:margin(12)
			:checkedBoolf(function(): boolean
				return self.queueCommandMode
			end)
			:visibleBoolp(function(): boolean
				return self.commandMode
			end)
			:row()

		t:button("@command", Icon.units, Styles.clearTogglet, function()
			self.commandMode = not self.commandMode
			if self.commandMode then
				self.block = nil
				self.rebuildMode = false
				self.mode = none
			end
		end)
			:width(155)
			:height(48)
			:margin(12)
			:checkedBoolf(function(): boolean
				return self.commandMode
			end)
			:visibleBoolp(function(): boolean
				return not Vars.control.input.logicHideHud
			end)
			:row()

		t:spacerY(function(): number
			return if self:showCancel() then 50 else 0
		end):row()

		--for better looking insets
		t:rect(function(x: number, y: number, w: number, _h: number)
			if Core.scene.marginBottom > 0 then
				Styles.black6:draw(x, 0, w, y)
			end
		end)
			:fillX()
			:row()
	end)

	group:fill(function(t: any)
		t:visible(function(): boolean
			return self:hasSchematic() and not Vars.ui.consolefrag:shown()
		end)
		t:bottom():left()
		t:table(Tex.pane, function(b: any)
			b:defaults():size(50)

			local style = Styles.clearNonei

			b:button(Icon.save, style, function()
				self:showSchematicSave()
			end):disabledBoolf(function(): boolean
				return self.lastSchematic == nil or self.lastSchematic.file ~= nil
			end)
			b:button(Icon.cancel, style, function()
				self.selectPlans:clear()
				self.lastSchematic = nil
			end)
			b:row()
			b:button(Icon.flipX, style, function()
				self:flipPlans(self.selectPlans, true)
			end)
			b:button(Icon.flipY, style, function()
				self:flipPlans(self.selectPlans, false)
			end)
			b:row()
			b:button(Icon.rotate, style, function()
				self:rotatePlans(self.selectPlans, 1)
			end):update(function(i: any)
				local img = i:getCells():first():get()

				img:setScale(-1, 1)
				--why the heck doesn't setOrigin work for scaling
				img:setTranslation(img:getWidth(), 0)
			end)
		end):margin(4)
	end)
end

-- Whether each plan of the line can be placed. Drawing changes nothing that decides it, so where upstream asks again for
-- the same plan in the same drawing, this keeps the answer: it is most of what a big schematic's drawing takes.
local lineValid: { boolean } = {}

-- What KeptPlans asks of a plan in the hand, and of one in the line: whether nothing else is planned there, too.
local function handAsk(self: any, plan: any): boolean
	return self:validPlace(plan.x, plan.y, plan.block, plan.rotation)
end

local function lineAsk(self: any, plan: any): (boolean, boolean)
	local valid = handAsk(self, plan)
	return valid, valid and self:getPlan(plan.x, plan.y, plan.block.size, nil) == nil
end

function MobileInput.drawBottom(self: any)
	Lines.stroke(1)

	--draw plans about to be removed
	for _, plan in self.removals do
		local tile = plan:tile()

		if tile == nil then
			continue
		end

		plan.animScale = Mathf.lerpDelta(plan.animScale, 0, f32(0.2))

		if plan.breaking then
			self:drawSelected(plan.x, plan.y, tile:block(), Pal.remove)
		else
			plan.block:drawPlan(plan, self.allPlansField, true)
		end
	end

	Draw.mixcol()
	Draw.color(Pal.accent)

	--Draw lines
	if self.lineMode then
		local tileX = self:tileX(Core.input:mouseX())
		local tileY = self:tileY(Core.input:mouseY())

		if self.mode == placing and self.block ~= nil then
			local linePlans = self.linePlans
			--draw placing
			for i = 0, linePlans.size - 1 do
				local plan = linePlans:get(i)
				if i == linePlans.size - 1 and plan.block.rotate and plan.block.drawArrow then
					self:drawArrow(self.block, plan.x, plan.y, plan.rotation)
				end
				local valid, free = self.keptPlans:valid(plan, lineAsk)
				lineValid[i + 1] = valid
				plan.block:drawPlan(plan, self.allPlansField, free)
				self:drawSelected(plan.x, plan.y, plan.block, Pal.accent)
			end
			for i = 0, linePlans.size - 1 do
				self:drawOverPlan(linePlans:get(i), lineValid[i + 1])
			end
		elseif self.mode == breaking then
			self:drawBreakSelection(self.lineStartX, self.lineStartY, tileX, tileY)
		end
	end

	Draw.reset()
end

function MobileInput.drawTop(self: any)
	if self.mode == schematicSelect then
		self:drawSelection(self.lineStartX, self.lineStartY, self.lastLineX, self.lastLineY, Vars.maxSchematicSize)
	elseif self.mode == rebuildSelect then
		self:drawRebuildSelection(self.lineStartX, self.lineStartY, self.lastLineX, self.lastLineY)
	end
end

-- drawPlan(plan), once it is known whether the plan can be placed.
local function showPlan(self: any, plan: any, valid: boolean)
	plan.animScale = Mathf.lerpDelta(plan.animScale, 1, f32(0.1))
	self.bplan.animScale = plan.animScale

	if plan.breaking then
		self:drawSelected(plan.x, plan.y, plan:tile():block(), Pal.remove)
	else
		plan.block:drawPlan(plan, self.allPlansField, valid)
		self:drawSelected(plan.x, plan.y, plan.block, Pal.accent)
	end
end

function MobileInput.drawOverSelect(self: any)
	--draw list of plans
	for _, plan in self.selectPlans do
		local tile = plan:tile()

		if tile == nil then
			continue
		end

		local canPlace = not plan.breaking and self.keptPlans:valid(plan, handAsk)
		if canPlace or (plan.breaking and self:validBreak(tile.x, tile.y)) then
			plan.animScale = Mathf.lerpDelta(plan.animScale, 1, f32(0.2))
		else
			plan.animScale = Mathf.lerpDelta(plan.animScale, f32(0.6), f32(0.1))
		end

		Tmp.c1:set(Draw.getMixColor())

		if not plan.breaking and plan == self.lastPlaced and plan.block ~= nil then
			Draw.mixcol()
			if plan.block.rotate and plan.block.drawArrow then
				self:drawArrow(plan.block, tile.x, tile.y, plan.rotation)
			end
		end

		Draw.reset()
		showPlan(self, plan, canPlace)
		if not plan.breaking then
			self:drawOverPlan(plan, canPlace)
		end

		--draw last placed plan
		if not plan.breaking and plan == self.lastPlaced and plan.block ~= nil then
			local rot = plan.block:planRotation(plan.rotation)
			local valid = self:validPlace(tile.x, tile.y, plan.block, rot)
			Draw.mixcol()
			plan.block:drawPlace(tile.x, tile.y, rot, valid)

			self:drawOverlapCheck(plan.block, tile.x, tile.y, valid)
		end
	end

	--draw targeting crosshair
	local target = self.target
	if target ~= nil and not Vars.state:isEditor() and not self.manualShooting then
		if target ~= self.lastTarget then
			self.crosshairScale = 0
			self.lastTarget = target
		end

		self.crosshairScale = Mathf.lerpDelta(self.crosshairScale, 1, f32(0.2))

		Drawf.target(target:getX(), target:getY(), f32(7 * Interp.swingIn(self.crosshairScale)), Pal.remove)
	end

	Draw.reset()
end

-- drawPlan(plan) is overridden here. The other two are InputHandler's.
function MobileInput.drawPlan(self: any, plan: any, b: any, block: any?, rotation: number?)
	if b ~= nil then
		InputHandler.drawPlan(self, plan, b, block, rotation)
		return
	end
	if plan:tile() == nil then
		return
	end
	showPlan(self, plan, not plan.breaking and self:validPlace(plan.x, plan.y, plan.block, plan.rotation))
end

--endregion
--region input events, overrides

function MobileInput.isRebuildSelecting(self: any): boolean
	return self.rebuildMode
end

-- The middle of the selected plans.
local function origin(self: any): any
	Tmp.v1:setZero()
	self.selectPlans:each(function(r: any)
		Tmp.v1:add(r:drawx(), r:drawy())
	end)
	return Tmp.v1:scl(f32(1 / self.selectPlans.size))
end

function MobileInput.schemOriginX(self: any): number
	return World.toTile(origin(self).x)
end

function MobileInput.schemOriginY(self: any): number
	return World.toTile(origin(self).y)
end

function MobileInput.isPlacing(self: any): boolean
	return InputHandler.isPlacing(self) and self.mode == placing
end

function MobileInput.isBreaking(self: any): boolean
	return self.mode == breaking
end

function MobileInput.useSchematic(self: any, schem: any, checkHidden: boolean?)
	self.selectPlans:clear()
	self.selectPlans:addAll(
		Vars.schematics:toPlans(
			schem,
			World.toTile(Core.camera.position.x),
			World.toTile(Core.camera.position.y),
			if checkHidden == nil then true else checkHidden
		)
	)
	self.lastSchematic = schem
end

function MobileInput.touchDown(self: any, screenX: number, screenY: number, pointer: number, _button: any): boolean
	if Vars.state:isMenu() or self:locked() then
		return false
	end

	self.down = true

	local player = Vars.player
	if player:dead() then
		return false
	end

	--get tile on cursor
	local cursor = self:tileAt(screenX, screenY)

	local worldx = Core.input:mouseWorld(screenX, screenY).x
	local worldy = Core.input:mouseWorld(screenX, screenY).y

	--ignore off-screen taps
	if cursor == nil or Core.scene:hasMouse(screenX, screenY) then
		return false
	end

	--only begin selecting if the tapped block is a plan
	self.selecting = self:hasPlan(cursor) and not self.commandMode

	--call tap events
	if pointer == 0 and not self.selecting then
		if self.schematicMode and self.block == nil then
			self.mode = if self.rebuildMode then rebuildSelect else schematicSelect

			--engage schematic selection mode
			local tileX = self:tileX(screenX)
			local tileY = self:tileY(screenY)
			self.lineStartX = tileX
			self.lineStartY = tileY
			self.lastLineX = tileX
			self.lastLineY = tileY
		elseif not self:tryTapPlayer(worldx, worldy) and Core.settings:getBool("keyboard") then
			--shoot on touch down when in keyboard mode
			player.shooting = not Vars.state:isEditor()
		end
	end

	return false
end

function MobileInput.touchUp(self: any, screenX: number, screenY: number, _pointer: number, _button: any): boolean
	self.lastZoom = Vars.renderer:getScale()

	if not Core.input:isTouched() then
		self.down = false
	end

	self.manualShooting = false
	self.selecting = false

	--place down a line if in line mode
	if self.lineMode then
		local tileX = self:tileX(screenX)
		local tileY = self:tileY(screenY)

		if self.mode == placing and self:isPlacing() then
			self:flushSelectPlans(self.linePlans)
			Events.fire(EventType.LineConfirmEvent.new())
		elseif self.mode == breaking then
			self:removeSelectionBool(self.lineStartX, self.lineStartY, tileX, tileY, true)
		end

		self.lineMode = false
	elseif self.mode == schematicSelect then
		self.selectPlans:clear()
		self.lastSchematic = Vars.schematics:create(self.lineStartX, self.lineStartY, self.lastLineX, self.lastLineY)
		self:useSchematic(self.lastSchematic)
		if self.selectPlans:isEmpty() then
			self.lastSchematic = nil
		end
		self.schematicMode = false
		self.mode = none
	elseif self.mode == rebuildSelect then
		self:rebuildArea(self.lineStartX, self.lineStartY, self.lastLineX, self.lastLineY)
		self.mode = none
	elseif not Vars.player:dead() then
		local tile = self:tileAt(screenX, screenY)

		self:tryDropItems(
			if tile == nil then nil else tile.build,
			Core.input:mouseWorld(screenX, screenY).x,
			Core.input:mouseWorld(screenX, screenY).y
		)
	end

	--select some units
	self:selectUnitsRect()

	return false
end

function MobileInput.longPress(self: any, x: number, y: number): boolean
	local player, state = Vars.player, Vars.state
	if state:isMenu() or player:dead() or self:locked() then
		return false
	end

	--get tile on cursor
	local cursor = self:tileAt(x, y)

	if Core.scene:hasMouse(x, y) or self.schematicMode then
		return false
	end

	--handle long tap when player isn't building
	if self.mode == none then
		local pos = Core.input:mouseWorld(x, y)

		if self.commandMode then
			--long press begins rect selection.
			self.commandRect = true
			self.commandRectX = Core.input:mouseWorldX()
			self.commandRectY = Core.input:mouseWorldY()
		else
			local pay = player.unit
			if is(pay, "PayloadComp") then
				local target = Units.closest(player.team, pos.x, pos.y, 8, function(u: any): boolean
					return u:isAI() and u:isGrounded() and pay:canPickup(u) and u:within(pos, f32(u.hitSize + 8))
				end)
				if target ~= nil then
					self.payloadTarget = target
				else
					local build = Vars.world:buildWorld(pos.x, pos.y)

					if
						build ~= nil
						and build.team == player.team
						and (
							pay:canPickup(build)
							or build:getPayload() ~= nil and pay:canPickupPayload(build:getPayload())
						)
					then
						self.payloadTarget = build
					elseif pay:hasPayload() then
						--drop off at position
						self.payloadTarget = Vec2.new(pos)
					else
						self.manualShooting = true
						self.target = nil
					end
				end
			else
				self.manualShooting = true
				self.target = nil
			end
		end

		if not state:isPaused() then
			Fx.select:at(pos)
		end
	else
		--ignore off-screen taps
		if cursor == nil then
			return false
		end

		--remove plan if it's there
		--long pressing enables line mode otherwise
		self.lineStartX = cursor.x
		self.lineStartY = cursor.y
		self.lastLineX = cursor.x
		self.lastLineY = cursor.y
		self.lineMode = true

		local block = self.block
		if self.mode == breaking then
			if not state:isPaused() then
				Fx.tapBlock:at(cursor:worldx(), cursor:worldy(), 1)
			end
		elseif block ~= nil then
			self:updateLine(self.lineStartX, self.lineStartY, cursor.x, cursor.y)
			if not state:isPaused() then
				Fx.tapBlock:at(f32(cursor:worldx() + block.offset), f32(cursor:worldy() + block.offset), block.size)
			end
		end
	end

	return false
end

function MobileInput.tap(self: any, x: number, y: number, count: number, _button: any): boolean
	local player, state = Vars.player, Vars.state
	if state:isMenu() or self.lineMode or self:locked() then
		return false
	end

	local worldx = Core.input:mouseWorld(x, y).x
	local worldy = Core.input:mouseWorld(x, y).y

	--get tile on cursor
	local cursor = self:tileAt(x, y)

	--ignore off-screen taps
	if cursor == nil or Core.scene:hasMouse(x, y) then
		return false
	end

	Call.tileTap(player, cursor)

	local linked = if cursor.build == nil then cursor else cursor.build.tile

	if not player:dead() then
		self:checkTargets(worldx, worldy)
	end

	local block = self.block
	--remove if plan present
	if self:hasPlan(cursor) and not self.commandMode then
		self:removePlan(self:getPlanTile(cursor))
	elseif
		self.mode == placing
		and self:isPlacing()
		and self:validPlace(cursor.x, cursor.y, block, self.rotation)
		and not self:checkOverlapPlacement(cursor.x, cursor.y, block)
	then
		--add to selection queue if it's a valid place position
		self.lastPlaced = BuildPlan.new(cursor.x, cursor.y, self.rotation, block, block:nextConfig())
		self.selectPlans:add(self.lastPlaced)
	elseif self.mode == breaking and self:validBreak(linked.x, linked.y) and not self:hasPlan(linked) then
		--add to selection queue if it's a valid BREAK position
		self.selectPlans:add(BuildPlan.new(linked.x, linked.y))
	elseif (self.commandMode and self.selectedUnits.size > 0) or self.commandBuildings.size > 0 then
		--handle selecting units with command mode
		self:commandTap(x, y, self.queueCommandMode)
	elseif self.commandMode then
		self:tapCommandUnit()
	elseif count == 3 and Vars.net:active() then
		Call.pingLocation(Vars.player, worldx, worldy, nil)
	else
		--control units
		if count == 2 then
			--reset payload target
			self.payloadTarget = nil

			local unitTapped = self.unitTapped
			--control a unit/block detected on first tap of double-tap
			if
				unitTapped ~= nil
				and state.rules.possessionAllowed
				and unitTapped:isAI()
				and unitTapped.team == player.team
				and not unitTapped.dead
				and unitTapped:playerControllable()
			then
				Call.unitControl(player, unitTapped)
				self.recentRespawnTimer = 1
			elseif self.buildingTapped ~= nil and state.rules.possessionAllowed then
				Call.buildingControlSelect(player, self.buildingTapped)
				self.recentRespawnTimer = 1
			elseif not self:checkConfigTap() and not self:tryBeginMine(cursor) then
				self:tileTapped(linked.build)
			end
			return false
		end

		self.unitTapped = self:selectedUnit()
		self.buildingTapped = self:selectedControlBuild()

		--prevent mining if placing/breaking blocks
		if
			not self:tryRepairDerelict(cursor)
			and not self:tryStopMine()
			and not self:canTapPlayer(worldx, worldy)
			and not self:checkConfigTap()
			and not self:tileTapped(linked.build)
			and self.mode == none
			and not Core.settings:getBool("doubletapmine")
		then
			self:tryBeginMine(cursor)
		end
	end

	return false
end

function MobileInput.updateState(self: any)
	InputHandler.updateState(self)

	if Vars.state:isMenu() then
		self.selectPlans:clear()
		self.removals:clear()
		self.mode = none
		self.manualShooting = false
		self.payloadTarget = nil
	end
end

function MobileInput.reset(self: any)
	InputHandler.reset(self)
	self.manualShooting, self.down = false, false
end

function MobileInput.getSyncedPlans(self: any, out: any)
	InputHandler.getSyncedPlans(self, out)
	for _, plan in self.selectPlans do
		if not plan.breaking then
			out:add(plan)
		end
	end
end

function MobileInput.update(self: any)
	InputHandler.update(self)

	local input, scene = Core.input, Core.scene
	local player = Vars.player
	local locked = self:locked()

	if not self.commandMode then
		self.queueCommandMode = false
	else
		self.mode = none
		self.schematicMode = false
	end

	--cannot rebuild and place at the same time
	if self.block ~= nil then
		self.rebuildMode = false
	end

	if player:dead() then
		self.mode = none
		self.manualShooting = false
		self.payloadTarget = nil
	end

	if locked or self.block ~= nil or scene:hasField() or self:hasSchematic() then
		self.commandMode = false
	end

	--validate commanding units
	self.selectedUnits:removeAll(function(u: any): boolean
		return not u:allowCommand() or not u:isValid() or u.team ~= player.team
	end)

	if not self.commandMode then
		self.commandBuildings:clear()
		self.selectedUnits:clear()
	end

	--zoom camera
	if
		not locked
		and not scene:hasKeyboard()
		and not scene:hasScroll()
		and math.abs(input:axisTap(Binding.zoom)) > 0
		and not input:keyDown(Binding.rotatePlaced)
		and (
			input:keyDown(Binding.diagonalPlacement)
			or (
				(not player:isBuilder() or not self:isPlacing() or not self.block.rotate)
				and self.selectPlans:isEmpty()
			)
		)
	then
		Vars.renderer:scaleCamera(input:axisTap(Binding.zoom))
	end

	if not Core.settings:getBool("keyboard") and not locked and not scene:hasKeyboard() then
		--move camera around
		local camSpeed = 6
		local delta = Tmp.v1
			:setZero()
			:add(input:axis(Binding.moveX), input:axis(Binding.moveY))
			:nor()
			:scl(f32(Time.delta * camSpeed))
		Core.camera.position:add(delta)
		if not delta:isZero() then
			self.spectating = nil
		end
	end

	if Core.settings:getBool("keyboard") then
		if input:keyRelease(Binding.select) then
			player.shooting = false
		end

		if player.shooting and not self:canShoot() then
			player.shooting = false
		end
	end

	if not player:dead() and not Vars.state:isPaused() and not locked then
		self:updateMovement(player.unit)
	end

	--reset state when not placing
	if self.mode == none then
		self.lineMode = false
	end

	if self.lineMode and self.mode == placing and self.block == nil then
		self.lineMode = false
	end

	--if there is no mode and there's a recipe, switch to placing
	if self.block ~= nil and self.mode == none then
		self.mode = placing
	end

	if self.block == nil and self.mode == placing then
		self.mode = none
	end

	--stop schematic when in block mode
	if self.block ~= nil then
		self.schematicMode = false
	end

	--stop select when not in schematic mode
	if not self.schematicMode and (self.mode == schematicSelect or self.mode == rebuildSelect) then
		self.mode = none
	end

	if not self.rebuildMode and self.mode == rebuildSelect then
		self.mode = none
	end

	if self.mode == schematicSelect or self.mode == rebuildSelect then
		self.lastLineX = self:rawTileX()
		self.lastLineY = self:rawTileY()
		self:autoPan()
	end

	--automatically switch to placing after a new recipe is selected
	if self.lastBlock ~= self.block and self.mode == breaking and self.block ~= nil then
		self.mode = placing
		self.lastBlock = self.block
	end

	if self.lineMode then
		self.lineScale = Mathf.lerpDelta(self.lineScale, 1, f32(0.1))

		--When in line mode, pan when near screen edges automatically
		if input:isTouched(0) then
			self:autoPan()
		end

		local lx, ly = self:tileX(input:mouseX()), self:tileY(input:mouseY())

		if (self.lastLineX ~= lx or self.lastLineY ~= ly) and self:isPlacing() then
			self.lastLineX = lx
			self.lastLineY = ly
			self:updateLine(self.lineStartX, self.lineStartY, lx, ly)
		end
	else
		self.linePlans:clear()
		self.lineScale = 0
	end

	--remove place plans that have disappeared
	local removals = self.removals
	local i = removals.size - 1
	while i >= 0 do
		if removals:get(i).animScale <= f32(0.0001) then
			removals:removeInt(i)
			i -= 1
		end
		i -= 1
	end

	if player.shooting and not player:dead() and (player.unit:activelyBuilding() or player.unit:mining()) then
		player.shooting = false
	end
end

function MobileInput.autoPan(self: any)
	local screenX, screenY = Core.input:mouseX(), Core.input:mouseY()
	local edgePan = self.edgePan
	local width, height = Core.graphics:getWidth(), Core.graphics:getHeight()

	local panX, panY = 0, 0

	if screenX <= edgePan then
		panX = -f32(edgePan - screenX)
	end

	if screenX >= f32(width - edgePan) then
		panX = f32(f32(screenX - width) + edgePan)
	end

	if screenY <= edgePan then
		panY = -f32(edgePan - screenY)
	end

	if screenY >= f32(height - edgePan) then
		panY = f32(f32(screenY - height) + edgePan)
	end

	local vector, camera = self.vector, Core.camera
	vector:set(panX, panY):scl(f32(camera.width / width))
	vector:limit(maxPanSpeed)

	--pan view
	camera.position.x = f32(camera.position.x + vector.x)
	camera.position.y = f32(camera.position.y + vector.y)
end

function MobileInput.pan(self: any, _x: number, _y: number, deltaX: number, deltaY: number): boolean
	if
		Core.scene == nil
		or Core.scene:hasDialog()
		or Core.settings:getBool("keyboard")
		or self:locked()
		or self.commandRect
	then
		return false
	end

	local camera, world = Core.camera, Vars.world
	local scale = f32(camera.width / Core.graphics:getWidth())
	deltaX = f32(deltaX * scale)
	deltaY = f32(deltaY * scale)

	--can't pan in line mode with one finger or while dropping items!
	if (self.lineMode and not Core.input:isTouched(1)) or self.droppingItem or self.schematicMode then
		return false
	end

	--do not pan with manual shooting enabled
	if not self.down or self.manualShooting then
		return false
	end

	if self.selecting then --pan all plans
		self.shiftDeltaX = f32(self.shiftDeltaX + deltaX)
		self.shiftDeltaY = f32(self.shiftDeltaY + deltaY)

		local shiftedX = Num.toInt(f32(self.shiftDeltaX / tilesize))
		local shiftedY = Num.toInt(f32(self.shiftDeltaY / tilesize))

		if math.abs(shiftedX) > 0 or math.abs(shiftedY) > 0 then
			for _, plan in self.selectPlans do
				if plan.breaking then
					continue --don't shift removal plans
				end
				plan.x += shiftedX
				plan.y += shiftedY
			end

			self.shiftDeltaX = math.fmod(self.shiftDeltaX, tilesize)
			self.shiftDeltaY = math.fmod(self.shiftDeltaY, tilesize)
		end
	else
		--pan player
		camera.position.x = f32(camera.position.x - deltaX)
		camera.position.y = f32(camera.position.y - deltaY)
		self.spectating = nil
	end

	camera.position:clamp(
		f32(-camera.width / 4),
		f32(-camera.height / 4),
		f32(world:unitWidth() + f32(camera.width / 4)),
		f32(world:unitHeight() + f32(camera.height / 4))
	)

	return false
end

function MobileInput.panStop(self: any, _x: number, _y: number, _pointer: number, _button: any): boolean
	self.shiftDeltaX, self.shiftDeltaY = 0, 0
	return false
end

function MobileInput.zoom(self: any, initialDistance: number, distance: number): boolean
	if Core.settings:getBool("keyboard") then
		return false
	end
	if self.lastZoom < 0 then
		self.lastZoom = Vars.renderer:getScale()
	end

	Vars.renderer:setScale(f32(f32(distance / initialDistance) * self.lastZoom))
	return true
end

--endregion
--region movement

function MobileInput.updateMovement(self: any, unit: any)
	local input, player = Core.input, Vars.player
	local rect = Tmp.r3

	local type_ = unit.type
	if type_ == nil then
		return
	end

	local target = self.target
	local omni = type_.omniMovement
	local allowHealing = type_.canHeal
	local validHealTarget = allowHealing
		and Building.instanceOf(target)
		and target:isValid()
		and target.team == unit.team
		and target:damaged()
		and target:within(unit, type_.range)
	local boosted = is(unit, "MechComp") and unit:isFlying()
	--reset target if:
	-- - in the editor, or...
	-- - it's both an invalid standard target and an invalid heal target
	if (Units.invalidateTarget(target, unit, type_.range) and not validHealTarget) or Vars.state:isEditor() then
		self.target = nil
	end

	local targetPos, movement = self.targetPos, self.movement
	targetPos:set(Core.camera.position)

	local attractDst = 15
	local speed = unit:speed()
	local range = if unit:hasWeapons() then unit:range() else 0
	local mouseAngle = unit:angleTo(unit.aimX, unit.aimY)
	local aimCursor = omni and player.shooting and type_:hasWeapons() and not boosted and type_.faceTarget

	if aimCursor then
		unit:lookAt(mouseAngle)
	else
		unit:lookAt(unit:prefRotation())
	end

	--validate payload, if it's a destroyed unit/building, remove it
	if is(self.payloadTarget, "HealthComp") and not self.payloadTarget:isValid() then
		self.payloadTarget = nil
	end

	if self.payloadTarget ~= nil and is(unit, "PayloadComp") then
		local payloadTarget = self.payloadTarget
		targetPos:set(payloadTarget)
		attractDst = 0

		if unit:within(payloadTarget, f32(3 * Time.delta)) then
			local building = Building.instanceOf(payloadTarget)
			if
				unit:hasPayload()
				and (
					getmetatable(payloadTarget) == Vec2
					or (
						building
						and payloadTarget.team == player.team
						and payloadTarget:acceptPayload(payloadTarget, unit.payloads:peek())
					)
				)
			then
				--vec -> dropping something
				self:tryDropPayload()
			elseif building and payloadTarget.team == unit.team then
				--building -> picking building up
				Call.requestBuildPayload(player, payloadTarget)
			elseif is(payloadTarget, "UnitComp") and unit:canPickup(payloadTarget) then
				--unit -> picking unit up
				Call.requestUnitPayload(player, payloadTarget)
			end

			self.payloadTarget = nil
		end
	else
		self.payloadTarget = nil
	end

	movement:set(targetPos):sub(player):limit(speed)
	movement:setAngle(Mathf.slerp(movement:angle(), unit.vel:angle(), f32(0.05)))

	if player:within(targetPos, attractDst) then
		movement:setZero()
		unit.vel:approachDelta(Vec2.ZERO, f32(f32(unit:speed() * type_.accel) / 2))
	end

	unit:hitbox(rect)
	rect:grow(4)

	player.boosting = Vars.collisions:overlapsTile(rect, EntityCollisions.solid) or not unit:within(targetPos, 85)

	unit:movePref(movement)

	--update shooting if not building + not mining
	if not unit:activelyBuilding() and unit.mineTile == nil and not Vars.state:isEditor() then
		--autofire targeting
		if self.manualShooting then
			player.shooting = not boosted
			player.mouseX = input:mouseWorldX()
			player.mouseY = input:mouseWorldY()
			unit:aim(player.mouseX, player.mouseY, true)
		elseif self.target == nil then
			player.shooting = false
			local own = player.unit
			if
				Core.settings:getBool("autotarget")
				and not (
					is(own, "BlockUnitComp")
					and own.tile ~= nil
					and own.tile[ControlBlock]
					and not own.tile:shouldAutoTarget()
				)
			then
				if type_.canAttack then
					self.target = Units.closestTarget(unit.team, unit.x, unit.y, range, function(u: any): boolean
						return u:checkTarget(type_.targetAir, type_.targetGround)
					end, function(_u: any): boolean
						return type_.targetGround and type_.targetBuildingsMobile
					end)
				end

				if allowHealing and self.target == nil then
					self.target = Geometry.findClosest(unit.x, unit.y, Vars.indexer:getDamaged(player.team))
					if self.target ~= nil and not unit:within(self.target, range) then
						self.target = nil
					end
				end
			end

			--when not shooting, aim at mouse cursor
			--this may be a bad idea, aiming for a point far in front could work better, test it out
			unit:aim(input:mouseWorldX(), input:mouseWorldY(), true)
		else
			local intercept = if player.unit.type.weapons:containsBoolf(function(w: any): boolean
					return w.predictTarget
				end)
				then Predict.intercept(unit, self.target, type_.weapons:first().bullet)
				else Tmp.v1:set(self.target)

			player.mouseX = intercept.x
			player.mouseY = intercept.y
			player.shooting = not boosted

			unit:aim(player.mouseX, player.mouseY, true)
		end
	end

	unit:controlWeapons(player.shooting and not boosted)
end

--endregion

return MobileInput
