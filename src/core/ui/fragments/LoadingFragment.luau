--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/ui/fragments/LoadingFragment.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the overloads are told apart by what they're given. How long it takes to fade out is a field (fades), for a host that wants it shorter.

local Actions = require("../../arc/scene/actions/Actions")
local Bar = require("../Bar")
local Color = require("../../arc/graphics/Color")
local Core = require("../../arc/Core")
local Draw = require("../../arc/graphics/g2d/Draw")
local KeyCode = require("../../arc/input/KeyCode")
local Num = require("../../java/Num")
local Pal = require("../../graphics/Pal")
local Styles = require("../Styles") :: any
local Touchable = require("../../arc/scene/event/Touchable")
local WarningBar = require("../WarningBar")

local f32 = Num.f32

local LoadingFragment: any = {}
LoadingFragment.__index = LoadingFragment

export type LoadingFragment = any

function LoadingFragment.new(): LoadingFragment
	return setmetatable({
		-- Private.
		table = nil,
		button = nil,
		bar = nil,
		nameLabel = nil,
		cancelListener = nil,
		progValue = 0,
		-- In seconds.
		fades = 0.5,
	}, LoadingFragment)
end

function LoadingFragment.build(self: LoadingFragment, parent: any)
	parent:fill(function(t: any)
		--rect must fill screen completely.
		t:rect(function(_x: number, _y: number, _w: number, _h: number)
			Draw.alpha(t.color.a)
			Styles.black8:draw(0, 0, Core.graphics:getWidth(), Core.graphics:getHeight())
		end)
		t.visibleField = false
		t.touchableField = Touchable.enabled
		t:add():height(133):row()
		t:add(WarningBar.new()):growX():height(24)
		t:row()
		self.nameLabel = t:add("@loading"):pad(10):style(Styles.outlineLabel):get()
		t:row()
		t:add(WarningBar.new()):growX():height(24)
		t:row()

		self.nameLabel:setText("@loading")

		self.bar = t:add(Bar.new()):pad(3):padTop(6):size(500, 40):visible(false):get()
		t:row()
		self.button = t:button("@cancel", function()
			if self.cancelListener ~= nil then
				self.cancelListener()
			end
		end)
			:pad(20)
			:size(250, 70)
			:visible(false)
			:get()
		self.button:keyDown(function(key: any)
			if self.cancelListener ~= nil and (key == KeyCode.back or key == KeyCode.escape) then
				self.cancelListener()
			end
		end)
		self.table = t
	end)
end

function LoadingFragment.toFront(self: LoadingFragment)
	self.table:toFront()
end

local function showProgress(self: LoadingFragment, progress: () -> number)
	self.bar:reset(0)
	self.bar.visibleField = true
	self.bar:set(function(): string
		return `{Num.toInt(Num.f32(progress() * 100))}%`
	end, progress, Pal.accent)
end

-- progress: a number, or a function that gives it.
function LoadingFragment.setProgress(self: LoadingFragment, progress: number | (() -> number))
	if type(progress) == "function" then
		showProgress(self, progress)
	else
		self.progValue = progress
		self:showProgressBar()
	end
end

function LoadingFragment.snapProgress(self: LoadingFragment)
	self.bar:snap()
end

function LoadingFragment.showProgressBar(self: LoadingFragment)
	if not self.bar.visibleField then
		showProgress(self, function(): number
			return self.progValue
		end)
	end
end

function LoadingFragment.showingProgress(self: LoadingFragment): boolean
	return self.bar.visibleField
end

function LoadingFragment.setButton(self: LoadingFragment, listener: () -> ())
	self.button.visibleField = true
	self.button:requestKeyboard()
	self.cancelListener = listener
end

function LoadingFragment.setText(self: LoadingFragment, text: string, color: any)
	self.nameLabel:setText(text)
	if color ~= nil then
		self.nameLabel:setColor(color)
	end
end

function LoadingFragment.show(self: LoadingFragment, text: string?)
	self.button.visibleField = false
	self.cancelListener = nil
	self.bar.visibleField = false
	self.table:clearActions()
	self.table.touchableField = Touchable.enabled
	self.nameLabel:setColor(Color.white)
	self.nameLabel:setText(text or "@loading")
	self.table.visibleField = true
	self.table.color.a = 1
	self.table:toFront()
end

function LoadingFragment.shown(self: LoadingFragment): boolean
	return self.table.visibleField
end

function LoadingFragment.hide(self: LoadingFragment)
	self.table:clearActions()
	self.table:toFront()
	self.button.visibleField = false
	self.table.touchableField = Touchable.disabled
	self.table:actions({ Actions.fadeOut(f32(self.fades)), Actions.visible(false) })

	if Core.scene:getKeyboardFocus() == self.button then
		Core.scene:setKeyboardFocus(nil)
	end
end

return table.freeze(LoadingFragment)
