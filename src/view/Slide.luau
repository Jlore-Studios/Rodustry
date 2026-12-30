--!strict
-- Rodustry: original file (GPL-3.0).
-- What a player drags about as a whole, as the tree of the research dialog, in one step of a draw list. It is drawn into a list of its own as
-- if it weren't dragged at all, so that list stays the same meanwhile, and the step says where it is. A host has it in one frame and moves
-- that (roblox/client/render/ScreenSlide), where each of its hundreds of sprites had a new place in each frame.
--
--   batch:slide(owner, x, y, run)     of a list that takes them (Panes' lists), in what an element draws. False if it is to draw itself.
--                                     x and y: how far it is dragged, in the owner's units.
--   run(left, bottom, right, top)     draws it without that. Only what is in this box has to be there.
--
-- The box is what is seen, and once it was dragged some more on each side (BESIDE), so it is drawn anew only after that much.
local Core: any = require("../core/arc/Core")
local Draw = require("../core/arc/graphics/g2d/Draw")
local Mat: any = require("../core/arc/math/Mat")

-- In the screen's pixels.
local BESIDE = 128

local Slide = {}
Slide.__index = Slide

export type Slide = typeof(setmetatable(
	{} :: {
		-- What was drawn last, which the host shows, and the one before it.
		list: any,
		spare: any,
		-- Whether two lists show the same.
		same: (any, any) -> boolean,
		-- Another number for another picture.
		version: number,
		-- The box, in the owner's units, and in which transform.
		left: number,
		bottom: number,
		right: number,
		top: number,
		scaleX: number,
		scaleY: number,
		moveX: number,
		moveY: number,
		projection: any,
	},
	Slide
))

export type Step = { name: "slide", slide: Slide, version: number, x: number, y: number }

function Slide.new(list: any, spare: any, same: (any, any) -> boolean): Slide
	return setmetatable({
		list = list,
		spare = spare,
		same = same,
		version = 0,
		left = 0,
		bottom = 0,
		right = 0,
		top = 0,
		scaleX = 0,
		scaleY = 0,
		moveX = 0,
		moveY = 0,
		projection = Mat.new(),
	}, Slide)
end

-- Draws it for a list, and gives its step, or nil where the list is turned.
function Slide.draw(
	self: Slide,
	batch: any,
	x: number,
	y: number,
	run: (left: number, bottom: number, right: number, top: number) -> ()
): Step?
	local transform = batch:getTransform()
	local m = transform.val
	local scaleX, scaleY, moveX, moveY = m[1], m[5], m[7], m[8]
	if m[2] ~= 0 or m[4] ~= 0 or scaleX <= 0 or scaleY <= 0 then
		return nil
	end
	local left, bottom = -moveX / scaleX - x, -moveY / scaleY - y
	local right, top = left + Core.graphics:getWidth() / scaleX, bottom + Core.graphics:getHeight() / scaleY
	local stays = self.scaleX == scaleX and self.scaleY == scaleY and self.moveX == moveX and self.moveY == moveY
	if not stays or left < self.left or bottom < self.bottom or right > self.right or top > self.top then
		local beside = if stays then BESIDE else 0
		self.left, self.bottom = left - beside / scaleX, bottom - beside / scaleY
		self.right, self.top = right + beside / scaleX, top + beside / scaleY
		self.scaleX, self.scaleY, self.moveX, self.moveY = scaleX, scaleY, moveX, moveY
	end

	local list = self.spare
	Core.batch = list
	list:begin()
	list.restless = false
	Draw.reset()
	-- The host shows a list in the box that its projection has.
	local across, up = (self.right - self.left) * scaleX, (self.top - self.bottom) * scaleY
	self.projection:setOrtho(self.left * scaleX + moveX, self.bottom * scaleY + moveY, across, up)
	Draw.proj(self.projection)
	Draw.trans(transform)
	run(self.left, self.bottom, self.right, self.top)
	list:finish()
	Core.batch = batch
	Draw.reset()
	if list.restless or self.version == 0 or not self.same(list, self.list) then
		self.list, self.spare = list, self.list
		self.version += 1
	end
	return { name = "slide" :: "slide", slide = self, version = self.version, x = x, y = y }
end

function Slide.sameStep(a: Step, b: Step): boolean
	return a.slide == b.slide and a.version == b.version and a.x == b.x and a.y == b.y
end

return Slide
