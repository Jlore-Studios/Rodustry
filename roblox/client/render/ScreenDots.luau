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
-- Of a crowd there is a dot for each square with units in it (src/view/Specks). It keeps its label for as long as somebody is there, and all of them go
-- with the map as one frame that is moved: so Roblox hears of those squares alone that somebody came to.
--
-- The units of the map over the whole screen (Dots.whole) go with it in the same way as a player drags it, each at its own place on it.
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
local Specks = require(view:WaitForChild("Specks")) :: any

local readf32, readu32 = buffer.readf32, buffer.readu32
local STRIDE = Dots.STRIDE
-- How far the turn of a crowd's dot may be off as somebody comes to its square, in degrees.
local TURNS = 45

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
		-- By their unit, or by their square's key if they are Specks', then at so many pixels a unit of the world. 0: by their unit.
		of: { [any]: Dot },
		scale: number,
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
		-- Which of a crowd's dots are new.
		fresh: { number },
		-- The labels that nobody has any more, until the new ones have theirs.
		left: { Dot },
	},
	ScreenDots
))

function ScreenDots.new(layer: ScreenBackend.ScreenBackend, sprites: SpriteFrame.SpriteFrame): ScreenDots
	local self: ScreenDots = setmetatable({
		sprites = sprites,
		backend = layer:layer(),
		of = {},
		scale = 0,
		free = {},
		looks = {},
		made = 0,
		showing = 0,
		held = 0,
		stepped = false,
		moved = {},
		placements = {},
		fresh = {},
		left = {},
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

local function release(self: ScreenDots, dot: Dot)
	local free = self.free[dot.look]
	if free == nil then
		free = {}
		self.free[dot.look] = free
	end
	table.insert(free, dot)
end

local function give(self: ScreenDots, dot: Dot)
	self.backend:hide(dot.sprite)
	release(self, dot)
end

local function lookOf(self: ScreenDots, region: any): any
	local look = self.looks[region]
	if look == nil then
		look = self.sprites:whitened(region) or (self.sprites:resolve(region, 0, 0, 1, 1, 0))
		self.looks[region] = look
	end
	return look
end

local function giveAll(self: ScreenDots)
	for key, dot in self.of do
		-- In no order: they only go off the screen.
		self.of[key] = nil
		give(self, dot)
	end
	self.held = 0
end

-- Lets go of the units, for a layer that is over. Its labels are free then, for release.
function ScreenDots.leave(self: ScreenDots)
	giveAll(self)
	table.clear(self.moved)
	table.clear(self.left)
end

-- Destroys at most so many of the free labels, as SpriteFrame.release.
function ScreenDots.release(self: ScreenDots, most: number): number
	for _, free in self.free do
		-- In no order: all of them go.
		while #free > 0 do
			if most <= 0 then
				return 0
			end
			self.backend:destroy((table.remove(free) :: Dot).sprite)
			most -= 1
		end
	end
	return most
end

function ScreenDots.begin(self: ScreenDots)
	self.stepped = false
end

-- A crowd's dots (Specks). m: the map's place and scale.
local function showSpecks(self: ScreenDots, specks: any, m: { number })
	local backend, of = self.backend, self.of
	local scale, viewer = m[1], specks.viewer
	if self.scale ~= scale then
		giveAll(self)
		self.scale = scale
	end
	backend:slide(math.round(m[7]), math.round(m[8]))
	local showing = self.showing
	local keys, units, count = specks.keys, specks.units, specks.count
	local fresh, new = self.fresh, 0
	for i = 1, count do
		local dot = of[keys[i]]
		if dot ~= nil then
			dot.seen = showing
		else
			new += 1
			fresh[new] = i
		end
	end
	local left = self.left
	if self.held + new > count then
		for key, dot in of do
			-- In no order: any label will do for what is new, and those that nothing takes go off the screen.
			if dot.seen ~= showing then
				of[key] = nil
				release(self, dot)
				table.insert(left, dot)
			end
		end
	end
	self.held = count
	local moved, placements, moves = self.moved, self.placements, 0
	for n = 1, new do
		local key, unit = keys[fresh[n]], units[fresh[n]]
		local region = unit:icon()
		local dot = take(self, region, lookOf(self, region))
		of[key] = dot
		dot.seen = showing
		local sprite = dot.sprite
		local width = specks.width * scale
		local height = width * region.height / region.width
		if dot.width ~= width or dot.height ~= height then
			dot.width, dot.height = width, height
			backend:setSize(sprite, width, height)
		end
		if dot.cut then
			dot.cut = false
			backend:setCut(sprite, 0, 0, 0, 0)
		end
		local color = unit.team.color
		local packed = color:toFloatBits()
		if dot.color ~= packed then
			dot.color = packed
			backend:setColor(sprite, color.r, color.g, color.b, 1)
		end
		-- The viewer's team lies over the others.
		local level = if unit.team == viewer then 2 else 1
		dot.level = level
		local x, y = specks:at(key)
		local to = moves * 4
		moves += 1
		moved[moves] = sprite
		placements[to + 1], placements[to + 2] = x * scale, y * scale
		-- Of so small a dot nobody sees how it is turned to within that.
		local turn, was = (unit.rotation - 90) % 360, sprite.rotation
		if math.abs((turn - was + 180) % 360 - 180) <= TURNS then
			turn = was
		end
		placements[to + 3], placements[to + 4] = level, turn
	end
	for i, dot in left do
		if dot.seen ~= showing then
			backend:hide(dot.sprite)
		end
		left[i] = nil :: any
	end
	backend:move(moved, placements, moves)
	backend:finish()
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
		if self.scale ~= 0 then
			-- A crowd's asks no more what they look like.
			giveAll(self)
		end
	end
	local showing = self.showing + 1
	self.showing = showing
	-- The map's place and its scale, and what it is cut to.
	local m = sprites.transform
	if Specks.is(dots) then
		showSpecks(self, dots, m)
		return
	elseif self.scale ~= 0 then
		giveAll(self)
		self.scale = 0
	end
	local scaleX, scaleY, moveX, moveY = m[1], m[5], m[7], m[8]
	local clip = if sprites.scissored then sprites.clip else sprites.box
	local left, bottom, right, top = clip[1], clip[2], clip[3], clip[4]
	local whole = dots.whole
	if whole then
		local slidX, slidY = math.round(moveX), math.round(moveY)
		backend:slide(slidX, slidY)
		moveX, moveY = moveX - slidX, moveY - slidY
		left, right, bottom, top = left - slidX, right - slidX, bottom - slidY, top - slidY
	else
		backend:slide(0, 0)
	end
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
			local beyond = if whole then math.max(width, height) else 0
			if x < left - beyond or x > right + beyond or y < bottom - beyond or y > top + beyond then
				continue
			end
		elseif whole then
			-- The screen's edge cuts it.
			rotation = 0
			if x < left - width / 2 or x > right + width / 2 or y < bottom - height / 2 or y > top + height / 2 then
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
		giveAll(self)
	end
end

return ScreenDots
