--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/ui/fragments/MinimapFragment.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the field shown is shownField.

-- The whole map, over the screen: dragged, zoomed, and pinged. Vars.renderer.minimap draws what is on it.
local Binding = require("../../input/Binding")
local Call = require("../../gen/Call") :: any
local Color = require("../../arc/graphics/Color")
local Core = require("../../arc/Core") :: any
local Draw = require("../../arc/graphics/g2d/Draw")
local ElementGestureListener = require("../../arc/scene/event/ElementGestureListener") :: any
local Fill = require("../../arc/graphics/g2d/Fill")
local Icon = require("../../gen/Icon") :: any
local InputListener = require("../../arc/scene/event/InputListener") :: any
local KeyCode = require("../../arc/input/KeyCode")
local Mathf = require("../../arc/math/Mathf")
local Num = require("../../java/Num")
local Obj = require("../../java/Obj")
local Scl = require("../../arc/scene/ui/layout/Scl")
local Styles = require("../Styles") :: any
local TextField = require("../../arc/scene/ui/TextField")
local Tmp = require("../../arc/util/Tmp")
local Touchable = require("../../arc/scene/event/Touchable")
local UI = require("../../core/UI")
local Vars = require("../../Vars") :: any

local f32 = Num.f32

local MinimapFragment = {}
MinimapFragment.__index = MinimapFragment

export type MinimapFragment = any

function MinimapFragment.new(): MinimapFragment
	local self: any = setmetatable({}, MinimapFragment)
	self.shownField = false
	self.panx, self.pany, self.zoom, self.lastZoom = 0, 0, 1, -1
	self.baseSize = Scl.scl(5)
	self.elem = nil
	return self
end

local function ratioOf(texture: any): number
	return f32(texture.height / texture.width)
end

-- How wide the map is on the screen.
local function sizeOf(self: MinimapFragment): number
	return f32(f32(self.baseSize * self.zoom) * Vars.world:width())
end

function MinimapFragment.getRectBounds(self: MinimapFragment): any
	local w = Core.graphics:getWidth()
	local h = Core.graphics:getHeight()
	local texture = Vars.renderer.minimap:getTexture()
	local ratio = if texture == nil then 1 else ratioOf(texture)
	local size = sizeOf(self)

	return Tmp.r1:set(
		f32(f32(w / 2 + f32(self.panx * self.zoom)) - f32(size / 2)),
		f32(f32(h / 2 + f32(self.pany * self.zoom)) - f32(f32(size / 2) * ratio)),
		size,
		f32(size * ratio)
	)
end

function MinimapFragment.build(self: MinimapFragment, parent: any)
	local elem = parent:fillDrawRect(function()
		local w = Core.graphics:getWidth()
		local h = Core.graphics:getHeight()
		local size = sizeOf(self)

		Draw.color(Color.black)
		Fill.crect(0, 0, w, h)

		local minimap = Vars.renderer.minimap
		if minimap:getTexture() ~= nil then
			Draw.color()
			local ratio = ratioOf(minimap:getTexture())
			local reg = Draw.wrap(minimap:getTexture())
			Draw.rect(
				reg,
				f32(w / 2 + f32(self.panx * self.zoom)),
				f32(h / 2 + f32(self.pany * self.zoom)),
				size,
				f32(size * ratio)
			)

			local bounds = self:getRectBounds()
			minimap:drawEntities(bounds.x, bounds.y, bounds.width, bounds.height, true)
		end

		Draw.reset()
	end)
	self.elem = elem

	elem:visible(function(): boolean
		return self.shownField
	end)
	elem:update(function()
		if not Vars.ui.chatfrag:shown() and not Obj.instanceOf(Core.scene:getKeyboardFocus(), TextField) then
			elem:requestKeyboard()
			elem:requestScroll()
		end
		elem:setFillParent(true)
		elem:setBounds(0, 0, Core.graphics:getWidth(), Core.graphics:getHeight())

		if Core.input:keyTap(Binding.menu) then
			self.shownField = false
		end
	end)
	elem.touchableField = Touchable.enabled

	local gestures = ElementGestureListener.new()

	function gestures.zoom(_listener: any, _event: any, initialDistance: number, distance: number)
		if self.lastZoom < 0 then
			self.lastZoom = self.zoom
		end

		self.zoom = Mathf.clamp(f32(f32(distance / initialDistance) * self.lastZoom), 0.25, 10)
	end

	function gestures.pan(_listener: any, event: any, x: number, y: number, deltaX: number, deltaY: number)
		if event.keyCode ~= KeyCode.mouseRight then
			self.panx = f32(self.panx + f32(deltaX / self.zoom))
			self.pany = f32(self.pany + f32(deltaY / self.zoom))
		else
			self:panTo(x, y)
		end
	end

	function gestures.touchDown(_listener: any, _event: any, x: number, y: number, _pointer: number, button: any)
		if button == KeyCode.mouseRight then
			self:panTo(x, y)
		end
	end

	function gestures.tap(_listener: any, _event: any, x: number, y: number, count: number, _button: any)
		if Vars.mobile and count == 2 then
			local pos = self:convert(x, y)
			Call.pingLocation(Vars.player, pos.x, pos.y, nil)
		end
	end

	function gestures.touchUp()
		self.lastZoom = self.zoom
	end

	elem:addListener(gestures)

	local inputs = InputListener.new()

	function inputs.scrolled(
		_listener: any,
		_event: any,
		_x: number,
		_y: number,
		_amountX: number,
		amountY: number
	): boolean
		self.zoom = Mathf.clamp(f32(self.zoom - f32(f32(amountY / 10) * self.zoom)), 0.25, 10)
		return true
	end

	function inputs.keyDown(listener: any, event: any, keycode: any): boolean
		if keycode == Binding.ping.value.key then
			local pos = self:convert(event.stageX, event.stageY):cpy()
			if Core.input:ctrl() then
				Vars.ui:showTextInput("", "@ping.text", Vars.maxPingTextLength, "", function(result: string)
					Call.pingLocation(Vars.player, pos.x, pos.y, UI.formatIcons(result))
				end)
			else
				Call.pingLocation(Vars.player, pos.x, pos.y, nil)
			end
		end
		return InputListener.keyDown(listener, event, keycode)
	end

	elem:addListener(inputs)

	parent:fill(function(t: any)
		t:setFillParent(true)
		t:visible(function(): boolean
			return self.shownField
		end)
		t:update(function()
			t:setBounds(0, 0, Core.graphics:getWidth(), Core.graphics:getHeight())
		end)

		t:add("@minimap"):style(Styles.outlineLabel):pad(10)
		t:row()
		t:add():growY()
		t:row()
		t:button("@back", Icon.leftOpen, function()
			self.shownField = false
		end)
			:size(220, 60)
			:pad(10)
	end)
end

function MinimapFragment.panTo(self: MinimapFragment, relativeX: number, relativeY: number)
	local world, half = Vars.world, Vars.tilesize / 2
	Vars.control.input:panCamera(
		self:convert(relativeX, relativeY):clamp(-half, -half, world:unitWidth() + half, world:unitHeight() + half)
	)
end

function MinimapFragment.convert(self: MinimapFragment, relativeX: number, relativeY: number): any
	local r = self:getRectBounds()
	local scene, world, half = Core.scene, Vars.world, Vars.tilesize / 2
	return Tmp.v1
		:set(relativeX, relativeY)
		:sub(f32(r.x - scene.marginLeft), f32(r.y - scene.marginBottom))
		:scl(f32(1 / r.width), f32(1 / r.height))
		:scl(world:unitWidth(), world:unitHeight())
		:sub(half, half)
end

function MinimapFragment.shown(self: MinimapFragment): boolean
	return self.shownField
end

function MinimapFragment.hide(self: MinimapFragment)
	self.shownField = false
end

function MinimapFragment.toggle(self: MinimapFragment)
	local texture = Vars.renderer.minimap:getTexture()
	if texture ~= nil then
		local player, world = Vars.player, Vars.world
		local size = sizeOf(self)
		local ratio = ratioOf(texture)
		local from = if player:dead() then Core.camera.position else player
		local px, py = from.x, from.y
		self.panx = f32(f32(f32(size / 2) - f32(f32(px / (world:width() * Vars.tilesize)) * size)) / self.zoom)
		self.pany = f32(
			f32(f32(f32(size * ratio) / 2) - f32(f32(f32(py / (world:height() * Vars.tilesize)) * size) * ratio))
				/ self.zoom
		)
	end

	self.shownField = not self.shownField
end

return MinimapFragment
