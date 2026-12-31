--!strict
-- Rodustry: original file (GPL-3.0).
-- What a player drags about as a whole, as the tree of the research dialog, in one step of a draw list. It is drawn into a list of its own as
-- if it weren't dragged at all, so that list stays the same meanwhile, and the step says where it is. A host has it in one frame and moves
-- that (roblox/client/render/ScreenSlide), where each of its hundreds of sprites had a new place in each frame.
--
--   batch:slide(owner, x, y, run)     of a list that takes them (Panes' lists), in what an element draws. False if it is to draw itself.
--                                     x and y: how far it is dragged, in the owner's units.
--   run(left, bottom, right, top)     draws it without that. Only what is in this box has to be there.
--   batch:slide(owner, x, y, run, window)   the same for what is seen through a window, a box of the screen in whole pixels from the bottom left: a
--                                     list that is scrolled (ScrollPane).
--
-- The box is what is seen, and once it was dragged some more on each side (BESIDE), so it is drawn anew only after that much.
--
-- That of a list grows by a few rows at a time (ROWS), ahead of the edge that they come in by (AHEAD), and what has gone out at the other one
-- leaves with the same step, so that the host shows what is new with what is over. Roblox clips nothing that is turned, by a frame that it is in: a
-- list with something like that in its box is drawn as it is without this, until it was gone from the screen for a while (GONE).
local Core: any = require("../core/arc/Core")
local Draw = require("../core/arc/graphics/g2d/Draw")
local Mat: any = require("../core/arc/math/Mat")

-- In the screen's pixels.
local BESIDE = 128
-- Of a list: how much it is drawn ahead of the edge at least, and how much more comes at a time.
local AHEAD, ROWS = 16, 32
-- After how many frames in which it wasn't drawn one that couldn't slide is asked again.
local GONE = 60
-- How far off a line that isn't turned may be, in the list's units.
local UPRIGHT = 1e-3

-- As DrawList has them.
local STRIDE = 92
local SPRITE, QUAD, PROJECTION, TRANSFORM, CALL = 1, 2, 3, 4, 7

local readu8, readf32 = buffer.readu8, buffer.readf32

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
		-- Of a list: how far it was moved last, and in which frame it was found that it can't be shown so, and drawn last.
		x: number,
		y: number,
		turned: boolean,
		asked: number,
	},
	Slide
))

-- A box of the screen, in whole pixels from the bottom left.
export type Window = { x: number, y: number, width: number, height: number }

export type Step = { name: "slide", slide: Slide, version: number, x: number, y: number, window: Window? }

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
		x = 0,
		y = 0,
		turned = false,
		asked = -GONE,
	}, Slide)
end

-- Along one side: from where to where it is drawn now, if it was from `low` to `high`, and `from` to `to` is seen, which went `by`. In the owner's
-- units, as `ahead` and `rows`.
local function grown(
	low: number,
	high: number,
	from: number,
	to: number,
	by: number,
	ahead: number,
	rows: number
): (number, number)
	if to < low or from > high then
		return from, to
	end
	if by > 0 and high < to + ahead or high < to then
		return math.max(low, from), high + rows * math.max(1, math.ceil((to - high) / rows))
	elseif by < 0 and low > from - ahead or low > from then
		return low - rows * math.max(1, math.ceil((low - from) / rows)), math.min(high, to)
	end
	return low, high
end

-- Whether a frame that clips can show all of a list.
local function clips(list: any): boolean
	local data = list.data
	for r = 1, list.records do
		local at = (r - 1) * STRIDE
		local kind = readu8(data, at)
		if kind == SPRITE then
			if readf32(data, at + 40) ~= 0 then
				return false
			end
		elseif kind == QUAD then
			local x, y = readf32(data, at + 72), readf32(data, at + 76)
			for corner = at + 12, at + 72, 20 do
				local nextX, nextY = readf32(data, corner), readf32(data, corner + 4)
				if math.abs(nextX - x) > UPRIGHT and math.abs(nextY - y) > UPRIGHT then
					return false
				end
				x, y = nextX, nextY
			end
		elseif kind == TRANSFORM then
			local m = list.sources[r].val
			if m[2] ~= 0 or m[4] ~= 0 then
				return false
			end
		elseif kind ~= PROJECTION and (kind ~= CALL or list.sources[r].name ~= "scissor") then
			return false
		end
	end
	return true
end

-- Draws it for a list, and gives its step, or nil where the list is turned, or what is seen through a window is.
function Slide.draw(
	self: Slide,
	batch: any,
	x: number,
	y: number,
	run: (left: number, bottom: number, right: number, top: number) -> (),
	window: Window?
): Step?
	local transform = batch:getTransform()
	local m = transform.val
	local scaleX, scaleY, moveX, moveY = m[1], m[5], m[7], m[8]
	if m[2] ~= 0 or m[4] ~= 0 or scaleX <= 0 or scaleY <= 0 then
		return nil
	end
	local stays = self.scaleX == scaleX and self.scaleY == scaleY and self.moveX == moveX and self.moveY == moveY
	local wide, high, grew = Core.graphics:getWidth(), Core.graphics:getHeight(), false
	local left, bottom = -moveX / scaleX - x, -moveY / scaleY - y
	if window ~= nil then
		local frame = Core.graphics:getFrameId()
		local gone = frame - self.asked >= GONE
		self.asked = frame
		if gone then
			self.turned = false
		elseif self.turned then
			return nil
		end
		left += window.x / scaleX
		bottom += window.y / scaleY
		wide, high = window.width, window.height
	end
	local right, top = left + wide / scaleX, bottom + high / scaleY
	if window ~= nil then
		local x1, y1, x2, y2 = left, bottom, right, top
		if stays then
			x1, x2 = grown(self.left, self.right, left, right, self.x - x, AHEAD / scaleX, ROWS / scaleX)
			y1, y2 = grown(self.bottom, self.top, bottom, top, self.y - y, AHEAD / scaleY, ROWS / scaleY)
		end
		grew = x1 ~= self.left or y1 ~= self.bottom or x2 ~= self.right or y2 ~= self.top
		self.left, self.bottom, self.right, self.top, self.x, self.y = x1, y1, x2, y2, x, y
		self.scaleX, self.scaleY, self.moveX, self.moveY = scaleX, scaleY, moveX, moveY
	elseif not stays or left < self.left or bottom < self.bottom or right > self.right or top > self.top then
		local beside = if stays then BESIDE else 0
		self.left, self.bottom = left - beside / scaleX, bottom - beside / scaleY
		self.right, self.top = right + beside / scaleX, top + beside / scaleY
		self.scaleX, self.scaleY, self.moveX, self.moveY = scaleX, scaleY, moveX, moveY
	end

	local list = self.spare
	-- What a record doesn't use is compared too.
	buffer.fill(list.data, 0, 0, math.min(buffer.len(list.data), list.records * STRIDE))
	Core.batch = list
	list:begin()
	list.restless = false
	-- What is cut in it is by where that is in the box.
	list.boxX, list.boxY = self.left * scaleX + moveX, self.bottom * scaleY + moveY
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
	if grew or list.restless or self.version == 0 or not self.same(list, self.list) then
		if window ~= nil and not clips(list) then
			self.turned = true
			return nil
		end
		self.list, self.spare = list, self.list
		self.version += 1
	end
	return { name = "slide" :: "slide", slide = self, version = self.version, x = x, y = y, window = window }
end

function Slide.sameStep(a: Step, b: Step): boolean
	if a.slide ~= b.slide or a.version ~= b.version or a.x ~= b.x or a.y ~= b.y then
		return false
	end
	local one, other = a.window, b.window
	if one == nil or other == nil then
		return one == other
	end
	return one.x == other.x and one.y == other.y and one.width == other.width and one.height == other.height
end

return Slide
