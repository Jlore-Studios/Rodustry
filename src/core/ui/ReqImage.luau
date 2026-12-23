--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/ui/ReqImage.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the constructors are one, which looks at its arguments.

-- An image with a line through it while what it stands for isn't there.
--
-- The field valid is validField, since the method keeps the name.
local Class = require("../java/Class")
local Draw = require("../arc/graphics/g2d/Draw")
local Element = require("../arc/scene/Element")
local Image = require("../arc/scene/ui/Image")
local Lines = require("../arc/graphics/g2d/Lines")
local Obj = require("../java/Obj")
local Pal = require("../graphics/Pal")
local Scaling = require("../arc/util/Scaling")
local Scl = require("../arc/scene/ui/layout/Scl")
local Stack = require("../arc/scene/ui/layout/Stack")
local TextureRegion = require("../arc/graphics/g2d/TextureRegion")

local ReqImage: any = setmetatable({}, Stack)
ReqImage.__index = ReqImage
ReqImage.__newindex = Element.__newindex

export type ReqImage = any

-- What crosses the image out.
local function crossDraw(self: any)
	local x, y, width, height = self.x, self.y, self.width, self.height
	Lines.stroke(Scl.scl(2), Pal.removeBack)
	Lines.line(x, y - 2 + height, x + width, y - 2)
	Draw.color(Pal.remove)
	Lines.line(x, y + height, x + width, y)
	Draw.reset()
end

-- image is an Element or a TextureRegion.
function ReqImage.construct(self: any, image: any, valid: () -> boolean)
	Stack.construct(self)
	if Obj.instanceOf(image, TextureRegion) then
		image = Image.new(image):setScaling(Scaling.fit)
	end
	self.validField = valid
	self:add(image)
	local cross = Element.new()
	cross:visible(function(): boolean
		return not valid()
	end)
	cross.draw = crossDraw
	self:add(cross)
end

function ReqImage.new(image: any, valid: () -> boolean): ReqImage
	local self = setmetatable({}, ReqImage)
	ReqImage.construct(self, image, valid)
	return self
end

function ReqImage.valid(self: ReqImage): boolean
	return self.validField()
end

Class.define(ReqImage, {
	name = "mindustry.ui.ReqImage",
	kind = "class",
	super = "arc.scene.ui.layout.Stack",
	opaque = true,
})

return table.freeze(ReqImage) :: any
