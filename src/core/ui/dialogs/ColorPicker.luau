--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/ui/dialogs/ColorPicker.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: show(color, ...) is showColor.

-- Picks a color by its hue, saturation, value and alpha, or its hex.
--
-- Java's show(Color, Cons) and show(Color, boolean, Cons) are showColor(color, consumer) and showColor(color, alpha,
-- consumer).
local BaseDialog = require("./BaseDialog")
local Class = require("../../java/Class")
local Color = require("../../arc/graphics/Color")
local Element = require("../../arc/scene/Element")
local Fill = require("../../arc/graphics/g2d/Fill")
local Icon = require("../../gen/Icon")
local Image = require("../../arc/scene/ui/Image")
local Num = require("../../java/Num")
local Pixmaps = require("../../arc/graphics/Pixmaps")
local Slider = require("../../arc/scene/ui/Slider")
local Tex = require("../../gen/Tex")
local Texture = require("../../arc/graphics/Texture")
local TextureRegion = require("../../arc/graphics/g2d/TextureRegion")
local Tmp = require("../../arc/util/Tmp")

local f32 = Num.f32

local STEP = f32(0.0001)

local hueTex: any = nil

local ColorPicker: any = setmetatable({}, BaseDialog)
ColorPicker.__index = ColorPicker
ColorPicker.__newindex = (BaseDialog :: any).__newindex

export type ColorPicker = any

function ColorPicker.construct(self: any)
	BaseDialog.construct(self, "@pickcolor")
	self.cons = function(_c: any) end
	self.current = Color.new()
	self.h, self.s, self.v, self.a = 0, 0, 0, 0
	self.hexField = nil
	self.hSlider, self.sSlider, self.vSlider, self.aSlider = nil, nil, nil, nil
end

function ColorPicker.new(): ColorPicker
	local self = setmetatable({}, ColorPicker)
	ColorPicker.construct(self)
	return self
end

-- What is behind a slider: colors, given the element, gives the ones at its two ends.
local function gradient(colors: (any) -> (number, number)): any
	local bar: any = Element.new()
	function bar.draw(e: any)
		local first, second = colors(e)
		local x, y, right, top = e.x, e.y, f32(e.x + e.width), f32(e.y + e.height)
		Fill.quad(x, y, first, right, y, second, right, top, second, x, top, first)
	end
	return bar
end

local function slider(most: number, value: number, moved: (number) -> ()): any
	local made = Slider.new(0, most, STEP, false)
	made:setValue(value)
	made:moved(moved)
	return made
end

-- alpha: true, if it's left out.
function ColorPicker.showColor(self: ColorPicker, color: any, a: any, b: ((any) -> ())?)
	local alpha, consumer = true, a
	if b ~= nil then
		alpha, consumer = a, b
	end
	local current = self.current
	current:set(color)
	self.cons = consumer
	self:show()

	if hueTex == nil then
		hueTex = Pixmaps.hueTexture(128, 1)
		hueTex:setFilter(Texture.TextureFilter.linear)
	end

	local values = color:toHsv({ 0, 0, 0 })
	self.h = values[1]
	self.s = values[2]
	self.v = values[3]
	self.a = color.a

	self.cont:clear()
	self.cont
		:paneCons(function(t: any)
			t:table(Tex.pane, function(i: any)
				local shown = Image.new()
				shown:setColor(current)
				shown:update(function()
					shown:setColor(current)
				end)
				i:stack({ Image.new(Tex.alphaBg), shown }):size(200)
			end)
				:colspan(2)
				:padBottom(5)

			t:row()

			t:defaults():padBottom(6):width(370):height(44)

			self.hSlider = slider(360, self.h, function(value)
				self.h = value
				self:updateColor()
			end)
			t:stack({ Image.new(TextureRegion.new(hueTex)), self.hSlider }):row()

			self.sSlider = slider(1, self.s, function(value)
				self.s = value
				self:updateColor()
			end)
			t:stack({
				gradient(function(e)
					local first = Tmp.c1:set(current):saturation(0):aFloat(e.parentAlpha):toFloatBits()
					return first, Tmp.c1:set(current):saturation(1):aFloat(e.parentAlpha):toFloatBits()
				end),
				self.sSlider,
			}):row()

			self.vSlider = slider(1, self.v, function(value)
				self.v = value
				self:updateColor()
			end)
			t:stack({
				gradient(function(e)
					local first = Tmp.c1:set(current):value(0):aFloat(e.parentAlpha):toFloatBits()
					return first, Tmp.c1:fromHsv(self.h, self.s, 1):aFloat(e.parentAlpha):toFloatBits()
				end),
				self.vSlider,
			}):row()

			if alpha then
				self.aSlider = slider(1, self.a, function(value)
					self.a = value
					self:updateColor()
				end)
				t:stack({
					Image.new(Tex.alphaBgLine),
					gradient(function(e)
						local first = Tmp.c1:set(current):aFloat(0):toFloatBits()
						return first, Tmp.c1:set(current):aFloat(e.parentAlpha):toFloatBits()
					end),
					self.aSlider,
				}):row()
			end

			self.hexField = t:field(current:toString(), function(value: string)
				-- A text that isn't a color's leaves the color as it is.
				if not pcall(Color.valueOf, current, value) then
					return
				end
				current:toHsv(values)
				self.h = values[1]
				self.s = values[2]
				self.v = values[3]
				self.a = current.a

				self.hSlider:setValue(self.h)
				self.sSlider:setValue(self.s)
				self.vSlider:setValue(self.v)
				if self.aSlider ~= nil then
					self.aSlider:setValue(self.a)
				end

				self:updateColor(false)
			end)
				:size(130, 40)
				:valid(function(text: string): boolean
					-- garbage performance but who cares this runs only every key type anyway
					return (pcall(Color.valueOf, text))
				end)
				:get()
		end)
		:grow()

	self.buttons:clear()
	self:addCloseButton()
	self.buttons:button("@ok", Icon.ok, function()
		self.cons(current)
		self:hide()
	end)
end

-- updateField: true, if it's left out.
function ColorPicker.updateColor(self: ColorPicker, updateField: boolean?)
	local current = self.current
	current:fromHsv(self.h, self.s, self.v)
	current.a = self.a

	if self.hexField ~= nil and updateField ~= false then
		local val = current:toString()
		if current.a >= f32(0.9999) then
			val = string.sub(val, 1, 6)
		end
		self.hexField:setText(val)
	end
end

Class.define(ColorPicker, {
	name = "mindustry.ui.dialogs.ColorPicker",
	kind = "class",
	super = "mindustry.ui.dialogs.BaseDialog",
	opaque = true,
})

return table.freeze(ColorPicker) :: any
