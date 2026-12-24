--!strict
-- Rodustry: derived from Arc arc-core/src/arc/scene/ui/Label.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the constructors are one, and overloads are renamed, and one with a provider tells the panes.

-- A text label, with optional word wrapping.
--
-- The preferred size of the label is determined by the actual text bounds, unless word wrap is enabled.
-- @author Nathan Sweet
--
-- The translation:
-- - A text, a CharSequence, is a string, or an object with a toString (a StringBuilder), which is read when it's set. The
--   field text is a string, so getText gives one that doesn't change with the label.
-- - The field layout is layoutField, as layout() has its name.
-- - setText(Prov) is setTextProv, which keeps it in textProv, and setEllipsis(boolean) setEllipsisBool.
local Align = require("../../util/Align")
local Class = require("../../../java/Class")
local Color = require("../../graphics/Color")
local Core = require("../../Core")
local Draw = require("../../graphics/g2d/Draw")
local Element = require("../Element")
local GlyphLayout = require("../../graphics/g2d/GlyphLayout")
local JavaString = require("../../../java/JavaString")
local Num = require("../../../java/Num")
local Obj = require("../../../java/Obj")
local Style = require("../style/Style")
local Vec2 = require("../../math/geom/Vec2")

local band = bit32.band
local f32 = Num.f32

local tempColor = Color.new()
local prefSizeLayout = GlyphLayout.new()

local Label: any = setmetatable({}, Element)
Label.__index = Label
Label.__newindex = Element.__newindex

export type Label = any

local function raise(message: string): never
	error(`IllegalArgumentException: {message}`, 0)
end

-- The style for a label, see Label.
-- @author Nathan Sweet
--
-- fontColor and background may be nil.
local LabelStyle: any = setmetatable({}, Style)
LabelStyle.__index = LabelStyle
Label.LabelStyle = LabelStyle

-- new(), new(font, fontColor), and new(style), which copies it.
function LabelStyle.new(a: any, fontColor: any): any
	local self: any = setmetatable({}, LabelStyle)
	if a ~= nil and Obj.instanceOf(a, LabelStyle) then
		self.font = a.font
		if a.fontColor ~= nil then
			self.fontColor = Color.new(a.fontColor)
		end
		self.background = a.background
	else
		self.font = a
		self.fontColor = fontColor
	end
	return self
end
Class.define(LabelStyle, {
	name = "arc.scene.ui.Label$LabelStyle",
	kind = "class",
	super = "arc.scene.style.Style",
	make = "0",
	opaque = true,
})
table.freeze(LabelStyle)

-- (self, text), in the scene's style, and (self, text, style): text may be nil, or a function, which gives the text at every
-- update. Without a style, which a nil one is, the label only holds the text.
function Label.construct(self: any, text: any, ...: any)
	Element.construct(self)
	self.layoutField = GlyphLayout.new()
	self.prefSize = Vec2.new()
	self.text = ""
	self.style = nil
	self.cache = nil
	self.labelAlign = Align.left
	self.lineAlign = Align.left
	self.wrap, self.wrapFit = false, false
	self.lastPrefHeight = 0
	self.prefSizeInvalid = true
	self.fontScaleX, self.fontScaleY = 1, 1
	self.fontScaleChanged = false
	self.ellipsis = nil
	self.textProv = nil

	if type(text) == "function" then
		self:setStyle(LabelStyle.new(LabelStyle.new(Core.scene:getStyle(LabelStyle))))
		self:setText("")
		self:setTextProv(text)
		pcall(function()
			self:setText(text())
		end)
		return
	end

	local style = if select("#", ...) == 0 then Core.scene:getStyle(LabelStyle) else (...)
	if style == nil then
		self.text = if text == nil then "null" else Obj.toString(text)
		return
	end
	self:setStyle(LabelStyle.new(style))
	if text ~= nil then
		text = Obj.toString(text)
		self:setText(text)
		if text ~= "" then
			self:setSize(self:getPrefWidth(), self:getPrefHeight())
		end
	end
end

function Label.new(text: any, ...: any): Label
	local self = setmetatable({}, Label)
	Label.construct(self, text, ...)
	return self
end

-- Returns the label's style. Modifying the returned style may not have an effect until setStyle(LabelStyle) is called.
function Label.getStyle(self: Label): any
	return self.style
end

function Label.setStyle(self: Label, style: any)
	if style == nil then
		raise("style cannot be null.")
	elseif style.font == nil then
		raise("Missing LabelStyle font.")
	end
	self.style = style
	self.cache = style.font:newFontCache()
	self:invalidateHierarchy()
end

function Label.setTextProv(self: Label, sup: () -> any)
	self.textProv = sup
	self:update(function()
		-- The port's: a host may ask for the text more often than it acts what the label is in.
		local panes = Core.scene.panes
		if panes ~= nil then
			panes:reads(self)
		end
		self:setText(sup())
	end)
end

function Label.textEquals(self: Label, other: any): boolean
	return self.text == Obj.toString(other)
end

function Label.getText(self: Label): string
	return self.text
end

-- newText may be nil, "" will be used. If this text starts with '$' or '@', this label will look in Core.bundle for
-- matching text.
function Label.setText(self: Label, newText: any)
	local text: string = if newText == nil then "" else Obj.toString(newText)
	local bundle: any = Core.bundle
	if bundle ~= nil and string.find(text, "^[$@]") ~= nil then
		text = bundle:get(string.sub(text, 2), text)
	end
	if self.text == text then
		return
	end
	self.text = text
	self:invalidateHierarchy()
end

function Label.invalidate(self: Label)
	Element.invalidate(self)
	self.prefSizeInvalid = true
end

local function computePrefSize(self: any)
	self.prefSizeInvalid = false
	local font, text = self.cache:getFont(), self.text
	if self.wrap and self.ellipsis == nil then
		local width = self:getWidth()
		local background = self.style.background
		if background ~= nil then
			width = f32(width - f32(background:getLeftWidth() + background:getRightWidth()))
		end
		prefSizeLayout:setText(font, text, Color.white, width, Align.left, true)
	else
		local length = JavaString.length(text)
		prefSizeLayout:setText(font, text, 0, length, Color.white, self.width, self.lineAlign, self.wrap, self.ellipsis)
	end
	self.prefSize:set(prefSizeLayout.width, prefSizeLayout.height)
end

local function scaleAndComputePrefSize(self: any)
	if self.cache == nil then
		return
	end
	local font = self.cache:getFont()
	local oldScaleX, oldScaleY = font:getScaleX(), font:getScaleY()
	if self.fontScaleChanged then
		font:getData():setScale(self.fontScaleX, self.fontScaleY)
	end

	computePrefSize(self)

	if self.fontScaleChanged then
		font:getData():setScale(oldScaleX, oldScaleY)
	end
end

function Label.layout(self: Label)
	if self.cache == nil then
		return
	end
	local cache = self.cache
	local font = cache:getFont()
	local oldScaleX, oldScaleY = font:getScaleX(), font:getScaleY()
	if self.fontScaleChanged then
		font:getData():setScale(self.fontScaleX, self.fontScaleY)
	end

	local wrap = self.wrap and self.ellipsis == nil
	if wrap then
		local prefHeight = self:getPrefHeight()
		if prefHeight ~= self.lastPrefHeight then
			self.lastPrefHeight = prefHeight
			self:invalidateHierarchy()
		end
	end

	local width, height = self:getWidth(), self:getHeight()
	local background = self.style.background
	local x, y = 0, 0
	if background ~= nil then
		x = background:getLeftWidth()
		y = background:getBottomHeight()
		width = f32(width - f32(background:getLeftWidth() + background:getRightWidth()))
		height = f32(height - f32(background:getBottomHeight() + background:getTopHeight()))
	end

	local layout = self.layoutField
	local text, ellipsis, lineAlign, labelAlign = self.text, self.ellipsis, self.lineAlign, self.labelAlign
	local length = JavaString.length(text)
	local textWidth, textHeight
	if wrap or string.find(text, "\n", 1, true) ~= nil then
		-- If the text can span multiple lines, determine the text's actual size so it can be aligned within the label.
		layout:setText(font, text, 0, length, Color.white, width, lineAlign, wrap, ellipsis)
		textWidth = layout.width
		textHeight = layout.height

		if band(labelAlign, Align.left) == 0 then
			if band(labelAlign, Align.right) ~= 0 then
				x = f32(x + f32(width - textWidth))
			else
				x = f32(x + f32(f32(width - textWidth) / 2))
			end
		end
	else
		textWidth = width
		textHeight = font:getData().capHeight
	end

	local flipped = font:isFlipped()
	if band(labelAlign, Align.top) ~= 0 then
		y = f32(y + (if flipped then 0 else f32(height - textHeight)))
		y = f32(y + self.style.font:getDescent())
	elseif band(labelAlign, Align.bottom) ~= 0 then
		y = f32(y + (if flipped then f32(height - textHeight) else 0))
		y = f32(y - self.style.font:getDescent())
	else
		y = f32(y + f32(f32(height - textHeight) / 2))
	end
	if not flipped then
		y = f32(y + textHeight)
	end

	layout:setText(font, text, 0, length, Color.white, textWidth, lineAlign, wrap, ellipsis)
	cache:setText(layout, x, y)

	if self.fontScaleChanged then
		font:getData():setScale(oldScaleX, oldScaleY)
	end
end

function Label.draw(self: Label)
	self:validate()
	local color = tempColor:set(self.color)
	color.a = f32(color.a * self.parentAlpha)
	local style = self.style
	if style.background ~= nil then
		Draw.color(color.r, color.g, color.b, color.a)
		style.background:draw(self.x, self.y, self.width, self.height)
	end
	if style.fontColor ~= nil then
		color:mul(style.fontColor)
	end
	self.cache:tint(color)
	self.cache:setPosition(self.x, self.y)
	self.cache:draw()
end

function Label.getMinWidth(self: Label): number
	-- wrapped labels don't use their 'pref' width as their min width, as that would be the incorrect, unwrapped width
	return if self.wrap then 0 else Element.getMinWidth(self)
end

function Label.getPrefWidth(self: Label): number
	if self.style == nil or (self.wrap and self.wrapFit) then
		return 0
	end
	if self.prefSizeInvalid then
		scaleAndComputePrefSize(self)
	end
	local width = self.prefSize.x
	local background = self.style.background
	if background ~= nil then
		width = f32(width + f32(background:getLeftWidth() + background:getRightWidth()))
	end
	return width
end

function Label.getPrefHeight(self: Label): number
	if self.style == nil then
		return 0
	end
	if self.prefSizeInvalid then
		scaleAndComputePrefSize(self)
	end
	local font = self.style.font
	local descentScaleCorrection = 1
	if self.fontScaleChanged then
		descentScaleCorrection = f32(self.fontScaleY / font:getScaleY())
	end
	local height = f32(self.prefSize.y - f32(f32(font:getDescent() * descentScaleCorrection) * 2))
	local background = self.style.background
	if background ~= nil then
		height = f32(height + f32(background:getTopHeight() + background:getBottomHeight()))
	end
	return height
end

function Label.getGlyphLayout(self: Label): any
	return self.layoutField
end

-- wrap: If false, the text will only wrap where it contains newlines (\n). The preferred size of the label will be the text
-- bounds. If true, the text will word wrap using the width of the label. The preferred width of the label will be 0, it is
-- expected that something external will set the width of the label. Wrapping will not occur when ellipsis is enabled.
-- Default is false.
--
-- When wrap is enabled, the label's preferred height depends on the width of the label. In some cases the parent of the
-- label will need to layout twice: once to set the width of the label and a second time to adjust to the label's new
-- preferred height.
--
-- wrapFit: if true, labels will have a prefWidth of 0, and need to have an explicit wrap size set. if false, the default,
-- they will occupy all horizontal space unless an explicit size is set.
function Label.setWrap(self: Label, wrap: boolean, wrapFit: boolean?)
	self.wrap = wrap
	self.wrapFit = wrapFit == true
	self:invalidateHierarchy()
end

function Label.getLabelAlign(self: Label): number
	return self.labelAlign
end

function Label.getLineAlign(self: Label): number
	return self.lineAlign
end

-- labelAlign: Aligns all the text within the label (default left center). See Align.
-- lineAlign: Aligns each line of text horizontally (default left), as labelAlign does if left out.
function Label.setAlignment(self: Label, labelAlign: number, lineAlign: number?)
	local line = lineAlign or labelAlign
	self.labelAlign = labelAlign

	if band(line, Align.left) ~= 0 then
		self.lineAlign = Align.left
	elseif band(line, Align.right) ~= 0 then
		self.lineAlign = Align.right
	else
		self.lineAlign = Align.center
	end

	self:invalidate()
end

-- setFontScale(fontScale), and setFontScale(fontScaleX, fontScaleY).
function Label.setFontScale(self: Label, fontScaleX: number, fontScaleY: number?)
	self.fontScaleChanged = true
	self.fontScaleX = fontScaleX
	self.fontScaleY = fontScaleY or fontScaleX
	self:invalidateHierarchy()
end

function Label.getFontScaleX(self: Label): number
	return self.fontScaleX
end

function Label.setFontScaleX(self: Label, fontScaleX: number)
	self:setFontScale(fontScaleX, self.fontScaleY)
end

function Label.getFontScaleY(self: Label): number
	return self.fontScaleY
end

function Label.setFontScaleY(self: Label, fontScaleY: number)
	self:setFontScale(self.fontScaleX, fontScaleY)
end

-- When non-nil the text will be truncated "..." if it does not fit within the width of the label. Wrapping will not occur
-- when ellipsis is enabled. Default is nil.
function Label.setEllipsis(self: Label, ellipsis: string?)
	self.ellipsis = ellipsis
end

-- When true the text will be truncated "..." if it does not fit within the width of the label. Wrapping will not occur when
-- ellipsis is true. Default is false.
function Label.setEllipsisBool(self: Label, ellipsis: boolean)
	self.ellipsis = if ellipsis then "..." else nil
end

-- Allows subclasses to access the cache.
function Label.getFontCache(self: Label): any
	return self.cache
end

function Label.toString(self: Label): string
	return `{Element.toString(self)}: {self.text}`
end

return table.freeze(Label) :: any
