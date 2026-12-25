--!strict
-- Rodustry: original file (GPL-3.0).
-- Shows the units on the small map (src/view/Dots), which are a step of its pane's list. They lie in a frame of their own at the step's
-- place in the list, over what came before it and under what comes after.
--
-- The way that a sprite takes through a SpriteFrame costs three times as much, since that has to ask of each what it is and what it lies on
-- (docs/lanes/interface.md). Here a unit keeps the label it has, and its height: each has to be above the ones before it alone, so
-- Roblox is told of another height only when one comes between.
--
-- A unit is its team's color all over (Draw.mixcol), so its label has its icon's white image (Whites), and the icon itself, tinted, until
-- that is there.
--
--   dots:begin()          before a pane is shown
--   sprites.onStep        hands it the step
--   dots:finish()         after: takes them off the screen if there was none
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ScreenBackend = require("./ScreenBackend")
local SpriteFrame = require("./SpriteFrame")

local view = ReplicatedStorage:WaitForChild("Rodustry"):WaitForChild("view")
local Dots = require(view:WaitForChild("Dots")) :: any
local DrawList = require(view:WaitForChild("DrawList")) :: any

local readf32, readu32 = buffer.readf32, buffer.readu32
local STRIDE = Dots.STRIDE

local ScreenDots = {}
ScreenDots.__index = ScreenDots

type Dot = {
	sprite: any,
	-- Its sprite's look, of the region that it was asked for.
	look: any,
	region: any,
	color: number,
	width: number,
	height: number,
	cut: boolean,
	level: number,
	-- The showing that had it last.
	seen: number,
}

export type ScreenDots = typeof(setmetatable(
	{} :: {
		sprites: SpriteFrame.SpriteFrame,
		backend: ScreenBackend.ScreenBackend,
		of: { [any]: Dot },
		-- Those that no unit has, by their look.
		free: { [any]: { Dot } },
		looks: { [any]: any },
		-- How many white images there were when the looks were found.
		made: number,
		showing: number,
		-- How many units have a label, or more, and whether there was a step in this showing.
		held: number,
		stepped: boolean,
		-- What the backend is told.
		moved: { any },
		placements: { number },
	},
	ScreenDots
))

function ScreenDots.new(layer: ScreenBackend.ScreenBackend, sprites: SpriteFrame.SpriteFrame): ScreenDots
	local self: ScreenDots = setmetatable({
		sprites = sprites,
		backend = layer:layer(),
		of = {},
		free = {},
		looks = {},
		made = 0,
		showing = 0,
		held = 0,
		stepped = false,
		moved = {},
		placements = {},
	}, ScreenDots)
	return self
end

-- A label of a look, from those that are free if there is one.
local function take(self: ScreenDots, region: any, look: any): Dot
	local free = self.free[look]
	local dot: Dot? = if free ~= nil then table.remove(free) else nil
	if dot == nil then
		return {
			sprite = self.backend:create(look),
			look = look,
			region = region,
			color = -1,
			width = 0,
			height = 0,
			cut = false,
			level = 0,
			seen = 0,
		}
	end
	dot.region = region
	return dot
end

local function give(self: ScreenDots, dot: Dot)
	self.backend:hide(dot.sprite)
	local free = self.free[dot.look]
	if free == nil then
		free = {}
		self.free[dot.look] = free
	end
	table.insert(free, dot)
end

local function lookOf(self: ScreenDots, region: any): any
	local look = self.looks[region]
	if look == nil then
		look = self.sprites:whitened(region) or (self.sprites:resolve(region, 0, 0, 1, 1, 0))
		self.looks[region] = look
	end
	return look
end

function ScreenDots.begin(self: ScreenDots)
	self.stepped = false
end

function ScreenDots.show(self: ScreenDots, dots: any)
	self.stepped = true
	local sprites, backend, of = self.sprites :: any, self.backend, self.of
	backend:lift(sprites.levels:over(nil, "dots"))
	backend:stack(true, backend.order)
	local whites = sprites.options.whites
	if whites ~= nil and whites.made ~= self.made then
		self.made = whites.made
		table.clear(self.looks)
		for _, dot in of do
			dot.region = nil
		end
	end
	local showing = self.showing + 1
	self.showing = showing
	-- The map's place and its scale, and what it is cut to.
	local m = sprites.transform
	local scaleX, scaleY, moveX, moveY = m[1], m[5], m[7], m[8]
	local clip = sprites.clip
	local left, bottom, right, top = clip[1], clip[2], clip[3], clip[4]
	local data, units, regions = dots.data, dots.units, dots.regions
	local moved, placements = self.moved, self.placements
	local count, moves, level = 0, 0, 0
	for i = 1, dots.count do
		local at = (i - 1) * STRIDE
		local width, height = readf32(data, at + 8), readf32(data, at + 12)
		local x = (readf32(data, at) + width / 2) * scaleX + moveX
		local y = (readf32(data, at + 4) + height / 2) * scaleY + moveY
		local rotation = readf32(data, at + 16) % 360
		width *= scaleX
		height *= scaleY
		local cutLeft, cutBottom, cutRight, cutTop = 0, 0, 0, 0
		if width == 0 or (x + y + width + height + rotation) * 0 ~= 0 then
			continue
		elseif rotation > 1e-6 and rotation < 360 - 1e-6 then
			-- What is turned isn't cut (SpriteFrame's clipped).
			if x < left or x > right or y < bottom or y > top then
				continue
			end
		else
			rotation = 0
			cutLeft = math.max(0, (left - x) / width + 0.5)
			cutBottom = math.max(0, (bottom - y) / height + 0.5)
			cutRight = math.max(0, (x - right) / width + 0.5)
			cutTop = math.max(0, (y - top) / height + 0.5)
			if cutLeft + cutRight >= 1 or cutBottom + cutTop >= 1 then
				continue
			end
		end
		local unit, region = units[i], regions[i]
		local dot: Dot? = of[unit]
		if dot == nil or dot.region ~= region then
			local look = lookOf(self, region)
			if dot ~= nil and dot.look ~= look then
				give(self, dot)
				dot = nil
			end
			if dot == nil then
				local taken = take(self, region, look)
				dot, of[unit] = taken, taken
				self.held += 1
			else
				dot.region = region
			end
		end
		local shown = (dot :: any) :: Dot
		shown.seen = showing
		local sprite = shown.sprite
		if shown.width ~= width or shown.height ~= height then
			shown.width, shown.height = width, height
			backend:setSize(sprite, width, height)
		end
		local cut = cutLeft > 0 or cutBottom > 0 or cutRight > 0 or cutTop > 0
		if cut or shown.cut then
			shown.cut = cut
			backend:setCut(sprite, cutLeft, cutBottom, cutRight, cutTop)
		end
		local image = shown.look.kind == "image"
		local color = readu32(data, at + 20)
		if shown.color ~= color then
			shown.color = color
			local red, green, blue = DrawList.components(color)
			backend:setColor(sprite, math.round(red) / 255, math.round(green) / 255, math.round(blue) / 255, 1)
		end
		if shown.level > level then
			level = shown.level
		else
			level += 1
			shown.level = level
		end
		count += 1
		if image and rotation ~= 0 and backend:turn(sprite, x, y, level, rotation, width, height) then
			continue
		end
		local to = moves * 4
		moves += 1
		moved[moves] = sprite
		placements[to + 1], placements[to + 2], placements[to + 3], placements[to + 4] = x, y, level, rotation
	end
	backend:move(moved, placements, moves)
	backend:finish()
	if self.held ~= count then
		for unit, dot in of do
			-- In no order: they only go off the screen.
			if dot.seen ~= showing then
				of[unit] = nil
				give(self, dot)
			end
		end
		self.held = count
	end
end

-- Of a pane that was shown.
function ScreenDots.finish(self: ScreenDots)
	if not self.stepped then
		for unit, dot in self.of do
			self.of[unit] = nil
			give(self, dot)
		end
		self.held = 0
	end
end

return ScreenDots
