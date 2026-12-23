--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/ui/dialogs/IconSelectDialog.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: show(listener) is showIntc.

-- Picks an icon: none, one of the interface's, or a content's. What it gives is the icon's character, a number, or 0.
--
-- Java's show(Intc) is showIntc.
local Class = require("../../java/Class")
local Core = require("../../arc/Core")
local Dialog = require("../../arc/scene/ui/Dialog")
local Icon = require("../../gen/Icon")
local Iconc = require("../../gen/Iconc")
local Log = require("../../arc/util/Log")
local Num = require("../../java/Num")
local Pal = require("../../graphics/Pal")
local Scl = require("../../arc/scene/ui/layout/Scl")
local Styles = require("../Styles")
local TextureRegionDrawable = require("../../arc/scene/style/TextureRegionDrawable")
local Vars = require("../../Vars")

local f32 = Num.f32

local IconSelectDialog: any = setmetatable({}, Dialog)
IconSelectDialog.__index = IconSelectDialog
IconSelectDialog.__newindex = (Dialog :: any).__newindex

export type IconSelectDialog = any

-- allowLocked: true, if it's left out.
function IconSelectDialog.construct(self: any, allowLocked: boolean?)
	(Dialog :: any).construct(self)
	self.consumer = function(_i: number)
		Log.info("you have mere seconds")
	end
	self:closeOnBack()
	self:setFillParent(true)

	self.cont:paneCons(function(t: any)
		self:resized(true, function()
			t:clearChildren()
			t:marginRight(19)
			t:defaults():size(48)

			t:button(Icon.none, Styles.flati, function()
				self:hide()
				self.consumer(0)
			end)

			local cols = math.max(Num.toInt(math.min(20, f32(Core.graphics:getWidth() / Scl.scl(52)))), 1)

			local i = 1
			for _, key in Vars.accessibleIcons do
				local value = Icon.icons:get(key)

				t:button(value, Styles.flati, function()
					self:hide()
					self.consumer(Iconc.codes[key])
				end)

				i += 1
				if i % cols == 0 then
					t:row()
				end
			end

			for _, ctype in Vars.defaultContentIcons do
				t:row()
				t:image():colspan(cols):growX():width(-math.huge):height(3):color(Pal.accent)
				t:row()

				i = 0
				for _, u in Vars.content:getBy(ctype) do
					if not u:isHidden() and (allowLocked ~= false or u:isUnlocked()) then
						t:button(TextureRegionDrawable.new(u.uiIcon), Styles.flati, Vars.iconMed, function()
							self:hide()
							self.consumer(u:emojiChar())
						end)

						i += 1
						if i % cols == 0 then
							t:row()
						end
					end
				end
			end
		end)
	end)
	self.buttons
		:button("@back", Icon.left, function()
			self:hide()
		end)
		:size(210, 64)
end

function IconSelectDialog.new(allowLocked: boolean?): IconSelectDialog
	local self = setmetatable({}, IconSelectDialog)
	IconSelectDialog.construct(self, allowLocked)
	return self
end

function IconSelectDialog.showIntc(self: IconSelectDialog, listener: (number) -> ())
	self.consumer = listener
	self:show()
end

Class.define(IconSelectDialog, {
	name = "mindustry.ui.dialogs.IconSelectDialog",
	kind = "class",
	super = "arc.scene.ui.Dialog",
	opaque = true,
})

return table.freeze(IconSelectDialog) :: any
