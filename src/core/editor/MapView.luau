--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/editor/MapView.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: an element is a plain table with its bounds, not a scene's; draw() leaves the clipping to its host.

-- The map editor's view of the map: it moves and zooms the map, turns the mouse and touches into the tools' strokes, and
-- draws the map, its grid and the brush.
--
-- A view is made on a client: Core.input, whose first processor its GestureDetector becomes, Core.app and Vars.editor
-- are there. The host's scene holds it:
--   - It sets x, y, width and height (setBounds) and hands input to `listener` as a scene hands an element's
--     InputListener events, in the view's own coordinates: mouseMoved, enter, touchDown, touchUp and touchDragged, whose
--     event argument may be nil. It calls act(delta) each frame, then draw().
--   - Core.scene is what holds the keyboard's and the scroll wheel's focus: getKeyboardFocus(), hasField(),
--     getScrollFocus(), setScrollFocus(element), getHoverElement(), marginLeft and marginBottom. A focused element has
--     isDescendantOf(element).
--   - Vars.ui has editor (resetSaved(), isShown()) and consolefrag (shown()).
--   - Java clips what draw() draws to the view's bounds (ScissorStack). The host does here: a Roblox frame clips its
--     children. As Java's does, draw() draws nothing where the view has no area.
--
-- project returns Tmp.p1, as Java's does.
local Bresenham2 = require("../arc/math/geom/Bresenham2")
local Binding = require("../input/Binding")
local Color = require("../arc/graphics/Color")
local Core = require("../arc/Core")
local Draw = require("../arc/graphics/g2d/Draw")
local EditorTool = require("./EditorTool")
local Geometry = require("../arc/math/geom/Geometry")
local GestureDetector = require("../arc/input/GestureDetector")
local GridImage = require("../ui/GridImage")
local KeyCode = require("../arc/input/KeyCode")
local Lines = require("../arc/graphics/g2d/Lines")
local MapEditor = require("./MapEditor")
local Mathf = require("../arc/math/Mathf")
local Num = require("../java/Num")
local Pal = require("../graphics/Pal")
local Point2 = require("../arc/math/geom/Point2")
local Scl = require("../arc/scene/ui/layout/Scl")
local Time = require("../arc/util/Time")
local Tmp = require("../arc/util/Tmp")
local Vars = require("../Vars")
local Vec2 = require("../arc/math/geom/Vec2")

local f32, toInt = Num.f32, Num.toInt

type KeyCode = KeyCode.KeyCode

local MapView: any = setmetatable({}, GestureDetector.GestureListener)
MapView.__index = MapView

export type MapView = any

-- What the view does with the events its scene hands it.
local InputListener = {}
InputListener.__index = InputListener

function InputListener.mouseMoved(self: any, _event: any, x: number, y: number): boolean
	local view = self.view
	view.mousex = f32(x)
	view.mousey = f32(y)
	view:requestScroll()

	return false
end

function InputListener.enter(self: any, _event: any, _x: number, _y: number, _pointer: number, _fromActor: any)
	self.view:requestScroll()
end

function InputListener.touchDown(
	self: any,
	_event: any,
	x: number,
	y: number,
	pointer: number,
	button: KeyCode
): boolean
	local view = self.view
	if pointer ~= 0 then
		return false
	end

	if
		not Vars.mobile
		and button ~= KeyCode.mouseLeft
		and button ~= KeyCode.mouseMiddle
		and button ~= KeyCode.mouseRight
	then
		return true
	end

	if button == KeyCode.mouseRight then
		view.lastTool = view.tool
		view.tool = EditorTool.eraser
	end

	if button == KeyCode.mouseMiddle then
		view.lastTool = view.tool
		view.tool = EditorTool.zoom
	end

	view.mousex = f32(x)
	view.mousey = f32(y)

	local p = view:project(x, y)
	view.lastx = p.x
	view.lasty = p.y
	view.startx = p.x
	view.starty = p.y
	view.tool:touched(p.x, p.y)
	self.firstTouch:set(p)

	if view.tool.edit then
		Vars.ui.editor:resetSaved()
	end

	view.drawing = true
	return true
end

function InputListener.touchUp(self: any, _event: any, x: number, y: number, _pointer: number, button: KeyCode)
	local view = self.view
	if
		not Vars.mobile
		and button ~= KeyCode.mouseLeft
		and button ~= KeyCode.mouseMiddle
		and button ~= KeyCode.mouseRight
	then
		return
	end

	view.drawing = false

	local p = view:project(x, y)

	if view.tool == EditorTool.line then
		Vars.ui.editor:resetSaved()
		view.tool:touchedLine(view.startx, view.starty, p.x, p.y)
	end

	Vars.editor:flushOp()

	if (button == KeyCode.mouseMiddle or button == KeyCode.mouseRight) and view.lastTool ~= nil then
		view.tool = view.lastTool
		view.lastTool = nil
	end
end

function InputListener.touchDragged(self: any, _event: any, x: number, y: number, _pointer: number)
	local view = self.view
	local firstTouch = self.firstTouch
	view.mousex = f32(x)
	view.mousey = f32(y)

	local p = view:project(x, y)

	if view.drawing and view.tool.draggable and not (p.x == view.lastx and p.y == view.lasty) then
		Vars.ui.editor:resetSaved()
		Bresenham2.line(view.lastx, view.lasty, p.x, p.y, function(cx: number, cy: number)
			view.tool:touched(cx, cy)
		end)
	end

	if view.tool == EditorTool.line and view.tool.mode == 1 then
		if math.abs(p.x - firstTouch.x) > math.abs(p.y - firstTouch.y) then
			view.lastx = p.x
			view.lasty = firstTouch.y
		else
			view.lastx = firstTouch.x
			view.lasty = p.y
		end
	else
		view.lastx = p.x
		view.lasty = p.y
	end
end

function MapView.new(): MapView
	local self: any = setmetatable({
		tool = EditorTool.zoom,
		offsetx = 0,
		offsety = 0,
		zoomField = 1,
		grid = false,
		image = GridImage.new(0, 0),
		vec = Vec2.new(),
		brushPolygons = {},
		drawing = false,
		lastx = 0,
		lasty = 0,
		startx = 0,
		starty = 0,
		mousex = 0,
		mousey = 0,
		lastTool = nil,
		-- Element's.
		x = 0,
		y = 0,
		width = 0,
		height = 0,
	}, MapView)

	for i, size in MapEditor.brushSizes do
		local mod = f32(size % 1)
		self.brushPolygons[i] = Geometry.pixelCircle(size, function(index: number, x: number, y: number): boolean
			return Mathf.dst(x, y, f32(index - mod), f32(index - mod)) <= f32(size - 0.5)
		end)
	end

	Core.input:getInputProcessors():insert(0, GestureDetector.new(20, 0.5, 2, 0.15, self))

	self.listener = setmetatable({ view = self, firstTouch = Point2.new() }, InputListener)
	return self
end

function MapView.setBounds(self: MapView, x: number, y: number, width: number, height: number)
	self.x = f32(x)
	self.y = f32(y)
	self.width = f32(width)
	self.height = f32(height)
end

function MapView.requestScroll(self: MapView)
	if Core.scene ~= nil then
		Core.scene:setScrollFocus(self)
	end
end

function MapView.getTool(self: MapView): EditorTool.EditorTool
	return self.tool
end

function MapView.setTool(self: MapView, tool: EditorTool.EditorTool)
	self.tool = tool
end

function MapView.isGrid(self: MapView): boolean
	return self.grid
end

function MapView.setGrid(self: MapView, grid: boolean)
	self.grid = grid
end

function MapView.center(self: MapView)
	self.offsetx = 0
	self.offsety = 0
end

function MapView.act(self: MapView, _delta: number)
	local input, scene = Core.input, Core.scene

	if scene:getKeyboardFocus() == nil or not scene:hasField() and not input:keyDown(KeyCode.controlLeft) then
		local ax = input:axis(Binding.moveX)
		local ay = input:axis(Binding.moveY)
		self.offsetx = f32(self.offsetx - f32(f32(f32(ax * 15) * Time.delta) / self.zoomField))
		self.offsety = f32(self.offsety - f32(f32(f32(ay * 15) * Time.delta) / self.zoomField))
	end

	if input:keyTap(KeyCode.shiftLeft) or input:keyTap(KeyCode.altLeft) then
		self.lastTool = self.tool
		self.tool = EditorTool.pick
	end

	if (input:keyRelease(KeyCode.shiftLeft) or input:keyRelease(KeyCode.altLeft)) and self.lastTool ~= nil then
		self.tool = self.lastTool
		self.lastTool = nil
	end

	if scene:getScrollFocus() ~= self then
		return
	end

	if not Vars.ui.consolefrag:shown() then
		self.zoomField = f32(self.zoomField + f32(f32(input:axis(Binding.zoom) / 10) * self.zoomField))
	end
	self:clampZoom()
end

function MapView.clampZoom(self: MapView)
	self.zoomField = Mathf.clamp(self.zoomField, f32(0.2), 20)
end

-- The map's size on the screen: its width and height.
local function scaled(self: MapView): (number, number)
	local ratio = f32(1 / f32(Vars.editor:width() / Vars.editor:height()))
	local size = Num.min(self.width, self.height)
	local across = f32(size * self.zoomField)
	return across, f32(across * ratio)
end

-- The tile under a place in the view: where the brush's middle goes. The result is Tmp.p1.
function MapView.project(self: MapView, x: number, y: number): Point2.Point2
	local editor = Vars.editor
	local sclwidth, sclheight = scaled(self)
	x = f32(x)
	y = f32(y)
	x = f32(f32(x - f32(self.width / 2)) + f32(sclwidth / 2))
	x = f32(f32(f32(x - f32(self.offsetx * self.zoomField)) / sclwidth) * editor:width())
	y = f32(f32(y - f32(self.height / 2)) + f32(sclheight / 2))
	y = f32(f32(f32(y - f32(self.offsety * self.zoomField)) / sclheight) * editor:height())

	if editor.drawBlock.size % 2 == 0 and self.tool ~= EditorTool.eraser then
		return Tmp.p1:set(toInt(f32(x - 0.5)), toInt(f32(y - 0.5)))
	else
		return Tmp.p1:set(toInt(x), toInt(y))
	end
end

-- Where a tile's bottom left corner is in the view. The result is the view's vec.
function MapView.unproject(self: MapView, x: number, y: number): Vec2.Vec2
	local editor = Vars.editor
	local sclwidth, sclheight = scaled(self)
	local px = f32(f32(f32(x / editor:width()) * sclwidth) + f32(self.offsetx * self.zoomField))
	px = f32(f32(px - f32(sclwidth / 2)) + f32(self.width / 2))
	local py = f32(f32(f32(y / editor:height()) * sclheight) + f32(self.offsety * self.zoomField))
	py = f32(f32(py - f32(sclheight / 2)) + f32(self.height / 2))
	return self.vec:set(px, py)
end

function MapView.draw(self: MapView)
	local editor = Vars.editor
	-- can cause NaN
	if editor:width() == 0 or editor:height() == 0 then
		return
	end

	local x, y, width, height = self.x, self.y, self.width, self.height
	local sclwidth, sclheight = scaled(self)
	local centerx = f32(f32(x + f32(width / 2)) + f32(self.offsetx * self.zoomField))
	local centery = f32(f32(y + f32(height / 2)) + f32(self.offsety * self.zoomField))
	local image = self.image

	image:setImageSize(editor:width(), editor:height())

	-- ScissorStack.push rounds the area, and refuses one less than 1 across.
	if width < 0.5 or height < 0.5 then
		return
	end

	Draw.color(Pal.remove)
	Lines.stroke(2)
	Lines.rect(centerx - sclwidth / 2 - 1, centery - sclheight / 2 - 1, sclwidth + 2, sclheight + 2)
	editor.renderer:draw(
		f32(f32(centerx - f32(sclwidth / 2)) + Core.scene.marginLeft),
		f32(f32(centery - f32(sclheight / 2)) + Core.scene.marginBottom),
		sclwidth,
		sclheight
	)
	Draw.reset()

	if self.grid then
		Draw.color(Color.gray)
		image:setBounds(f32(centerx - f32(sclwidth / 2)), f32(centery - f32(sclheight / 2)), sclwidth, sclheight)
		image:draw()

		local left, right = centerx - sclwidth / 2, centerx + sclwidth / 2
		local bottom, top = centery - sclheight / 2, centery + sclheight / 2

		Lines.stroke(2)
		Draw.color(Pal.bulletYellowBack)
		Lines.line(left, centery - sclheight / 4, right, centery - sclheight / 4)
		Lines.line(centerx - sclwidth / 4, bottom, centerx - sclwidth / 4, top)
		Lines.line(left, centery + sclheight / 4, right, centery + sclheight / 4)
		Lines.line(centerx + sclwidth / 4, bottom, centerx + sclwidth / 4, top)

		Lines.stroke(3)
		Draw.color(Pal.accent)
		Lines.line(left, centery, right, centery)
		Lines.line(centerx, bottom, centerx, top)

		Draw.reset()
	end

	local index = 1
	for i, size in MapEditor.brushSizes do
		if editor.brushSize == size then
			index = i
			break
		end
	end
	local polygon = self.brushPolygons[index]

	local scaling = f32(f32(self.zoomField * Num.min(width, height)) / editor:width())
	local tool = self.tool

	Draw.color(Pal.accent)
	Lines.stroke(Scl.scl(2))

	if (not editor.drawBlock:isMultiblock() or tool == EditorTool.eraser) and tool ~= EditorTool.fill then
		if tool == EditorTool.line and self.drawing then
			local v1 = self:unproject(self.startx, self.starty):add(x, y)
			local sx, sy = v1.x, v1.y
			local v2 = self:unproject(self.lastx, self.lasty):add(x, y)

			Lines.poly(polygon, sx, sy, scaling)
			Lines.poly(polygon, v2.x, v2.y, scaling)
		end

		if (tool.edit or (tool == EditorTool.line and not self.drawing)) and (not Vars.mobile or self.drawing) then
			local p = self:project(self.mousex, self.mousey)
			local v = self:unproject(p.x, p.y):add(x, y)

			-- pencil square outline
			if tool == EditorTool.pencil and tool.mode == 1 then
				Lines.square(
					v.x + scaling / 2,
					v.y + scaling / 2,
					scaling * ((if editor.brushSize == 1.5 then 1 else editor.brushSize) + 0.5)
				)
			else
				Lines.poly(polygon, v.x, v.y, scaling)
			end
		end
	else
		if (tool.edit or tool == EditorTool.line) and (not Vars.mobile or self.drawing) then
			local p = self:project(self.mousex, self.mousey)
			local v = self:unproject(p.x, p.y):add(x, y)
			local offset = if editor.drawBlock.size % 2 == 0 then scaling / 2 else 0
			Lines.square(v.x + scaling / 2 + offset, v.y + scaling / 2 + offset, scaling * editor.drawBlock.size / 2)
		end
	end

	Draw.color(Pal.accent)
	Lines.stroke(Scl.scl(3))
	Lines.rect(x, y, width, height)
	Draw.reset()
end

function MapView.active(self: MapView): boolean
	local scene = Core.scene
	return scene ~= nil
		and scene:getKeyboardFocus() ~= nil
		and scene:getKeyboardFocus():isDescendantOf(Vars.ui.editor)
		and Vars.ui.editor:isShown()
		and self.tool == EditorTool.zoom
		and scene:getHoverElement() == self
end

function MapView.pan(self: MapView, _x: number, _y: number, deltaX: number, deltaY: number): boolean
	if not self:active() then
		return false
	end
	self.offsetx = f32(self.offsetx + f32(f32(deltaX) / self.zoomField))
	self.offsety = f32(self.offsety + f32(f32(deltaY) / self.zoomField))
	return false
end

function MapView.zoom(self: MapView, initialDistance: number, distance: number): boolean
	if not self:active() then
		return false
	end
	local nzoom = f32(f32(distance) - f32(initialDistance))
	self.zoomField = f32(self.zoomField + f32(f32(f32(nzoom / 10000) / Scl.scl(1)) * self.zoomField))
	self:clampZoom()
	return false
end

function MapView.pinch(_self: MapView, _initial1: any, _initial2: any, _pointer1: any, _pointer2: any): boolean
	return false
end

function MapView.pinchStop(_self: MapView) end

return MapView
