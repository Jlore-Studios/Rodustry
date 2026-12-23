--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/logic/LCanvas.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: a view-model: what shows it gives it sizes and touches, and draws it.

-- The logic editor's canvas: a program's statements in a column, to drag, copy and remove, and the arrows from each jump
-- to its target. The nested classes are DragLayout (statements), StatementElem, JumpButton and JumpCurve.
--
-- The translation. The canvas is EditorUi's data, and whatever shows it (a "view") does what Arc's scene did upstream:
-- - It gives each StatementElem its height with setPrefHeight, and calls statements:validate() before it reads x, y, width and height,
--   which count from the bottom as upstream's do.
-- - It calls act(delta) each frame, and sets hovered to the StatementElem under the mouse.
-- - A drag is a StatementElem's touchDown, touchDragged and touchUp, with positions in the statements' coordinates.
--   A JumpButton's touches are its own.
-- - pane holds the scroll: scrollY, which act moves near the canvas's edges, and maxY, which the view sets.
-- - popup is the EditorUi.Popup that is open, or nil.
-- - The elements are always part of the scene. Upstream's join it when the dialog opens, in the same order.
-- - tooltip(Cell, String) keeps its name, and tooltip(Cell, Enum) is tooltipEnum: each sets the element's tip.
-- - JumpCurve.drawCurve returns the line it draws, x and y in turn.
local Bits = require("../arc/struct/Bits")
local Color = require("../arc/graphics/Color")
local Core = require("../arc/Core")
local EditorUi = require("./EditorUi")
local IntMap = require("../arc/struct/IntMap")
local Intersector = require("../arc/math/geom/Intersector")
local LAssembler = require("./LAssembler")
local LExecutor = require("./LExecutor")
local LStatement = require("./LStatement")
local LStatements = require("./LStatements")
local Mathf = require("../arc/math/Mathf")
local Num = require("../java/Num")
local Pal = require("../graphics/Pal")
local Scl = require("../arc/scene/ui/layout/Scl")
local Seq = require("../arc/struct/Seq")
local Time = require("../arc/util/Time")
local Vars = require("../Vars")
local Vec2 = require("../arc/math/geom/Vec2")

local f32 = Num.f32

local LCanvas: any = {}
LCanvas.__index = LCanvas

local tmpOccupiers1 = Seq.new()
local tmpOccupiers2 = Seq.new()
local tmpBits1 = Bits.new()
local tmpBits2 = Bits.new()
local invalidJump = 2147483647 -- terrible hack
--ew static variables
LCanvas.canvas = nil
local dynamicJumpHeights = true

local DragLayout: any = setmetatable({}, EditorUi.Group)
DragLayout.__index = DragLayout
LCanvas.DragLayout = DragLayout

local StatementElem: any = setmetatable({}, EditorUi.Table)
StatementElem.__index = StatementElem
LCanvas.StatementElem = StatementElem

local JumpButton: any = setmetatable({}, EditorUi.Button)
JumpButton.__index = JumpButton
LCanvas.JumpButton = JumpButton

local JumpCurve: any = setmetatable({}, EditorUi.Element)
JumpCurve.__index = JumpCurve
LCanvas.JumpCurve = JumpCurve

function LCanvas.new(): any
	local self: any = setmetatable({}, LCanvas)
	LCanvas.canvas = self
	self.statements = nil
	self.pane = { scrollY = 0, maxY = 0 }
	self.dragging = nil
	self.hovered = nil
	self.targetWidth = 0
	self.privileged = false
	self.popup = nil
	-- The canvas's place, for the scroll at its edges.
	self.y = 0

	self:rebuild()
	return self
end

-- Whether statement elements should have rows.
function LCanvas.isCompact(): boolean
	return Core.graphics:getWidth() < f32(Scl.scl(900) * f32(1.2))
end

function LCanvas.getTargetWidth(): number
	return if LCanvas.isCompact()
		then 410
		else Mathf.clamp(f32(f32(f32(Core.graphics:getWidth() / Scl.scl(1)) * f32(0.95)) - Scl.scl(80)), 400, 1200)
end

function LCanvas.tooltip(cell: any, key: string)
	local lkey = string.gsub(string.lower(key), " ", "")
	if Core.bundle:has(lkey) then
		cell:get().tip = "[lightgray]" .. Core.bundle:get(lkey)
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

function LCanvas.rebuild(self: any)
	self.targetWidth = LCanvas.getTargetWidth()
	local s = self.pane.scrollY
	local toLoad = if self.statements ~= nil then self:save() else nil

	if self.statements ~= nil then
		self.statements:setScene(false)
	end

	self.statements = DragLayout.new(self)
	self.pane.scrollY = s

	if toLoad ~= nil then
		self:load(toLoad)
	end
end

function LCanvas.add(self: any, statement: any)
	self.statements:addChild(StatementElem.new(self, statement))
end

function LCanvas.addAt(self: any, at: number, statement: any)
	self.statements:addChildAt(at, StatementElem.new(self, statement))
end

function LCanvas.save(self: any): string
	local st = self.statements:getChildren():map(function(s)
		return s.st
	end)
	st:each(function(statement)
		statement:saveUI()
	end)

	return LAssembler.write(st)
end

function LCanvas.load(self: any, asm: string)
	self.statements.jumps:clearChildren()

	local statements = LAssembler.read(asm, self.privileged)
	statements:truncate(LExecutor.maxInstructions)
	self.statements:clearChildren()
	for _, st in statements do
		self:add(st)
	end

	for _, st in statements do
		st:setupUI()
	end

	self.statements.updateJumpHeights = true
end

function LCanvas.clearStatements(self: any)
	self.statements.jumps:clearChildren()
	self.statements:clearChildren()
end

function LCanvas.act(self: any, _delta: number)
	local jumps = self.statements.jumps:getChildren()
	for _, curve in jumps:toArray() do
		curve.button:update()
		curve:act()
	end

	-- A popup goes with the button that opened it.
	if self.popup ~= nil and not self.popup.button.scene then
		self.popup:hide()
	end

	if Core.input ~= nil and Core.input:isTouched() then
		local y = Core.input:mouseY()
		local height = Core.graphics:getHeight()
		local dst = math.min(f32(y - self.y), f32(height - y))
		if dst < Scl.scl(100) then --scroll margin
			local sign = Mathf.sign(f32(f32(height / 2) - y))
			self:setScrollY(f32(self.pane.scrollY + f32(f32(sign * Scl.scl(15)) * Time.delta)))
		end
	end
end

function LCanvas.setScrollY(self: any, scrollY: number)
	self.pane.scrollY = Mathf.clamp(scrollY, 0, self.pane.maxY)
end

-- DragLayout

function DragLayout.new(canvas: any): any
	local self: any = EditorUi.Group.construct(setmetatable({}, DragLayout), "statements")
	self.canvas = canvas
	self.space = Scl.scl(10)
	self.x = 0
	self.y = 0
	self.width = 0
	self.height = 0
	self.prefWidth = 0
	self.prefHeight = 0
	self.seq = Seq.new()
	self.insertPosition = 0
	self.jumps = EditorUi.Group.new("jumps")
	self.jumps.scene = true
	self.processedJumps = Seq.new()
	self.reprBefore = IntMap.new()
	self.reprAfter = IntMap.new()
	self.updateJumpHeights = true
	self.needsLayout = true
	self.scene = true
	return self
end

function DragLayout.invalidate(self: any)
	self.needsLayout = true
end

function DragLayout.childrenChanged(self: any)
	self.needsLayout = true
end

-- Lays the statements out again if anything changed.
function DragLayout.validate(self: any)
	if self.needsLayout or self.updateJumpHeights then
		self.needsLayout = false
		self:layout()
	end
end

function DragLayout.layout(self: any)
	local cy = 0
	self.seq:clear()
	local space, dragging = self.space, self.canvas.dragging

	local totalHeight = 0
	for _, e in self:getChildren() do
		totalHeight = f32(totalHeight + f32(e.prefHeight + space))
	end
	local targetWidth = Scl.scl(self.canvas.targetWidth)
	if not Mathf.equal(self.height, totalHeight, 1) or not Mathf.equal(self.width, targetWidth, 1) then
		self.height = totalHeight
		self.prefHeight = totalHeight
		self.width = targetWidth
		self.prefWidth = targetWidth
	end

	--layout everything normally
	local children = self:getChildren()
	for i = 0, children.size - 1 do
		local e = children:get(i)

		--ignore the dragged element
		if dragging == e then
			continue
		end

		e.width = self.width
		e.height = e.prefHeight
		e.x = 0
		e.y = f32(f32(totalHeight - cy) - e.height)
		e:updateAddress(i)

		cy = f32(cy + f32(e.prefHeight + space))
		self.seq:add(e)
	end

	--insert the dragged element if necessary
	if dragging ~= nil then
		--find real position of dragged element top
		local realY = f32(f32(dragging.y + dragging.height) + dragging.translation.y)

		self.insertPosition = 0

		local seq = self.seq
		for i = 0, seq.size - 1 do
			local cur = seq:get(i)
			--find fit point
			if realY < cur.y and (i == seq.size - 1 or realY > seq:get(i + 1).y) then
				self.insertPosition = i + 1
				break
			end
		end

		local shiftAmount = f32(dragging.height + space)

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
	for _, e2 in jumpsChildren do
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

	for _, e2 in jumpsChildren do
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

-- The box that shows where the dragged statement will go: x, y, width and height, or nil.
function DragLayout.getPlacement(self: any): (number?, number?, number?, number?)
	local dragging = self.canvas.dragging
	if dragging == nil or self.insertPosition > self.seq.size then
		return nil, nil, nil, nil
	end
	local lastY = if self.insertPosition == 0
		then f32(self.height + self.y)
		else f32(f32(self.seq:get(self.insertPosition - 1).y + self.y) - self.space)
	return self.x, f32(lastY - dragging.height), self.width, dragging.height
end

function DragLayout.finishLayout(self: any)
	local canvas = self.canvas
	if canvas.dragging ~= nil then
		--reset translation first
		for _, child in self:getChildren() do
			child.translation:set(0, 0)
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
		self:invalidate()
	end

	self.updateJumpHeights = true
end

-- StatementElem

function StatementElem.new(canvas: any, st: any): any
	local self: any = EditorUi.Table.construct(setmetatable({}, StatementElem), "statement")
	self.canvas = canvas
	self.st = st
	self.index = 0
	self.x = 0
	self.y = 0
	self.width = 0
	self.height = 0
	self.prefHeight = 0
	self.translation = Vec2.new()
	-- What the title says, if it isn't only the statement's name.
	self.title = nil
	self.lastx = 0
	self.lasty = 0
	st.elem = self

	self:background("whitePane")
	self:setColor(st:category().color)
	self:margin(0)

	local function full(): boolean
		return canvas.statements:getChildren().size >= LExecutor.maxInstructions
	end

	self:table(function(t)
		t.color:set(self.color)

		t:margin(6)

		local name = st:localizedName()
		self.titleLabel = t:add(EditorUi.Label.new(function(): string
			return if self.title ~= nil then self.title() else name
		end))
			:name("statement-name")
			:color(self.color)
			:padRight(8)
			:get()
		t:add():growX()

		self.addressLabel = t:add(EditorUi.Label.new(function(): string
			return tostring(self.index)
		end))
			:color(self.color)
			:padRight(8)
			:get()

		--taken from foo's client
		t:imageButton("add", "logici", nil, function()
			Vars.ui.logic:showAddDialog(self.index + 1)
		end)
			:disabled(full)
			:size(24)
			:padRight(6)

		t:imageButton("copy", "logici", nil, function() end):size(24):padRight(6):disabled(full):get():tapped(function()
			self:copy()
		end)

		t:imageButton("cancel", "logici", nil, function()
			self:remove()
			canvas.dragging = nil
			canvas.statements.updateJumpHeights = true
		end):size(24)
	end, "whiteui")
		:growX()
		:height(38)

	self:row()

	local t = if st:useWrapping() then EditorUi.Table.newWrapping() else EditorUi.Table.new()

	t:left()
	t:marginLeft(4)
	t:setColor(self.color)
	if st:useWrapping() then
		t:marginRight(4)
	end
	st:buildTable(t)
	-- The table the statement built itself in.
	self.body = t

	self:add(t):pad(4):padTop(2):left():grow()

	self:marginBottom(7)
	return self
end

function StatementElem.setPrefHeight(self: any, height: number)
	if self.prefHeight ~= height then
		self.prefHeight = height
		self.canvas.statements:invalidate()
	end
end

function StatementElem.updateAddress(self: any, index: number)
	self.index = index
end

-- A touch on the title bar, but not on its buttons. Returns whether a drag began.
function StatementElem.touchDown(self: any, x: number, y: number, mouseMiddle: boolean?): boolean
	if mouseMiddle then
		self:copy()
		return false
	end

	local statements = self.canvas.statements
	self.lastx = f32(x)
	self.lasty = f32(y)
	self.canvas.dragging = self
	self:toFront()
	statements.updateJumpHeights = true
	statements:invalidate()
	return true
end

function StatementElem.touchDragged(self: any, x: number, y: number)
	self.translation:add(f32(x - self.lastx), f32(y - self.lasty))
	self.lastx = f32(x)
	self.lasty = f32(y)

	self.canvas.statements:invalidate()
end

function StatementElem.touchUp(self: any)
	self.canvas.statements:finishLayout()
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

-- JumpButton

function JumpButton.new(getter: () -> any, setter: (any) -> (), elem: any): any
	local self: any = EditorUi.Button.construct(setmetatable({}, JumpButton), "jump", "logicNode")
	self.elem = elem
	self.to = getter
	self.setter = setter
	self.selecting = false
	self.mx = 0
	self.my = 0
	-- Whether the mouse is over the button, which the view sets.
	self.over = false
	self.curve = JumpCurve.new(self)
	return self
end

function JumpButton.touchDown(self: any, x: number, y: number): boolean
	self.selecting = true
	self.setter(nil)
	self.mx = x
	self.my = y
	LCanvas.canvas.statements.updateJumpHeights = true
	return true
end

function JumpButton.touchDragged(self: any, x: number, y: number)
	self.mx = x
	self.my = y
end

function JumpButton.touchUp(self: any)
	local elem = LCanvas.canvas.hovered

	if elem ~= nil and not self:isDescendantOf(elem) then
		self.setter(elem)
	else
		self.setter(nil)
	end
	self.selecting = false
	LCanvas.canvas.statements.updateJumpHeights = true
end

function JumpButton.update(self: any)
	local to = self.to()
	if to ~= nil and to.parent == nil then
		self.setter(nil)
	end

	self:setColor(if self.over then Pal.place else Color.white)
end

function JumpButton.setScene(self: any, scene: boolean)
	EditorUi.Button.setScene(self, scene)

	if not scene then
		self.curve:remove()
	else
		LCanvas.canvas.statements.jumps:addChild(self.curve)
	end
end

-- JumpCurve

function JumpCurve.new(button: any): any
	local self: any = EditorUi.Element.construct(setmetatable({}, JumpCurve), "jumpCurve")
	self.button = button

	-- for jump prediction; see DragLayout
	self.predHeight = 0
	self.markedDone = false
	self.jumpUIBegin = 0
	self.jumpUIEnd = 0
	self.flipped = false

	self.uiHeight = 60
	return self
end

function JumpCurve.act(self: any)
	if self.button.over then
		self:toFront()
	end
end

-- The statement the arrow points to: the jump's target, or while the player picks one, the one under the mouse. With
-- neither, it points to the mouse, at the button's mx and my, while the player picks, and doesn't show otherwise.
function JumpCurve.getTarget(self: any): any
	local button = self.button
	local to = button.to()
	return if to == nil and button.selecting then LCanvas.canvas.hovered else to
end

function JumpCurve.drawCurve(self: any, x: number, y: number, x2: number, y2: number): { number }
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
	local cross = Vec2.new()
	if Intersector.intersectSegments(x, y, side, f32(y + dy), x2, y2, side, f32(y2 - dy), cross) then
		return { x, y, cross.x, cross.y, x2, y2 }
	else
		return { x, y, side, f32(y + dy), side, f32(y2 - dy), x2, y2 }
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
