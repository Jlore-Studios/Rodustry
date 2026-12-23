--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/ui/Minimap.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: translated to Luau.

-- The map in the corner of the screen. What it shows is Vars.renderer.minimap's, a MinimapRenderer.
local Class = require("../java/Class")
local ClickListener = require("../arc/scene/event/ClickListener") :: any
local Core = require("../arc/Core") :: any
local Draw = require("../arc/graphics/g2d/Draw") :: any
local Element = require("../arc/scene/Element") :: any
local InputListener = require("../arc/scene/event/InputListener") :: any
local KeyCode = require("../arc/input/KeyCode")
local Mathf = require("../arc/math/Mathf")
local Num = require("../java/Num")
local Scl = require("../arc/scene/ui/layout/Scl")
local Table = require("../arc/scene/ui/layout/Table") :: any
local Tex = require("../gen/Tex") :: any
local Tmp = require("../arc/util/Tmp")
local Touchable = require("../arc/scene/event/Touchable")
local Vars = require("../Vars") :: any

local f32 = Num.f32

local margin = 5

local Minimap: any = setmetatable({}, Table)
Minimap.__index = Minimap
Minimap.__newindex = Table.__newindex

export type Minimap = any

-- The map's picture.
local Picture: any = setmetatable({}, Element)
Picture.__index = Picture
Picture.__newindex = Element.__newindex

function Picture.new(): any
	local self: any = setmetatable({}, Picture)
	Element.construct(self)
	self:setSize(Scl.scl(140))

	local listener = ClickListener.new(KeyCode.mouseRight)
	function listener.clicked(_: any, _event: any, cx: number, cy: number)
		local region = Vars.renderer.minimap:getRegion()
		if region == nil then
			return
		end

		local world, tilesize = Vars.world, Vars.tilesize
		local sx, sy = f32(f32(cx - self.x) / self.width), f32(f32(cy - self.y) / self.height)
		local scaledX = f32(f32(Mathf.lerp(region.u, region.u2, sx) * world:width()) * tilesize)
		local scaledY = f32(f32(Mathf.lerp(f32(1 - region.v2), f32(1 - region.v), sy) * world:height()) * tilesize)

		Vars.control.input:panCamera(Tmp.v1:set(scaledX, scaledY))
	end
	self:addListener(listener)
	return self
end

function Picture.act(self: any, delta: number)
	self:setPosition(Scl.scl(margin), Scl.scl(margin))

	Element.act(self, delta)
end

function Picture.draw(self: any)
	local minimap = Vars.renderer.minimap
	if minimap:getRegion() == nil then
		return
	end
	if not self:clipBegin() then
		return
	end

	local x, y, width, height = self.x, self.y, self.width, self.height
	Draw.rect(minimap:getRegion(), f32(x + f32(width / 2)), f32(y + f32(height / 2)), width, height)

	if minimap:getTexture() ~= nil then
		Draw.alpha(self.parentAlpha)
		minimap:drawEntities(x, y, width, height, false)
	end

	self:clipEnd()
end

function Minimap.new(): Minimap
	local self: any = setmetatable({}, Minimap)
	Table.construct(self)
	self:background(Tex.pane)
	self.touchableField = Touchable.enabled

	self:add(Picture.new()):size(140)

	self:margin(margin)

	local wheel = InputListener.new()
	function wheel.scrolled(_: any, _event: any, _x: number, _y: number, _amountx: number, amounty: number): boolean
		Vars.renderer.minimap:zoomBy(amounty)
		return true
	end
	self:addListener(wheel)

	local listener = ClickListener.new()
	listener.tapSquareSize = Scl.scl(11)
	function listener.touchUp(l: any, event: any, x: number, y: number, pointer: number, button: any)
		if l:inTapSquare() then
			ClickListener.touchUp(l, event, x, y, pointer, button)
		else
			l.pressed = false
			l.pressedPointer = -1
			l.pressedButton = nil
			l.cancelled = false
		end
	end
	function listener.touchDragged(l: any, event: any, x: number, y: number, pointer: number)
		if not l:inTapSquare(x, y) then
			l:invalidateTapSquare()
		end
		ClickListener.touchDragged(l, event, x, y, pointer)

		if Vars.mobile then
			local max = f32(f32(math.min(Vars.world:width(), Vars.world:height()) / 16) / 2)
			Vars.renderer.minimap:setZoom(f32(1 + f32(f32(y / self.height) * f32(max - 1))))
		end
	end
	function listener.clicked(_: any, _event: any, _x: number, _y: number)
		Vars.ui.minimapfrag:toggle()
	end
	self:addListener(listener)

	self:update(function()
		local e = Core.scene:getHoverElement()
		if e ~= nil and e:isDescendantOf(self) then
			self:requestScroll()
		elseif self:hasScroll() then
			Core.scene:setScrollFocus(nil)
		end
	end)
	return self
end

Class.define(Minimap, {
	name = "mindustry.ui.Minimap",
	kind = "class",
	super = "arc.scene.ui.layout.Table",
	make = "0",
	opaque = true,
})

return Minimap
