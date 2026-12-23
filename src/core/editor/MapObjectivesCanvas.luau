--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/editor/MapObjectivesCanvas.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the inner classes are told what they are inside of.

-- The board a map's objectives are laid out on: a tile for each, which can be moved, and lines from each to what waits
-- for it.
--
-- The translation:
-- - The field query is queryField, as a method has its name.
-- - The inner classes are fields: MapObjectivesCanvas.ObjectiveTilemap, .ObjectiveTile, .Mover and .Connector. Each is
--   made with what Java's is inside of: ObjectiveTilemap.new(canvas), ObjectiveTile.new(tilemap, obj, x, y), and
--   Mover.new(tile) and Connector.new(tile, findParent).
-- - bounds, objWidth and objHeight are the class's.
-- - MapObjectivesDialog, which has a canvas, is required on first use.
local Align = require("../arc/util/Align")
local BaseDialog: any = require("../ui/dialogs/BaseDialog")
local Button: any = require("../arc/scene/ui/Button")
local Class = require("../java/Class")
local Core = require("../arc/Core")
local Draw = require("../arc/graphics/g2d/Draw")
local Element: any = require("../arc/scene/Element")
local ElementGestureListener: any = require("../arc/scene/event/ElementGestureListener")
local Fill = require("../arc/graphics/g2d/Fill")
local Icon = require("../gen/Icon")
local InputListener: any = require("../arc/scene/event/InputListener")
local KeyCode = require("../arc/input/KeyCode")
local Lines = require("../arc/graphics/g2d/Lines")
local Mathf = require("../arc/math/Mathf")
local Num = require("../java/Num")
local Obj = require("../java/Obj")
local Pal = require("../graphics/Pal")
local Scl = require("../arc/scene/ui/layout/Scl")
local Seq = require("../arc/struct/Seq")
local Styles = require("../ui/Styles")
local Table: any = require("../arc/scene/ui/layout/Table")
local Tex = require("../gen/Tex")
local Time = require("../arc/util/Time")
local Tmp = require("../arc/util/Tmp")
local Touchable = require("../arc/scene/event/Touchable")
local Vars = require("../Vars")
local WidgetGroup: any = require("../arc/scene/ui/layout/WidgetGroup")

local f32 = Num.f32

local OBJ_WIDTH, OBJ_HEIGHT, BOUNDS = 5, 2, 100

local MapObjectivesCanvas: any = setmetatable({}, WidgetGroup)
MapObjectivesCanvas.__index = MapObjectivesCanvas
MapObjectivesCanvas.__newindex = Element.__newindex
MapObjectivesCanvas.objWidth = OBJ_WIDTH
MapObjectivesCanvas.objHeight = OBJ_HEIGHT
MapObjectivesCanvas.bounds = BOUNDS

export type MapObjectivesCanvas = any

local ObjectiveTilemap: any = setmetatable({}, WidgetGroup)
ObjectiveTilemap.__index = ObjectiveTilemap
ObjectiveTilemap.__newindex = Element.__newindex
MapObjectivesCanvas.ObjectiveTilemap = ObjectiveTilemap

local ObjectiveTile: any = setmetatable({}, Table)
ObjectiveTile.__index = ObjectiveTile
ObjectiveTile.__newindex = Element.__newindex
MapObjectivesCanvas.ObjectiveTile = ObjectiveTile

local Mover: any = setmetatable({}, InputListener)
Mover.__index = Mover
MapObjectivesCanvas.Mover = Mover

local Connector: any = setmetatable({}, Button)
Connector.__index = Connector
Connector.__newindex = Element.__newindex
MapObjectivesCanvas.Connector = Connector

-- The tile that a place in the tilemap's coordinates is the middle of the bottom half of.
local function tileX(unitSize: number, x: number): number
	return Mathf.round(f32(f32(x - f32(f32(OBJ_WIDTH * unitSize) / 2)) / unitSize))
end

local function tileY(unitSize: number, y: number): number
	return Mathf.floor(f32(f32(y - unitSize) / unitSize))
end

-- A product, and a sum, in floats.
local function times(a: number, b: number, c: number, d: number?): number
	local product = f32(f32(a * b) * c)
	return if d == nil then product else f32(product * d)
end

local function sum(a: number, b: number, c: number, d: number): number
	return f32(f32(f32(a + b) + c) + d)
end

-- MapObjectivesCanvas -----------------------------------------------------------------------------------------------

function MapObjectivesCanvas.construct(self: any)
	WidgetGroup.construct(self)
	self.unitSize = Scl.scl(48)
	self.objectives = Seq.new()
	-- Protected.
	self.queryField = nil
	-- Private.
	self.pressed = false
	self.visualPressed = 0
	self.queryX, self.queryY = -OBJ_WIDTH, -OBJ_HEIGHT

	self:setFillParent(true)
	local tilemap = ObjectiveTilemap.new(self)
	self.tilemap = tilemap
	self:addChild(tilemap)

	local cancel = InputListener.new()
	function cancel.touchDown(_: any, event: any, _x: number, _y: number, _pointer: number, button: any): boolean
		if self.queryField ~= nil and button == KeyCode.mouseRight then
			self:stopQuery()

			event:stop()
			return true
		else
			return false
		end
	end
	self:addCaptureListener(cancel)

	local gestures = ElementGestureListener.new()
	local pressPointer = -1

	function gestures.pan(_: any, _event: any, _x: number, _y: number, deltaX: number, deltaY: number)
		if tilemap.moving ~= nil or tilemap.connecting ~= nil then
			return
		end
		local edge = f32(BOUNDS * self.unitSize)
		tilemap.x = Mathf.clamp(f32(tilemap.x + deltaX), f32(-edge + self.width), edge)
		tilemap.y = Mathf.clamp(f32(tilemap.y + deltaY), f32(-edge + self.height), edge)
	end

	function gestures.tap(_: any, _event: any, x: number, y: number, _count: number, _button: any)
		if self.queryField == nil then
			return
		end

		local pos = self:localToDescendantCoordinates(tilemap, Tmp.v1:set(x, y))
		self.queryX = tileX(self.unitSize, pos.x)
		self.queryY = tileY(self.unitSize, pos.y)

		-- In mobile, placing the query is done in a separate button.
		if not Vars.mobile then
			self:placeQuery()
		end
	end

	function gestures.touchDown(_: any, _event: any, _x: number, _y: number, pointer: number, _button: any)
		if pressPointer ~= -1 then
			return
		end
		pressPointer = pointer
		self.pressed = true
		self.visualPressed = Time.millis() + 100
	end

	function gestures.touchUp(_: any, _event: any, _x: number, _y: number, pointer: number, _button: any)
		if pointer == pressPointer then
			pressPointer = -1
			self.pressed = false
		end
	end
	self:addCaptureListener(gestures)
end

function MapObjectivesCanvas.new(): MapObjectivesCanvas
	local self = setmetatable({}, MapObjectivesCanvas)
	MapObjectivesCanvas.construct(self)
	return self
end

function MapObjectivesCanvas.clearObjectives(self: MapObjectivesCanvas)
	self:stopQuery()
	self.tilemap:clearTiles()
	self.tilemap.x = 0
	self.tilemap.y = 0
end

-- Protected.
function MapObjectivesCanvas.stopQuery(self: MapObjectivesCanvas)
	if self.queryField == nil then
		return
	end
	self.queryField = nil

	Core.graphics:restoreCursor()
end

function MapObjectivesCanvas.query(self: MapObjectivesCanvas, obj: any)
	self:stopQuery()
	self.queryField = obj
end

function MapObjectivesCanvas.placeQuery(self: MapObjectivesCanvas)
	if self:isQuerying() and self.tilemap:createTileAt(self.queryX, self.queryY, self.queryField) then
		self.objectives:add(self.queryField)
		self:stopQuery()
	end
end

function MapObjectivesCanvas.isQuerying(self: MapObjectivesCanvas): boolean
	return self.queryField ~= nil
end

function MapObjectivesCanvas.isVisualPressed(self: MapObjectivesCanvas): boolean
	return self.pressed or self.visualPressed > Time.millis()
end

-- ObjectiveTilemap --------------------------------------------------------------------------------------------------

function ObjectiveTilemap.construct(self: any, canvas: any)
	rawset(self, "canvas", canvas)
	WidgetGroup.construct(self)
	-- Protected. The connector button that is being pressed.
	self.connecting = nil
	-- Protected. The current tile that is being moved.
	self.moving = nil

	self:setTransform(false)
	self:setSize(self:getPrefWidth(), self:getPrefHeight())
	self:touchable(function()
		return if canvas:isQuerying() then Touchable.disabled else Touchable.childrenOnly
	end)
end

function ObjectiveTilemap.new(canvas: any): any
	local self = setmetatable({}, ObjectiveTilemap)
	ObjectiveTilemap.construct(self, canvas)
	return self
end

-- The middle of an element of a tile's, in the tilemap's parent's coordinates.
local function middle(self: any, e: any, out: any): any
	return e:localToAscendantCoordinates(self, out:set(f32(e:getWidth() / 2), f32(e:getHeight() / 2)))
		:add(self.x, self.y)
end

function ObjectiveTilemap.draw(self: any)
	self:validate()
	local canvas = self.canvas
	local unitSize: number = canvas.unitSize
	local x, y, width, height = self.x, self.y, self.width, self.height
	local minX = math.max(Mathf.floor(f32(f32(f32(x - width) - 1) / unitSize)), -BOUNDS)
	local minY = math.max(Mathf.floor(f32(f32(f32(y - height) - 1) / unitSize)), -BOUNDS)
	local maxX = math.min(Mathf.ceil(f32(f32(f32(x + width) + 1) / unitSize)), BOUNDS)
	local maxY = math.min(Mathf.ceil(f32(f32(f32(y + height) + 1) / unitSize)), BOUNDS)
	local progX, progY = math.fmod(x, unitSize), math.fmod(y, unitSize)

	Lines.stroke(3)
	Draw.color(Pal.darkestGray, self.parentAlpha)

	for i = minX, maxX do
		local at = f32(progX + f32(i * unitSize))
		Lines.line(at, f32(minY * unitSize), at, f32(maxY * unitSize))
	end
	for i = minY, maxY do
		local at = f32(progY + f32(i * unitSize))
		Lines.line(f32(minX * unitSize), at, f32(maxX * unitSize), at)
	end

	if canvas:isQuerying() then
		local tx, ty
		if Vars.mobile then
			tx = canvas.queryX
			ty = canvas.queryY
		else
			local pos = self:screenToLocalCoordinates(Core.input:mouse())
			tx = tileX(unitSize, pos.x)
			ty = tileY(unitSize, pos.y)
		end

		Lines.stroke(4)
		Draw.color(
			if canvas:isVisualPressed()
				then Pal.metalGrayDark
				elseif self:validPlace(tx, ty, nil) then Pal.accent
				else Pal.remove,
			self.parentAlpha
		)

		Lines.rect(
			f32(x + f32(tx * unitSize)),
			f32(y + f32(ty * unitSize)),
			f32(OBJ_WIDTH * unitSize),
			f32(OBJ_HEIGHT * unitSize)
		)
	end

	local moving = self.moving
	if moving ~= nil then
		local tx = Mathf.round(f32(moving.x / unitSize))
		local ty = Mathf.round(f32(moving.y / unitSize))

		Draw.color(if self:validPlace(tx, ty, moving) then Pal.accent else Pal.remove, f32(0.5 * self.parentAlpha))

		Fill.crect(
			f32(x + f32(tx * unitSize)),
			f32(y + f32(ty * unitSize)),
			f32(OBJ_WIDTH * unitSize),
			f32(OBJ_HEIGHT * unitSize)
		)
	end

	Draw.reset()
	WidgetGroup.draw(self)

	Draw.reset()
	local tiles = self:getChildren()

	local connecting = self.connecting
	local conTarget: any = nil
	if connecting ~= nil then
		local pos = connecting:localToAscendantCoordinates(self, Tmp.v1:set(connecting.pointX, connecting.pointY))
		local con = self:hit(pos.x, pos.y, true)
		if Obj.instanceOf(con, Connector) and connecting:canConnectTo(con) then
			conTarget = con
		end
	end

	local removing = false
	for _, tile in tiles do
		for _, parent in tile.obj.parents do
			local parentTile = tiles:find(function(t): boolean
				return t.obj == parent
			end)

			if parentTile == nil then
				continue
			end

			local conFrom = parentTile.conChildren
			local conTo = tile.conParent

			if
				conTarget ~= nil
				and (
					(connecting.findParent and connecting == conTo and conTarget == conFrom)
					or (not connecting.findParent and connecting == conFrom and conTarget == conTo)
				)
			then
				removing = true
				continue
			end

			local from = middle(self, conFrom, Tmp.v1)
			local to = middle(self, conTo, Tmp.v2)

			self:drawCurve(false, from.x, from.y, to.x, to.y)
		end
	end

	if connecting ~= nil then
		local mouse = if conTarget == nil
			then connecting
				:localToAscendantCoordinates(self, Tmp.v1:set(connecting.pointX, connecting.pointY))
				:add(self.x, self.y)
			else middle(self, conTarget, Tmp.v1)
		local anchor = middle(self, connecting, Tmp.v2)

		local from = if connecting.findParent then mouse else anchor
		local to = if connecting.findParent then anchor else mouse

		self:drawCurve(removing, from.x, from.y, to.x, to.y)
	end

	Draw.reset()
end

-- Protected.
function ObjectiveTilemap.drawCurve(self: any, remove: boolean, x1: number, y1: number, x2: number, y2: number)
	Lines.stroke(4)
	Draw.color(if remove then Pal.remove else Pal.accent, self.parentAlpha)

	Fill.square(x1, y1, 8, 45)
	Fill.square(x2, y2, 8, 45)

	local dist = f32(math.abs(f32(x1 - x2)) / 2)
	local cx1 = f32(x1 + dist)
	local cx2 = f32(x2 - dist)

	if Mathf.equal(y1, y2, f32(0.1)) then
		Lines.line(x1, y1, x2, y2)
	else
		Lines.curve(x1, y1, cx1, y1, cx2, y2, x2, y2, math.max(4, Num.toInt(f32(Mathf.dst(x1, y1, x2, y2) / 4))))
	end

	local progress = f32(math.fmod(Time.time, 60 * 4) / (60 * 4))

	local t2 = f32(progress * progress)
	local t3 = f32(progress * t2)
	local t1 = f32(1 - progress)
	local t13 = times(t1, t1, t1)
	local near = times(3, progress, t1, t1)
	local far = times(3, t2, t1)
	local kx1 = sum(f32(t13 * x1), f32(near * cx1), f32(far * cx2), f32(t3 * x2))
	local ky1 = sum(f32(t13 * y1), f32(near * y1), f32(far * y2), f32(t3 * y2))

	Fill.circle(kx1, ky1, 6)

	Draw.reset()
end

-- ignore: a tile that may be in the way, or nil.
function ObjectiveTilemap.validPlace(self: any, x: number, y: number, ignore: any): boolean
	Tmp.r1:set(x, y, OBJ_WIDTH, OBJ_HEIGHT):grow(f32(-0.001))

	if not Tmp.r2:setCentered(0, 0, BOUNDS * 2, BOUNDS * 2):contains(Tmp.r1) then
		return false
	end

	for _, other in self.children do
		if
			Obj.instanceOf(other, ObjectiveTile)
			and other ~= ignore
			and Tmp.r2:set(other.obj.editorX, other.obj.editorY, OBJ_WIDTH, OBJ_HEIGHT):overlaps(Tmp.r1)
		then
			return false
		end
	end

	return true
end

-- createTile(obj): where the objective says it is.
function ObjectiveTilemap.createTile(self: any, obj: any): boolean
	return self:createTileAt(obj.editorX, obj.editorY, obj)
end

-- createTile(x, y, obj, force). force: false, if none is given.
function ObjectiveTilemap.createTileAt(self: any, x: number, y: number, obj: any, force: boolean?): boolean
	if not force and not self:validPlace(x, y, nil) then
		return false
	end

	local tile = ObjectiveTile.new(self, obj, x, y)
	tile:pack()

	self:addChild(tile)

	return true
end

function ObjectiveTilemap.moveTile(self: any, tile: any, newX: number, newY: number): boolean
	if not self:validPlace(newX, newY, tile) then
		return false
	end

	tile:pos(newX, newY)

	return true
end

function ObjectiveTilemap.removeTile(self: any, tile: any)
	if not tile:isDescendantOf(self) then
		return
	end
	tile:remove()
end

function ObjectiveTilemap.clearTiles(self: any)
	self:clearChildren()
end

function ObjectiveTilemap.getPrefWidth(self: any): number
	return f32(BOUNDS * self.canvas.unitSize)
end

function ObjectiveTilemap.getPrefHeight(self: any): number
	return f32(BOUNDS * self.canvas.unitSize)
end

-- ObjectiveTile -----------------------------------------------------------------------------------------------------

function ObjectiveTile.construct(self: any, tilemap: any, obj: any, x: number, y: number)
	rawset(self, "tilemap", tilemap)
	Table.construct(self)
	self.obj = obj
	self:setTransform(false)
	self:setClip(false)

	-- What a cell's size is multiplied by.
	local one = Scl.scl(1)
	local unitSize: number = tilemap.canvas.unitSize

	self.conParent = Connector.new(self, true)
	self:add(self.conParent):size(f32(unitSize / one), f32(f32(unitSize * 2) / one))
	self.mover = Mover.new(self)
	self:table(Tex.whiteui, function(t)
		local pad = f32(f32(f32(f32(unitSize / one) - 32) / 2) - 4)
		t:margin(pad)
		t:touchable(function()
			return Touchable.enabled
		end)
		t:setColor(Pal.gray)

		t:labelWrapString(obj:typeName()):style(Styles.outlineLabel):left():grow():get():setAlignment(Align.left)

		t:row()

		t:tableCons(function(b)
			b:left():defaults():size(40)

			b:button(Icon.pencilSmall, function()
				local MapObjectivesDialog = (require :: any)("./MapObjectivesDialog")
				local dialog = BaseDialog.new("@editor.objectives")
				dialog.cont
					:paneCons(Styles.noBarPane, function(list)
						list:top()
							:tableCons(function(e)
								e:margin(0)
								local class = Class.of(obj)
								MapObjectivesDialog.getInterpreter(class)(
									e,
									obj:typeName(),
									MapObjectivesDialog.TypeInfo.new(class),
									nil,
									nil,
									nil,
									function()
										return obj
									end,
									function() end
								)
							end)
							:width(
								math.min(
									f32(f32(f32(Core.graphics:getWidth() * f32(0.95)) / Scl.scl(1)) - Scl.scl(20)),
									700
								)
							)
							:fillY()
					end)
					:grow()

				dialog:addCloseButton()
				dialog:show()
			end)
			b:button(Icon.trashSmall, function()
				tilemap:removeTile(self)
			end)
		end)
			:left()
			:grow()
	end)
		:growX()
		:height(f32(f32(unitSize / one) * 2))
		:get()
		:addCaptureListener(self.mover)
	self.conChildren = Connector.new(self, false)
	self:add(self.conChildren):size(f32(unitSize / one), f32(f32(unitSize / one) * 2))

	self:setSize(self:getPrefWidth(), self:getPrefHeight())
	self:pos(x, y)
end

function ObjectiveTile.new(tilemap: any, obj: any, x: number, y: number): any
	local self = setmetatable({}, ObjectiveTile)
	ObjectiveTile.construct(self, tilemap, obj, x, y)
	return self
end

function ObjectiveTile.pos(self: any, x: number, y: number)
	local unitSize = self.tilemap.canvas.unitSize
	self.obj.editorX = x
	self.obj.editorY = y
	self.x = f32(x * unitSize)
	self.y = f32(y * unitSize)
end

function ObjectiveTile.getPrefWidth(self: any): number
	return f32(OBJ_WIDTH * self.tilemap.canvas.unitSize)
end

function ObjectiveTile.getPrefHeight(self: any): number
	return f32(OBJ_HEIGHT * self.tilemap.canvas.unitSize)
end

function ObjectiveTile.remove(self: any): boolean
	if Table.remove(self) then
		local obj = self.obj
		obj.parents:clear()

		local objectives = self.tilemap.canvas.objectives
		local i = 0
		while i < objectives.size do
			local next = objectives:get(i)
			if next == obj then
				objectives:removeInt(i)
			else
				next.parents:remove(obj)
				i += 1
			end
		end

		return true
	else
		return false
	end
end

-- Mover -------------------------------------------------------------------------------------------------------------

function Mover.new(tile: any): any
	local self = setmetatable({}, Mover) :: any
	self.tile = tile
	self.prevX, self.prevY = 0, 0
	self.lastX, self.lastY = 0, 0
	return self
end

function Mover.touchDown(self: any, event: any, x: number, y: number, _pointer: number, _button: any): boolean
	local tilemap = self.tile.tilemap
	if tilemap.moving ~= nil then
		return false
	end
	local moving = self.tile
	tilemap.moving = moving
	moving:toFront()

	self.prevX = moving.obj.editorX
	self.prevY = moving.obj.editorY

	-- Convert to world pos first because the button gets dragged too.
	local pos = event.listenerActor:localToStageCoordinates(Tmp.v1:set(x, y))
	self.lastX = pos.x
	self.lastY = pos.y
	return true
end

function Mover.touchDragged(self: any, event: any, x: number, y: number, _pointer: number)
	local pos = event.listenerActor:localToStageCoordinates(Tmp.v1:set(x, y))

	self.tile.tilemap.moving:moveBy(f32(pos.x - self.lastX), f32(pos.y - self.lastY))
	self.lastX = pos.x
	self.lastY = pos.y
end

function Mover.touchUp(self: any, _event: any, _x: number, _y: number, _pointer: number, _button: any)
	local tilemap = self.tile.tilemap
	local unitSize = tilemap.canvas.unitSize
	local moving = tilemap.moving
	if not tilemap:moveTile(moving, Mathf.round(f32(moving.x / unitSize)), Mathf.round(f32(moving.y / unitSize))) then
		moving:pos(self.prevX, self.prevY)
	end
	tilemap.moving = nil
end

-- Connector ---------------------------------------------------------------------------------------------------------

function Connector.construct(self: any, tile: any, findParent: boolean)
	rawset(self, "tileField", tile)
	local style = Button.ButtonStyle.new()
	style.down = if findParent then Tex.buttonSideLeftDown else Tex.buttonSideRightDown
	style.up = if findParent then Tex.buttonSideLeft else Tex.buttonSideRight
	style.over = if findParent then Tex.buttonSideLeftOver else Tex.buttonSideRightOver
	Button.construct(self, style)

	self.pointX, self.pointY = 0, 0
	self.findParent = findParent

	self:clearChildren()

	local tilemap = tile.tilemap
	local conPointer = -1
	local listener = InputListener.new()

	function listener.touchDown(_: any, _event: any, x: number, y: number, pointer: number, _button: any): boolean
		if conPointer ~= -1 then
			return false
		end
		conPointer = pointer

		if tilemap.connecting ~= nil then
			return false
		end
		tilemap.connecting = self

		self.pointX = x
		self.pointY = y
		return true
	end

	function listener.touchDragged(_: any, _event: any, x: number, y: number, pointer: number)
		if conPointer ~= pointer then
			return
		end
		self.pointX = x
		self.pointY = y
	end

	function listener.touchUp(_: any, _event: any, x: number, y: number, pointer: number, _button: any)
		if conPointer ~= pointer or tilemap.connecting ~= self then
			return
		end
		conPointer = -1

		local pos = self:localToAscendantCoordinates(tilemap, Tmp.v1:set(x, y))
		local con = tilemap:hit(pos.x, pos.y, true)
		if Obj.instanceOf(con, Connector) and con:canConnectTo(self) then
			local obj, other = tile.obj, con:tile().obj
			if findParent then
				if not obj.parents:remove(other) then
					obj.parents:add(other)
				end
			else
				if not other.parents:remove(obj) then
					other.parents:add(obj)
				end
			end
		end

		tilemap.connecting = nil
	end
	self:addCaptureListener(listener)
end

function Connector.new(tile: any, findParent: boolean): any
	local self = setmetatable({}, Connector)
	Connector.construct(self, tile, findParent)
	return self
end

function Connector.canConnectTo(self: any, other: any): boolean
	return self.findParent ~= other.findParent and self:tile() ~= other:tile()
end

function Connector.draw(self: any)
	Button.draw(self)
	local cx = f32(self.x + f32(self.width / 2))
	local cy = f32(self.y + f32(self.height / 2))

	-- these are all magic numbers tweaked until they looked good in-game, don't mind them.
	Lines.stroke(3, Pal.accent)
	if self.findParent then
		Lines.line(cx, f32(cy + 9), f32(cx + 9), cy)
		Lines.line(f32(cx + 9), cy, cx, f32(cy - 9))
	else
		Lines.square(cx, cy, 9, 45)
	end
end

function Connector.tile(self: any): any
	return self.tileField
end

function Connector.isPressed(self: any): boolean
	return Button.isPressed(self) or self.tileField.tilemap.connecting == self
end

function Connector.isOver(self: any): boolean
	local connecting = self.tileField.tilemap.connecting
	return Button.isOver(self) and (connecting == nil or connecting:canConnectTo(self))
end

local OUTER = "mindustry.editor.MapObjectivesCanvas"
Class.define(MapObjectivesCanvas, {
	name = OUTER,
	kind = "class",
	super = "arc.scene.ui.layout.WidgetGroup",
	opaque = true,
})
for name, of in
	{
		ObjectiveTilemap = { ObjectiveTilemap, "arc.scene.ui.layout.WidgetGroup" },
		["ObjectiveTilemap$ObjectiveTile"] = { ObjectiveTile, "arc.scene.ui.layout.Table" },
		["ObjectiveTilemap$ObjectiveTile$Mover"] = { Mover, "arc.scene.event.InputListener" },
		["ObjectiveTilemap$ObjectiveTile$Connector"] = { Connector, "arc.scene.ui.Button" },
	} :: { [string]: { any } }
do
	Class.define(of[1], { name = `{OUTER}${name}`, kind = "class", super = of[2], opaque = true })
	table.freeze(of[1])
end

return table.freeze(MapObjectivesCanvas) :: any
