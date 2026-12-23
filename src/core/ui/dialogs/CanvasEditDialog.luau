--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/ui/dialogs/CanvasEditDialog.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the drawing area's draw(int, int) is put, and the field fill fillField.

-- Paints a canvas: a pixel at a time, a line or a fill, in the colors of its block's palette, or from an image. What is
-- drawn is sent as the canvas's configuration every two seconds, and once more as the dialog closes.
--
-- The drawing area is an Element with methods of its own, as Java's anonymous one is, and the field fill is fillField, as
-- Table has a method of its name.
local BaseDialog = require("./BaseDialog")
local Bresenham2 = require("../../arc/math/geom/Bresenham2")
local Class = require("../../java/Class")
local Color = require("../../arc/graphics/Color")
local Core = require("../../arc/Core") :: any
local Draw = require("../../arc/graphics/g2d/Draw")
local Element = require("../../arc/scene/Element")
local FileChooser = require("../FileChooser")
local Fill = require("../../arc/graphics/g2d/Fill")
local Geometry = require("../../arc/math/geom/Geometry")
local Icon = require("../../gen/Icon")
local InputListener = require("../../arc/scene/event/InputListener")
local IntSeq = require("../../arc/struct/IntSeq")
local KeyCode = require("../../arc/input/KeyCode")
local Lines = require("../../arc/graphics/g2d/Lines")
local Mathf = require("../../arc/math/Mathf")
local Num = require("../../java/Num")
local Pal = require("../../graphics/Pal")
local Pixmap = require("../../arc/graphics/Pixmap")
local Pixmaps = require("../../arc/graphics/Pixmaps")
local Point2 = require("../../arc/math/geom/Point2")
local Scl = require("../../arc/scene/ui/layout/Scl")
local Styles = require("../Styles")
local Tex = require("../../gen/Tex") :: any
local Texture = require("../../arc/graphics/Texture")
local Throwable = require("../../java/Throwable")
local Time = require("../../arc/util/Time")
local Tmp = require("../../arc/util/Tmp")
local Vars = require("../../Vars")

local f32, idiv, toInt = Num.f32, Num.idiv, Num.toInt

local refreshTime = 60 * 2

local CanvasEditDialog: any = setmetatable({}, BaseDialog)
CanvasEditDialog.__index = CanvasEditDialog
CanvasEditDialog.__newindex = (BaseDialog :: any).__newindex

export type CanvasEditDialog = any

-- The element that shows the canvas, size pixels a side, and is drawn on.
local function drawingArea(dialog: any, size: number): any
	local area: any = Element.new()
	local pix, texture = dialog.pix, dialog.texture
	local lastX, lastY = 0, 0
	local stack = IntSeq.new()

	local function convertX(ex: number): number
		return toInt(f32(ex / f32(area.width / size)))
	end

	local function convertY(ey: number): number
		return pix.height - 1 - toInt(f32(ey / f32(area.height / size)))
	end

	local function put(x: number, y: number)
		if pix:inInt(x, y) and pix:get(x, y) ~= dialog.curColor then
			pix:set(x, y, dialog.curColor)
			Pixmaps.drawPixel(texture, x, y, dialog.curColor)
			dialog.modified = true
		end
	end

	local listener: any = InputListener.new()

	function listener.touchDown(_self: any, _event: any, ex: number, ey: number, _pointer: number, button: any): boolean
		local cx, cy = convertX(ex), convertY(ey)

		if button == KeyCode.mouseLeft then
			if dialog.fillField then
				if not pix:inInt(cx, cy) then
					return false
				end
				stack:clear()
				local src = dialog.curColor
				local dst = pix:get(cx, cy)
				if src ~= dst then
					stack:add(Point2.pack(cx, cy))
					while not stack:isEmpty() do
						local current = stack:pop()
						local x, y = Point2.x(current), Point2.y(current)
						put(x, y)
						for i = 0, 3 do
							local nx, ny = x + Geometry.d4x(i), y + Geometry.d4y(i)
							if
								nx >= 0
								and ny >= 0
								and nx < pix.width
								and ny < pix.height
								and pix:getRaw(nx, ny) == dst
							then
								stack:add(Point2.pack(nx, ny))
							end
						end
					end
				end

				return false
			else
				put(cx, cy)
				lastX = cx
				lastY = cy
			end
		elseif button == KeyCode.mouseMiddle then
			dialog.curColor = pix:get(cx, cy)
			return false
		end
		return true
	end

	function listener.touchDragged(_self: any, _event: any, ex: number, ey: number, _pointer: number)
		if dialog.fillField then
			return
		end
		local cx, cy = convertX(ex), convertY(ey)
		Bresenham2.line(lastX, lastY, cx, cy, put)
		lastX = cx
		lastY = cy
	end

	area:addListener(listener)

	function area.draw(self: any)
		local x, y, width, height = self.x, self.y, self.width, self.height
		Tmp.tr1:set(texture)
		Draw.alpha(self.parentAlpha)
		Draw.rect(Tmp.tr1, f32(x + f32(width / 2)), f32(y + f32(height / 2)), width, height)

		--draw grid
		if dialog.grid then
			local xspace = f32(self:getWidth() / size)
			local yspace = f32(self:getHeight() / size)
			local s = 1

			local minspace = 10

			local jumpx = toInt(f32(Num.max(minspace, xspace) / xspace))
			local jumpy = toInt(f32(Num.max(minspace, yspace) / yspace))

			for i = 0, size, jumpx do
				Fill.crect(
					toInt(f32(f32(x + f32(xspace * i)) - s)),
					f32(y - s),
					2,
					f32(self:getHeight() + (if i == size then 1 else 0))
				)
			end

			for i = 0, size, jumpy do
				Fill.crect(f32(x - s), toInt(f32(f32(y + f32(i * yspace)) - s)), self:getWidth(), 2)
			end
		end

		if not Vars.mobile then
			local s = self:screenToLocalCoordinates(Core.input:mouse())
			if s.x >= 0 and s.y >= 0 and s.x < width and s.y < height then
				local w, h = f32(width / size), f32(height / size)
				local sx, sy = Mathf.round(s.x, w), Mathf.round(s.y, h)

				Lines.stroke(Scl.scl(6))
				Draw.color(Pal.accent)
				Lines.rect(f32(sx + x), f32(sy + y), w, h, f32(Lines.getStroke() - 1))

				Draw.reset()
			end
		end
	end

	return area
end

function CanvasEditDialog.construct(self: any, canvas: any)
	BaseDialog.construct(self, "")
	self.fillField = false
	self.modified = false
	self.grid = true
	self.time = 0

	self.titleTable:remove()
	self.canvas = canvas
	local block = canvas.block
	self.block = block
	local size = block.canvasSize
	local pix = block:makePixmap(canvas.data, Pixmap.new(size, size))
	self.pix = pix
	self.texture = Texture.new(pix)
	self.curColor = block.palette[1]

	self:addCloseButton(160)

	self.buttons:button("@import", Icon.image, function()
		FileChooser.open({ "png", "jpeg" }):submit(function(file: any)
			self:importFrom(file)
		end)
	end)

	self.buttons:button("@export", Icon.export, function()
		FileChooser.export("canvas", "png", function(file: any)
			self:exportTo(file)
		end)
	end)

	self:hidden(function()
		self:save()

		self.texture:dispose()
		pix:dispose()
	end)

	self:resized(function()
		self:hide()
	end)

	--update at an interval so that people can see what is being drawn
	self:update(function()
		if not canvas:isValid() then
			self:hide()
		end

		self.time = f32(self.time + Time.delta)

		if self.time >= refreshTime then
			self:save()
			self.time = 0
		end
	end)

	self.cont
		:table(Tex.pane, function(body: any)
			body:add(drawingArea(self, size)):size(
				if Vars.mobile and not Core.graphics:isPortrait()
					then Num.min(290, f32(f32(Core.graphics:getHeight() / Scl.scl(1)) - f32(75 / Scl.scl(1))))
					else 480
			)
		end)
		:colspan(3)

	self.cont:row()

	self.cont:table(Tex.button, function(t: any)
		t:button(Icon.grid, Styles.clearNoneTogglei, function()
			self.grid = not self.grid
		end)
			:checked(self.grid)
			:size(44)
	end)

	self.cont:table(Tex.button, function(p: any)
		for i, color in block.palette do
			if (i - 1) % 8 == 0 then
				p:row()
			end

			local button = p:button(Tex.whiteui, Styles.squareTogglei, 30, function()
				self.curColor = color
			end)
				:size(44)
				:checkedBoolf(function(_b: any): boolean
					return self.curColor == color
				end)
				:get()
			button:getStyle().imageUpColor = Color.new(color)
		end
	end)

	self.cont:table(Tex.button, function(t: any)
		t:button(Icon.fill, Styles.clearNoneTogglei, function()
			self.fillField = not self.fillField
		end):size(44)
	end)

	self.buttons:defaults():size(150, 64)
end

function CanvasEditDialog.new(canvas: any): CanvasEditDialog
	local self = setmetatable({}, CanvasEditDialog)
	CanvasEditDialog.construct(self, canvas)
	return self
end

function CanvasEditDialog.exportTo(self: CanvasEditDialog, file: any)
	local ok, thrown = pcall(function()
		file:writePng(self.pix)
	end)
	if not ok then
		Vars.ui:showException(Throwable.of(thrown))
	end
end

function CanvasEditDialog.importFrom(self: CanvasEditDialog, file: any)
	local ok, thrown = pcall(function()
		local pix = self.pix
		local source: any = Pixmap.new(file)
		local size = pix.width
		if source.width > size or source.height > size then
			local ratio = f32(math.max(source.width, source.height) / size)
			local dest = Pixmap.new(size, size)
			local width, height = toInt(f32(source.width / ratio)), toInt(f32(source.height / ratio))
			dest:draw(
				source,
				0,
				0,
				source.width,
				source.height,
				idiv(size - width, 2),
				idiv(size - height, 2),
				width,
				height
			)
			source:dispose()
			source = dest
		elseif source.width < size or source.height < size then
			pix:fill(self.block.palette[1])
			local dest = Pixmap.new(size, size)
			dest:draw(source, idiv(size - source.width, 2), idiv(size - source.height, 2))
			source:dispose()
			source = dest
		end
		local sizeX, sizeY = math.min(source.width, pix.width), math.min(source.height, pix.height)
		for x = 0, sizeX - 1 do
			for y = 0, sizeY - 1 do
				local c = source:getRaw(x, y)
				pix:setRaw(x, y, self:findClosest(c))
			end
		end

		self.texture:draw(pix)
		self.modified = true
	end)
	if not ok then
		Vars.ui:showException("@editor.errorload", Throwable.of(thrown))
	end
end

-- The color of the palette that's nearest to one.
function CanvasEditDialog.findClosest(self: CanvasEditDialog, color: number): number
	local palette = self.block.palette
	--blend the new color over the bg color for more accurate selection
	if Color.ai(color) < 255 then
		color = Pixmap.blend(palette[1], color)
	end
	Tmp.c1:setInt(color)
	local nearestDst = 100
	local nearest = 1
	for i, other in palette do
		if other == color then
			return color
		end
		Tmp.c2:setInt(other)
		local dst = Tmp.c1:dst(Tmp.c2)
		if dst < nearestDst then
			nearest = i
			nearestDst = dst
		end
	end
	return palette[nearest]
end

function CanvasEditDialog.save(self: CanvasEditDialog)
	if self.modified and self.canvas:isValid() then
		self.canvas:configure(self.canvas:packPixmap(self.pix))
		self.modified = false
	end
end

Class.define(CanvasEditDialog, {
	name = "mindustry.ui.dialogs.CanvasEditDialog",
	kind = "class",
	super = "mindustry.ui.dialogs.BaseDialog",
	opaque = true,
})

return table.freeze(CanvasEditDialog) :: any
