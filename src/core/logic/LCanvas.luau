--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/logic/LCanvas.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: add(LStatement) is addLStatement; the width is what the scene's margins leave.

-- The logic editor's canvas: a program's statements in a column, to drag, copy and remove, and the arrows from each jump
-- to its target. The nested classes are DragLayout (statements), StatementElem, JumpButton and JumpCurve.
--
-- The translation:
-- - add(LStatement) is addLStatement, since a Table has an add. tooltip(Cell, String) keeps its name, and
--   tooltip(Cell, Enum) is tooltipEnum.
-- - The fields pane and hovered are paneField and hoveredField, since a Table has methods of those names.
-- - An inner class's instance has its canvas as canvas.
local Align = require("../arc/util/Align")
local Bits = require("../arc/struct/Bits")
local ClickListener = require("../arc/scene/event/ClickListener")
local Color = require("../arc/graphics/Color")
local Core = require("../arc/Core") :: any
local Draw = require("../arc/graphics/g2d/Draw")
local Element = require("../arc/scene/Element")
local ElementGestureListener = require("../arc/scene/event/ElementGestureListener")
local Fill = require("../arc/graphics/g2d/Fill")
local HandCursorListener = require("../arc/scene/event/HandCursorListener")
local Icon = require("../gen/Icon") :: any
local Image = require("../arc/scene/ui/Image")
local ImageButton = require("../arc/scene/ui/ImageButton")
local InputListener = require("../arc/scene/event/InputListener")
local IntMap = require("../arc/struct/IntMap")
local Intersector = require("../arc/math/geom/Intersector")
local KeyCode = require("../arc/input/KeyCode")
local LAssembler = require("./LAssembler")
local LExecutor = require("./LExecutor")
local LStatement = require("./LStatement")
local LStatements = require("./LStatements")
local Lines = require("../arc/graphics/g2d/Lines")
local Mathf = require("../arc/math/Mathf")
local Num = require("../java/Num")
local Obj = require("../java/Obj")
local Pal = require("../graphics/Pal")
local Scl = require("../arc/scene/ui/layout/Scl")
local Seq = require("../arc/struct/Seq")
local Styles = require("../ui/Styles") :: any
local Table = require("../arc/scene/ui/layout/Table")
local Tex = require("../gen/Tex") :: any
local Time = require("../arc/util/Time")
local Tmp = require("../arc/util/Tmp")
local Tooltip = require("../arc/scene/ui/Tooltip")
local Touchable = require("../arc/scene/event/Touchable")
local Vars = require("../Vars")
local WidgetGroup = require("../arc/scene/ui/layout/WidgetGroup")
local WrapTable = require("../arc/scene/ui/layout/WrapTable")

local f32 = Num.f32

-- A class that extends another, as Element's header says.
local function extends(parent: any): any
	local class: any = setmetatable({}, parent)
	class.__index = class
	class.__newindex = (Element :: any).__newindex
	return class
end

local LCanvas = extends(Table)

export type LCanvas = any

local tmpOccupiers1 = Seq.new()
local tmpOccupiers2 = Seq.new()
local tmpBits1 = Bits.new()
local tmpBits2 = Bits.new()
local invalidJump = 2147483647 -- terrible hack
--ew static variables
LCanvas.canvas = nil
local dynamicJumpHeights = true

local DragLayout = extends(WidgetGroup)
LCanvas.DragLayout = DragLayout

local StatementElem = extends(Table)
LCanvas.StatementElem = StatementElem

local JumpButton = extends(ImageButton)
LCanvas.JumpButton = JumpButton

local JumpCurve = extends(Element)
LCanvas.JumpCurve = JumpCurve

function LCanvas.new(): LCanvas
	local self: any = setmetatable({}, LCanvas)
	Table.construct(self)
	self.statements = nil
	self.paneField = nil
	self.dragging = nil
	self.hoveredField = nil
	self.targetWidth = 0
	self.privileged = false
	self.tooltips = Seq.new()

	LCanvas.canvas = self

	local listener: any = InputListener.new()
	function listener.touchDown(_: any, _event: any, _x: number, _y: number, _pointer: number, _button: any): boolean
		--hide tooltips on tap
		for _, t in self.tooltips do
			t.container:toFront()
		end
		Core.app:post(function()
			self.tooltips:each(function(t: any)
				t:hide()
			end)
			self.tooltips:clear()
		end)
		return false
	end
	Core.scene:addListener(listener)

	self:rebuild()
	return self
end

-- How wide the scene is within its margins. Upstream takes the whole window, but beside a phone's notch a statement then
-- ends out of sight, its button to remove it and its jump's arrow with it.
local function room(): number
	local scene = Core.scene
	return f32(f32(Core.graphics:getWidth() - scene.marginLeft) - scene.marginRight)
end

-- Whether statement elements should have rows.
function LCanvas.isCompact(): boolean
	return room() < f32(Scl.scl(900) * f32(1.2))
end

function LCanvas.getTargetWidth(): number
	return if LCanvas.isCompact()
		then 410
		else Mathf.clamp(f32(f32(f32(room() / Scl.scl(1)) * f32(0.95)) - Scl.scl(80)), 400, 1200)
end

function LCanvas.tooltip(cell: any, key: string)
	local lkey = string.gsub(string.lower(key), " ", "")
	if not Core.bundle:has(lkey) then
		return
	end
	local tip = Tooltip.new(function(t)
		t:background(Styles.black8):margin(4):add("[lightgray]" .. Core.bundle:get(lkey)):style(Styles.outlineLabel)
	end)

	--mobile devices need long-press tooltips
	if Vars.mobile then
		local listener: any = ElementGestureListener.new(20, f32(0.4), f32(0.43), f32(0.15))
		function listener.longPress(_: any, element: any, x: number, y: number): boolean
			tip:show(element, x, y)
			LCanvas.canvas.tooltips:add(tip)
			--prevent touch down for other listeners
			for _, list in cell:get():getListeners() do
				if Obj.instanceOf(list, ClickListener) then
					list:cancel()
				end
			end
			return true
		end
		cell:get():addListener(listener)
	else
		cell:get():addListener(tip)
	end
end

function LCanvas.tooltipEnum(cell: any, key: any)
	local cl = LStatement.enumName(key) .. "." .. string.lower(key.name)
	if Core.bundle:has(cl) then
		LCanvas.tooltip(cell, cl)
	else
		LCanvas.tooltip(cell, "lenum." .. key.name)
	end
end

function LCanvas.rebuild(self: LCanvas)
	self.targetWidth = LCanvas.getTargetWidth()
	local s = if self.paneField ~= nil then self.paneField:getVisualScrollY() else 0
	local toLoad = if self.statements ~= nil then self:save() else nil

	self:clear()

	local statements = DragLayout.new(self)
	self.statements = statements

	self.paneField = self:paneCons(function(t)
		t:center()
		t:add(statements):pad(2):center():width(self.targetWidth)
		t:addChild(statements.jumps)

		statements.jumps.touchableField = Touchable.disabled
		statements.jumps:update(function()
			statements.jumps:setCullingArea(t:getCullingArea())
		end)
		statements.jumps.cullable = false
	end)
		:grow()
		:get()
	self.paneField:setFlickScroll(false)
	self.paneField:setScrollYForce(s)

	if toLoad ~= nil then
		self:load(toLoad)
	end
end

function LCanvas.addLStatement(self: LCanvas, statement: any)
	self.statements:addChild(StatementElem.new(self, statement))
end

function LCanvas.addAt(self: LCanvas, at: number, statement: any)
	self.statements:addChildAt(at, StatementElem.new(self, statement))
end

function LCanvas.save(self: LCanvas): string
	local st = self.statements:getChildren():map(function(s: any): any
		return s.st
	end)
	st:each(function(statement)
		statement:saveUI()
	end)

	return LAssembler.write(st)
end

function LCanvas.load(self: LCanvas, asm: string)
	self.statements.jumps:clear()

	local statements = LAssembler.read(asm, self.privileged)
	statements:truncate(LExecutor.maxInstructions)
	self.statements:clearChildren()
	for _, st in statements do
		self:addLStatement(st)
	end

	for _, st in statements do
		st:setupUI()
	end

	self.statements.updateJumpHeights = true
end

function LCanvas.clearStatements(self: LCanvas)
	self.statements.jumps:clear()
	self.statements:clearChildren()
end

function LCanvas.checkHovered(self: LCanvas): any
	local e = Core.scene:getHoverElement()
	while e ~= nil and not Obj.instanceOf(e, StatementElem) do
		e = e.parent
	end
	if e == nil or self:isDescendantOf(e) then
		return nil
	end
	return e
end

function LCanvas.act(self: LCanvas, delta: number)
	Table.act(self, delta)

	self.hoveredField = self:checkHovered()

	if Core.input:isTouched() then
		local y = Core.input:mouseY()
		local height = Core.graphics:getHeight()
		local dst = Num.min(f32(y - self.y), f32(height - y))
		if dst < Scl.scl(100) then --scroll margin
			local sign = Mathf.sign(f32(f32(height / 2) - y))
			self.paneField:setScrollY(f32(self.paneField:getScrollY() + f32(f32(sign * Scl.scl(15)) * Time.delta)))
		end
	end
end

-- DragLayout

function DragLayout.new(canvas: any): any
	local self: any = setmetatable({}, DragLayout)
	WidgetGroup.construct(self)
	self.canvas = canvas
	self.space = Scl.scl(10)
	self.prefWidth = 0
	self.prefHeight = 0
	self.seq = Seq.new()
	self.insertPosition = 0
	self.invalidated = false
	self.jumps = WidgetGroup.new()
	self.processedJumps = Seq.new()
	self.reprBefore = IntMap.new()
	self.reprAfter = IntMap.new()
	self.updateJumpHeights = true
	self:setTransform(true)
	return self
end

function DragLayout.layout(self: any)
	self.invalidated = true
	local cy = 0
	local seq, space, dragging = self.seq, self.space, self.canvas.dragging
	seq:clear()

	local children = self:getChildren()
	local totalHeight = 0
	for _, e: any in children do
		totalHeight = f32(totalHeight + f32(e:getPrefHeight() + space))
	end
	local targetWidth = Scl.scl(self.canvas.targetWidth)
	if not Mathf.equal(self.height, totalHeight, 1) or not Mathf.equal(self.width, targetWidth, 1) then
		self.height = totalHeight
		self.prefHeight = totalHeight
		self.width = targetWidth
		self.prefWidth = targetWidth
		self:invalidateHierarchy()
	end

	--layout everything normally
	for i = 0, children.size - 1 do
		local e = children:get(i)

		--ignore the dragged element
		if dragging == e then
			continue
		end

		e:setSize(self.width, e:getPrefHeight())
		e:setPosition(0, f32(totalHeight - cy), Align.topLeft)
		e:updateAddress(i)

		cy = f32(cy + f32(e:getPrefHeight() + space))
		seq:add(e)
	end

	--insert the dragged element if necessary
	if dragging ~= nil then
		--find real position of dragged element top
		local realY = f32(dragging:getY(Align.top) + dragging.translation.y)

		self.insertPosition = 0

		for i = 0, seq.size - 1 do
			local cur = seq:get(i)
			--find fit point
			if realY < cur.y and (i == seq.size - 1 or realY > seq:get(i + 1).y) then
				self.insertPosition = i + 1
				break
			end
		end

		local shiftAmount = f32(dragging:getHeight() + space)

		--shift elements below insertion point down
		for i = self.insertPosition, seq.size - 1 do
			local cur = seq:get(i)
			cur.y = f32(cur.y - shiftAmount)
		end
	end

	if dynamicJumpHeights then
		if self.updateJumpHeights then
			self:setJumpHeights()
		end
		self.updateJumpHeights = false
	end

	if self.parent ~= nil and Obj.instanceOf(self.parent, Table) then
		self:setCullingArea(self.parent:getCullingArea())
	end
end

-- Whether e's jump is over by the time cur begins; if so, its height is free again.
local function occupies(cur: any, occupied: any): (any) -> boolean
	return function(e)
		if e.jumpUIEnd > cur.jumpUIBegin then
			return true
		end
		occupied:clear(e.predHeight)
		return false
	end
end

function DragLayout.setJumpHeights(self: any)
	local jumpsChildren = self.jumps:getChildren()
	local processedJumps, reprBefore, reprAfter = self.processedJumps, self.reprBefore, self.reprAfter
	processedJumps:clear()
	reprBefore:clear()
	reprAfter:clear()
	for _, e2: any in jumpsChildren do
		e2:prepareHeight()
		if e2.jumpUIBegin == invalidJump then
			continue
		end
		if e2.flipped then
			local prev = reprAfter:get(e2.jumpUIBegin)
			if prev ~= nil and prev.jumpUIEnd >= e2.jumpUIEnd then
				continue
			end
			reprAfter:put(e2.jumpUIBegin, e2)
		else
			local prev = reprBefore:get(e2.jumpUIEnd)
			if prev ~= nil and prev.jumpUIBegin <= e2.jumpUIBegin then
				continue
			end
			reprBefore:put(e2.jumpUIEnd, e2)
		end
	end
	for _, map in { reprBefore, reprAfter } do
		for _, curve in map:values() do
			processedJumps:add(curve)
		end
	end
	processedJumps:sort(function(a: any, b: any)
		return a.jumpUIBegin - b.jumpUIBegin
	end)

	local occupiers = tmpOccupiers1
	local occupied = tmpBits1
	occupiers:clear()
	occupied:clear()
	for i = 0, processedJumps.size - 1 do
		local cur = processedJumps:get(i)
		occupiers:retainAll(occupies(cur, occupied))
		local h = self:getJumpHeight(i, occupiers, occupied)
		occupiers:add(cur)
		occupied:set(h)
	end

	occupiers:clear()

	for _, e2: any in jumpsChildren do
		if e2.jumpUIBegin == invalidJump then
			continue
		end
		e2.predHeight = if e2.flipped
			then reprAfter:get(e2.jumpUIBegin).predHeight
			else reprBefore:get(e2.jumpUIEnd).predHeight
		e2.markedDone = true
	end
end

function DragLayout.getJumpHeight(self: any, index: number, occupiers: any, occupied: any): number
	local processedJumps = self.processedJumps
	local jmp = processedJumps:get(index)
	if jmp.markedDone then
		return jmp.predHeight
	end

	local tmpOccupiers = tmpOccupiers2
	local tmpOccupied = tmpBits2
	tmpOccupiers:set(occupiers)
	tmpOccupied:setBits(occupied)

	local max = -1
	for i = index + 1, processedJumps.size - 1 do
		local cur = processedJumps:get(i)
		if cur.jumpUIEnd > jmp.jumpUIEnd then
			continue
		end
		tmpOccupiers:retainAll(occupies(cur, tmpOccupied))
		local h = self:getJumpHeight(i, tmpOccupiers, tmpOccupied)
		tmpOccupiers:add(cur)
		tmpOccupied:set(h)
		max = math.max(max, h)
	end

	jmp.predHeight = occupied:nextClearBit(max + 1)
	jmp.markedDone = true

	tmpOccupiers:clear()

	return jmp.predHeight
end

function DragLayout.getPrefWidth(self: any): number
	return self.prefWidth
end

function DragLayout.getPrefHeight(self: any): number
	return self.prefHeight
end

function DragLayout.draw(self: any)
	Draw.alpha(self.parentAlpha)

	--draw selection box indicating placement position
	local dragging = self.canvas.dragging
	if dragging ~= nil and self.insertPosition <= self.seq.size then
		local shiftAmount = dragging:getHeight()
		local lastX = self.x
		local lastY = if self.insertPosition == 0
			then f32(self.height + self.y)
			else f32(f32(self.seq:get(self.insertPosition - 1).y + self.y) - self.space)

		Tex.pane:draw(lastX, f32(lastY - shiftAmount), self.width, dragging:getHeight())
	end

	if self.invalidated then
		for _, c: any in self.children do
			c.cullable = false
		end
	end

	WidgetGroup.draw(self)

	if self.invalidated then
		for _, c: any in self.children do
			c.cullable = true
		end
		self.invalidated = false
	end
end

function DragLayout.finishLayout(self: any)
	local canvas = self.canvas
	if canvas.dragging ~= nil then
		--reset translation first
		for _, child: any in self:getChildren() do
			child:setTranslation(0, 0)
		end
		self:clearChildren()

		--reorder things
		local seq = self.seq
		for i = 0, math.min(self.insertPosition, seq.size) - 1 do
			self:addChild(seq:get(i))
		end

		self:addChild(canvas.dragging)

		for i = self.insertPosition, seq.size - 1 do
			self:addChild(seq:get(i))
		end

		canvas.dragging = nil
		self:invalidateHierarchy()
	end

	self.updateJumpHeights = true
end

-- StatementElem

-- The title bar's touches, which drag the statement.
local function dragListener(self: any): any
	local canvas = self.canvas
	local lastx, lasty = 0, 0

	local listener: any = InputListener.new()
	function listener.touchDown(_: any, event: any, x: number, y: number, _pointer: number, button: any): boolean
		--don't start dragging when pressing the menu buttons
		if Obj.instanceOf(event.targetActor, Image) then
			return false
		end

		if button == KeyCode.mouseMiddle then
			self:copy()
			return false
		end

		local v = self:localToParentCoordinates(Tmp.v1:set(x, y))
		lastx = v.x
		lasty = v.y
		canvas.dragging = self
		self:toFront()
		canvas.statements.updateJumpHeights = true
		canvas.statements:invalidate()
		return true
	end

	function listener.touchDragged(_: any, _event: any, x: number, y: number, _pointer: number)
		local v = self:localToParentCoordinates(Tmp.v1:set(x, y))

		self.translation:add(f32(v.x - lastx), f32(v.y - lasty))
		lastx = v.x
		lasty = v.y

		canvas.statements:invalidate()
	end

	function listener.touchUp(_: any, _event: any, _x: number, _y: number, _pointer: number, _button: any)
		canvas.statements:finishLayout()
	end
	return listener
end

function StatementElem.new(canvas: any, st: any): any
	local self: any = setmetatable({}, StatementElem)
	Table.construct(self)
	self.canvas = canvas
	self.st = st
	self.index = 0
	self.addressLabel = nil
	st.elem = self

	self:background(Tex.whitePane)
	self:setColor(st:category().color)
	self:margin(0)
	self.touchableField = Touchable.enabled

	local function full(): boolean
		return LCanvas.canvas.statements:getChildren().size >= LExecutor.maxInstructions
	end

	self:table(Tex.whiteui, function(t)
		t.color:set(self.color)
		t:addListener(HandCursorListener.new())

		t:margin(6)
		t.touchableField = Touchable.enabled

		t:add(st:localizedName()):style(Styles.outlineLabel):name("statement-name"):color(self.color):padRight(8)
		t:add():growX()

		self.addressLabel = t:add(tostring(self.index)):style(Styles.outlineLabel):color(self.color):padRight(8):get()

		--taken from foo's client
		t:button(Icon.add, Styles.logici, function()
			Vars.ui.logic:showAddDialog(self.index + 1)
		end)
			:disabledBoolf(full)
			:size(24)
			:padRight(6)

		t:button(Icon.copy, Styles.logici, function() end)
			:size(24)
			:padRight(6)
			:disabledBoolf(full)
			:get()
			:tapped(function()
				self:copy()
			end)

		t:button(Icon.cancel, Styles.logici, function()
			self:remove()
			canvas.dragging = nil
			canvas.statements.updateJumpHeights = true
		end):size(24)

		t:addListener(dragListener(self))
	end)
		:growX()
		:height(38)

	self:row()

	local t = if st:useWrapping() then WrapTable.new() else Table.new()

	t:left()
	t:marginLeft(4)
	t:setColor(self.color)
	if st:useWrapping() then
		t:marginRight(4)
	end
	st:buildTable(t)

	self:add(t):pad(4):padTop(2):left():grow()

	self:marginBottom(7)
	return self
end

function StatementElem.updateAddress(self: any, index: number)
	self.index = index
	self.addressLabel:setText(tostring(index))
end

function StatementElem.copy(self: any)
	local statements = self.canvas.statements
	self.st:saveUI()
	local copy = self.st:copy()

	if copy ~= nil and getmetatable(copy) == LStatements.JumpStatement and copy.destIndex ~= -1 then
		local index = statements:getChildren():indexOf(self)
		if index ~= -1 and index < copy.destIndex then
			copy.destIndex += 1
		end
	end

	if copy ~= nil then
		local s = StatementElem.new(self.canvas, copy)

		statements:addChildAfter(self, s)
		copy.elem = s
		copy:setupUI()
		statements.updateJumpHeights = true
	end
end

function StatementElem.draw(self: any)
	local pad = 5
	local x, y, width, height = self.x, self.y, self.width, self.height
	Fill.dropShadow(
		f32(x + f32(width / 2)),
		f32(y + f32(height / 2)),
		f32(width + pad),
		f32(height + pad),
		10,
		f32(f32(0.9) * self.parentAlpha)
	)

	Draw.color(0, 0, 0, f32(f32(0.3) * self.parentAlpha))
	Fill.crect(x, y, width, height)
	Draw.reset()

	Table.draw(self)
end

-- JumpButton

function JumpButton.new(getter: () -> any, setter: (any) -> (), elem: any): any
	local self: any = setmetatable({}, JumpButton)
	local style = ImageButton.ImageButtonStyle.new()
	style.imageUpColor = Color.white
	ImageButton.construct(self, Tex.logicNode, style)

	self.hoverColor = Pal.place
	self.selecting = false
	self.mx = 0
	self.my = 0
	self.elem = elem
	self.to = getter
	self.listener = ClickListener.new()
	self:addListener(self.listener)

	local listener: any = InputListener.new()
	function listener.touchDown(_: any, _event: any, x: number, y: number, _pointer: number, _code: any): boolean
		self.selecting = true
		setter(nil)
		self.mx = x
		self.my = y
		LCanvas.canvas.statements.updateJumpHeights = true
		return true
	end

	function listener.touchDragged(_: any, _event: any, x: number, y: number, _pointer: number)
		self.mx = x
		self.my = y
	end

	function listener.touchUp(_: any, _event: any, x: number, y: number, _pointer: number, _code: any)
		self:localToStageCoordinates(Tmp.v1:set(x, y))
		local hovered = LCanvas.canvas.hoveredField

		if hovered ~= nil and not self:isDescendantOf(hovered) then
			setter(hovered)
		else
			setter(nil)
		end
		self.selecting = false
		LCanvas.canvas.statements.updateJumpHeights = true
	end
	self:addListener(listener)

	self:update(function()
		local to = getter()
		if to ~= nil and to.parent == nil then
			setter(nil)
		end

		self:setColor(if self.listener:isOver() then self.hoverColor else Color.white)
		self:getStyle().imageUpColor = self.color
	end)

	self.curve = JumpCurve.new(self)
	return self
end

-- Protected.
function JumpButton.setScene(self: any, stage: any)
	ImageButton.setScene(self, stage)

	if stage == nil then
		self.curve:remove()
	else
		LCanvas.canvas.statements.jumps:addChild(self.curve)
	end
end

-- JumpCurve

function JumpCurve.new(button: any): any
	local self: any = setmetatable({}, JumpCurve)
	Element.construct(self)
	self.button = button
	self.invertedHeight = false

	-- for jump prediction; see DragLayout
	self.predHeight = 0
	self.markedDone = false
	self.jumpUIBegin = 0
	self.jumpUIEnd = 0
	self.flipped = false

	self.uiHeight = 60
	return self
end

function JumpCurve.setSize(self: any, width: number, height: number)
	if height < 0 then
		self.y = f32(self.y + height)
		height = -height
		self.invertedHeight = true
	end
	Element.setSize(self, width, height)
end

function JumpCurve.act(self: any, delta: number)
	Element.act(self, delta)

	--MDTX(WayZer, 2024/8/6) Support Cull
	self.invertedHeight = false
	local button = self.button
	local desc = LCanvas.canvas.statements.jumps.parent
	local t = Tmp.v1:set(f32(button:getWidth() / 2), f32(button:getHeight() / 2))
	button:localToAscendantCoordinates(desc, t)
	self:setPosition(t.x, t.y)
	local to = button.to()
	local hover = if to == nil and button.selecting then LCanvas.canvas.hoveredField else to
	if hover ~= nil then
		t:set(hover:getWidth(), f32(hover:getHeight() / 2))
		hover:localToAscendantCoordinates(desc, t)
		self:setSize(f32(t.x - self.x), f32(t.y - self.y))
	elseif button.selecting then
		self:setSize(button.mx, button.my)
	else
		self:setSize(0, 0)
	end

	if button.listener:isOver() then
		self:toFront()
	end
end

function JumpCurve.draw(self: any)
	local height = self.height
	if height == 0 then
		return
	end
	local inverted = self.invertedHeight
	local t = Tmp.v1:set(self.width, if not inverted then height else 0)
	local r = Tmp.v2:set(0, if not inverted then 0 else height)

	local desc = LCanvas.canvas.paneField
	self:localToAscendantCoordinates(desc, r)
	self:localToAscendantCoordinates(desc, t)

	self:drawCurve(r.x, r.y, t.x, t.y)

	local s = self.button:getWidth()
	Draw.color(self.button.color, self.parentAlpha)
	Tex.logicNode:draw(f32(t.x + f32(s * 0.75)), f32(t.y - f32(s / 2)), -s, s)
	Draw.reset()
end

function JumpCurve.drawCurve(self: any, x: number, y: number, x2: number, y2: number)
	Lines.stroke(Scl.scl(4), self.button.color)
	Draw.alpha(self.parentAlpha)

	local portrait = Core.graphics:isPortrait()

	-- exponential smoothing
	self.uiHeight = Mathf.lerp(
		f32(Scl.scl(if portrait then 20 else 40) + f32(Scl.scl(if portrait then 8 else 10) * self.predHeight)),
		self.uiHeight,
		if dynamicJumpHeights then Mathf.pow(f32(0.9), Time.delta) else 0
	)
	local uiHeight = self.uiHeight

	--trapezoidal jumps
	local dy = f32(f32((if y2 == y then 0 elseif y2 > y then 1 else -1) * uiHeight) * 0.5)
	local side = f32(x + uiHeight)
	--there's absolutely a better way to detect invalid trapezoids, but this probably isn't *that* slow and I don't care to fix it right now
	if Intersector.intersectSegments(x, y, side, f32(y + dy), x2, y2, side, f32(y2 - dy), Tmp.v3) then
		Lines.beginLine()
		Lines.linePoint(x, y)
		Lines.linePoint(Tmp.v3.x, Tmp.v3.y)
		Lines.linePoint(x2, y2)
		Lines.endLine()
	else
		Lines.beginLine()
		Lines.linePoint(x, y)
		Lines.linePoint(side, f32(y + dy))
		Lines.linePoint(side, f32(y2 - dy))
		Lines.linePoint(x2, y2)
		Lines.endLine()
	end
end

function JumpCurve.prepareHeight(self: any)
	local to = self.button.to()
	if to == nil then
		self.markedDone = true
		self.predHeight = 0
		self.flipped = false
		self.jumpUIBegin = invalidJump
		self.jumpUIEnd = invalidJump
	else
		self.markedDone = false
		local i = self.button.elem.index
		local j = to.index
		self.flipped = i >= j
		self.jumpUIBegin = math.min(i, j)
		self.jumpUIEnd = math.max(i, j)
		-- height will be recalculated later
	end
end

return LCanvas
