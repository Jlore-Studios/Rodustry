--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/ui/MobileButton.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: none.

-- An image with a text under it.
local Align = require("../arc/util/Align")
local Class = require("../java/Class")
local ImageButton = require("../arc/scene/ui/ImageButton")

local MobileButton: any = setmetatable({}, ImageButton)
MobileButton.__index = MobileButton
MobileButton.__newindex = (ImageButton :: any).__newindex

export type MobileButton = any

function MobileButton.construct(self: any, icon: any, text: string, listener: () -> ())
	(ImageButton :: any).construct(self, icon)
	self:clicked(listener)
	self:row()
	self:add(text):growX():wrap():center():get():setAlignment(Align.center, Align.center)
end

function MobileButton.new(icon: any, text: string, listener: () -> ()): MobileButton
	local self = setmetatable({}, MobileButton)
	MobileButton.construct(self, icon, text, listener)
	return self
end

Class.define(MobileButton, {
	name = "mindustry.ui.MobileButton",
	kind = "class",
	super = "arc.scene.ui.ImageButton",
	opaque = true,
})

return table.freeze(MobileButton) :: any
