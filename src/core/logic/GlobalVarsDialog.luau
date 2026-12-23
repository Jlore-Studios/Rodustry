--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/logic/GlobalVarsDialog.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: none.

-- The list of the global variables that programs can read, in sections.
local Align = require("../arc/util/Align")
local BaseDialog = require("../ui/dialogs/BaseDialog")
local Core = require("../arc/Core") :: any
local Element = require("../arc/scene/Element")
local Image = require("../arc/scene/ui/Image")
local Label = require("../arc/scene/ui/Label")
local Num = require("../java/Num")
local Pal = require("../graphics/Pal")
local Scl = require("../arc/scene/ui/layout/Scl")
local Styles = require("../ui/Styles") :: any
local Tex = require("../gen/Tex") :: any
local Vars = require("../Vars")

local f32 = Num.f32

local GlobalVarsDialog: any = setmetatable({}, BaseDialog)
GlobalVarsDialog.__index = GlobalVarsDialog
GlobalVarsDialog.__newindex = (Element :: any).__newindex

export type GlobalVarsDialog = any

function GlobalVarsDialog.new(): GlobalVarsDialog
	local self: any = setmetatable({}, GlobalVarsDialog)
	BaseDialog.construct(self, "@logic.globals")

	self:addCloseButton()
	self:shown(function()
		self:setup()
	end)
	self:onResize(function()
		self:setup()
	end)
	return self
end

function GlobalVarsDialog.setup(self: GlobalVarsDialog)
	local prefWidth = Num.min(f32(f32(f32(Core.graphics:getWidth() * f32(0.9)) / Scl.scl(1)) - 240), 600)
	self.cont:clearChildren()

	self.cont
		:paneCons(function(t)
			t:margin(10):marginRight(16)
			t:defaults():fillX():fillY()
			for _, entry in Vars.logicVars:getEntries() do
				if string.sub(entry.name, 1, 7) == "section" then
					local color = Pal.accent
					t:add("@lglobal." .. entry.name)
						:fillX()
						:center()
						:labelAlign(Align.center)
						:colspan(4)
						:color(color)
						:padTop(4)
						:padBottom(2)
						:row()
					t:image(Tex.whiteui):height(4):color(color):colspan(4):padBottom(8):row()
				else
					local varColor = Pal.gray
					local stub, mul, pad = 8, 0.5, 4

					local desc = entry.description
					if desc == nil or desc == "" then
						desc = Core.bundle:get("lglobal." .. entry.name, "")
					end

					t:add(Image.new(Tex.whiteui, varColor:cpy():mul(mul))):width(stub)
					t:stack({
						Image.new(Tex.whiteui, varColor),
						Label.new(" " .. entry.name .. " ", Styles.outlineLabel),
					}):padRight(pad)

					t:add(Image.new(Tex.whiteui, Pal.gray:cpy():mul(mul))):width(stub)
					t:table(Tex.pane, function(out)
						out:add(desc):style(Styles.outlineLabel):width(prefWidth):padLeft(2):padRight(2):wrap()
					end):padRight(pad)

					t:row()

					t:add():fillX():colspan(4):height(4):row()
				end
			end
		end)
		:grow()
end

return GlobalVarsDialog
