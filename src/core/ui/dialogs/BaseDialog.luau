--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/ui/dialogs/BaseDialog.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the constructors are one.

-- A dialog that fills the screen, with a line under its title.
local Align = require("../../arc/util/Align")
local Class = require("../../java/Class")
local Core = require("../../arc/Core")
local Dialog = require("../../arc/scene/ui/Dialog")
local EventType = require("../../game/EventType")
local Events = require("../../arc/Events")
local GameState = require("../../core/GameState")
local Icon = require("../../gen/Icon")
local Pal = require("../../graphics/Pal")
local Sounds = require("../../gen/Sounds")
local Tex = require("../../gen/Tex")
local Vars = require("../../Vars")

local State = GameState.State

local BaseDialog: any = setmetatable({}, Dialog)
BaseDialog.__index = BaseDialog
BaseDialog.__newindex = (Dialog :: any).__newindex

export type BaseDialog = any

-- (self, title), in the scene's style, and (self, title, style).
function BaseDialog.construct(self: any, title: string, style: any)
	Dialog.construct(self, title, style)
	self.wasPaused = false
	-- If true, this dialog will pause the game while open.
	self.shouldPause = false
	self:setFillParent(true)
	self.title:setAlignment(Align.center)
	self.titleTable:row()
	self.titleImage = self.titleTable:image(Tex.whiteui, Pal.accent):growX():height(3):pad(4):get()

	self:hidden(function()
		local state = Vars.state
		if self.shouldPause and state:isGame() and not Vars.net:active() and not self.wasPaused then
			state:set(State.playing)
		end
		Sounds.uiBack:play()
	end)

	self:shown(function()
		local state = Vars.state
		if self.shouldPause and state:isGame() and not Vars.net:active() then
			self.wasPaused = state:is(State.paused)
			state:set(State.paused)
		end
	end)
end

function BaseDialog.new(title: string, style: any): BaseDialog
	local self = setmetatable({}, BaseDialog)
	BaseDialog.construct(self, title, style)
	return self
end

function BaseDialog.setTitleColor(self: BaseDialog, color: any)
	self.titleImage:setColor(color)
	self.title:setColor(color)
end

-- Places the buttons as an overlay on top of the content. Used when the content can be scrolled through.
function BaseDialog.makeButtonOverlay(self: BaseDialog)
	self:clearChildren()
	self:add(self.titleTable):growX():row()
	self:stack({ self.cont, self.buttons }):grow()
	self.buttons:bottom()
end

function BaseDialog.onResize(self: BaseDialog, run: () -> ())
	Events.on(EventType.ResizeEvent, function(_event)
		-- ignore resize events while the Android text input dialog is shown - this does lead to buggy layout when rotated,
		-- but it's better than clearing the text. I don't know of a better solution to the problem
		if self:isShown() and Core.scene:getDialog() == self and not Core.input:isShowingTextInput() then
			run()
			self:updateScrollFocus()
		end
	end)
end

function BaseDialog.addCloseListener(self: BaseDialog)
	self:closeOnBack()
end

-- width: 210 if left out.
function BaseDialog.addCloseButton(self: BaseDialog, width: number?)
	local size = if width == nil then 210 else width
	self.buttons:defaults():size(size, 64)
	self.buttons
		:button("@back", Icon.left, function()
			self:hide()
		end)
		:size(size, 64)

	self:addCloseListener()
end

Class.define(BaseDialog, {
	name = "mindustry.ui.dialogs.BaseDialog",
	kind = "class",
	super = "arc.scene.ui.Dialog",
	opaque = true,
})

return table.freeze(BaseDialog) :: any
