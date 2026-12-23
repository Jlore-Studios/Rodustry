--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/ui/dialogs/BaseDialog.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the overloads that differ in how many arguments they take are one.

-- A dialog that fills the screen, with its title over a line in the accent color. Every dialog of the game's is one.
--
-- For a dialog that extends it: `construct` in place of super(...), BaseDialog.__newindex for its own, and `shouldPause`
-- set after `construct`, as Java's constructors do.
local Align = require("../../arc/util/Align")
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

-- style: the scene's, if none is given.
function BaseDialog.construct(self: any, title: string, style: any)
	(Dialog :: any).construct(self, title, if style == nil then Core.scene:getStyle(Dialog.DialogStyle) else style)
	-- Protected.
	self.wasPaused = false
	-- Protected. If true, this dialog will pause the game while open.
	self.shouldPause = false
	self:setFillParent(true)
	self.title:setAlignment(Align.center)
	self.titleTable:row()
	-- Protected.
	self.titleImage = self.titleTable:image(Tex.whiteui, Pal.accent):growX():height(3):pad(4):get()

	self:hidden(function()
		if self.shouldPause and Vars.state:isGame() and not Vars.net:active() and not self.wasPaused then
			Vars.state:set(State.playing)
		end
		Sounds.uiBack:play()
	end)

	self:shown(function()
		if self.shouldPause and Vars.state:isGame() and not Vars.net:active() then
			self.wasPaused = Vars.state:is(State.paused)
			Vars.state:set(State.paused)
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

-- Protected. Places the buttons as an overlay on top of the content. Used when the content can be scrolled through.
function BaseDialog.makeButtonOverlay(self: BaseDialog)
	self:clearChildren()
	self:add(self.titleTable):growX():row()
	self:stack({ self.cont, self.buttons }):grow()
	self.buttons:bottom()
end

-- Protected.
function BaseDialog.onResize(self: BaseDialog, run: () -> ())
	Events.on(EventType.ResizeEvent, function(_event: any)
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

-- width: 210, if none is given.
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

return table.freeze(BaseDialog) :: any
