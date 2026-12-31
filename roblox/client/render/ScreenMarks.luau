--!strict
-- Rodustry: original file (GPL-3.0).
-- Shows the places under attack on a map (src/view/Marks), which are a step of its pane's list. They lie in a frame of their own at the step's place
-- in the list, over what came before it and under what comes after, which goes with the map as that moves.
--
-- A mark keeps its four sides for as long as it is there, and all sides are on one level: they are of one kind of color, and which of two is over
-- the other nobody sees. So Roblox hears of a mark that comes, of a side that is a pixel further out or thinner, and of a color, and of no
-- mark because another one ended.
--
-- On the small map a mark is two to five pixels wide. There each is on whole pixels, and those of each width have a frame of their own, with all marks in
-- it (Ring): all of them pulse at once, so one frame goes off and another one comes on, and no mark is told anything. One of up to four pixels is filled, and one
-- object, not four.
--
--   marks:begin()         before a pane is shown
--   sprites.onStep        hands it the step
--   marks:finish()        after: takes them off the screen if there was none
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Backend = require("./Backend")
local ScreenBackend = require("./ScreenBackend")
local SpriteFrame = require("./SpriteFrame")

local view = ReplicatedStorage:WaitForChild("Rodustry"):WaitForChild("view")
local DrawList = require(view:WaitForChild("DrawList")) :: any

local ScreenMarks = {}
ScreenMarks.__index = ScreenMarks

-- One side: where it is, in whole pixels, and whether any of it is on the screen.
type Side = { sprite: any, left: number, bottom: number, right: number, top: number, seen: boolean }
type Mark = { sides: { Side }, color: number, showing: number }

-- As ScreenBackend has it: what is this near below a half goes the way of the half.
local TIE = 1 / 512

-- Up to so many pixels from its middle to a side a mark on the small map is filled.
local FULL = 2

local LOOK: Backend.Look = table.freeze({ kind = "rect" :: "rect", u = 0, v = 0, u2 = 1, v2 = 1 })

-- All marks at one width, or as wide as they are.
type Ring = {
	backend: ScreenBackend.ScreenBackend,
	-- By their key, and those that no key has.
	of: { [number]: Mark },
	free: { Mark },
	held: number,
	showing: number,
}

export type ScreenMarks = typeof(setmetatable(
	{} :: {
		sprites: SpriteFrame.SpriteFrame,
		layer: ScreenBackend.ScreenBackend,
		-- By how many pixels a side is from the middle, or 0.
		rings: { [number]: Ring },
		order: { Ring },
		stepped: boolean,
		-- What the backend is told.
		moved: { any },
		placements: { number },
	},
	ScreenMarks
))

function ScreenMarks.new(layer: ScreenBackend.ScreenBackend, sprites: SpriteFrame.SpriteFrame): ScreenMarks
	return setmetatable({
		sprites = sprites,
		layer = layer,
		rings = {},
		order = {},
		stepped = false,
		moved = {},
		placements = {},
	}, ScreenMarks)
end

local function ringOf(self: ScreenMarks, reach: number): Ring
	local ring = self.rings[reach]
	if ring == nil then
		ring = { backend = self.layer:layer(), of = {}, free = {}, held = 0, showing = 0 }
		self.rings[reach] = ring
		table.insert(self.order, ring)
	end
	return ring
end

local function take(self: Ring): Mark
	local mark = table.remove(self.free)
	if mark == nil then
		local sides = {}
		for i = 1, 4 do
			sides[i] = { sprite = nil, left = 0, bottom = 0, right = 0, top = 0, seen = false }
		end
		mark = { sides = sides, color = -1, showing = 0 }
	end
	return mark :: Mark
end

local function hide(self: Ring, side: Side)
	if side.seen then
		side.seen = false
		self.backend:hide(side.sprite)
	end
end

local function give(self: Ring, mark: Mark)
	for _, side in mark.sides do
		hide(self, side)
	end
	table.insert(self.free, mark)
end

local function giveAll(self: Ring)
	for key, mark in self.of do
		-- In no order: they only go off the screen.
		self.of[key] = nil
		give(self, mark)
	end
	self.held = 0
end

-- Lets go of them, for a layer that is over. They are free then, for release.
function ScreenMarks.leave(self: ScreenMarks)
	for _, ring in self.order do
		giveAll(ring)
	end
	table.clear(self.moved)
end

-- Destroys at most so many of the free ones' sprites, as SpriteFrame.release.
function ScreenMarks.release(self: ScreenMarks, most: number): number
	for _, ring in self.order do
		local free = ring.free
		while #free > 0 do
			if most <= 0 then
				return 0
			end
			for _, side in (table.remove(free) :: Mark).sides do
				if side.sprite ~= nil then
					ring.backend:destroy(side.sprite)
					most -= 1
				end
			end
		end
	end
	return math.max(most, 0)
end

function ScreenMarks.begin(self: ScreenMarks)
	self.stepped = false
end

function ScreenMarks.show(self: ScreenMarks, marks: any)
	self.stepped = true
	local sprites = self.sprites :: any
	-- The map's place and its scale, and what it is cut to.
	local m = sprites.transform
	local scaleX, scaleY = m[1], m[5]
	local slidX, slidY = math.round(m[7]), math.round(m[8])
	local overX, overY = m[7] - slidX, m[8] - slidY
	local reachX, reachY = marks.reach * scaleX, marks.reach * scaleY
	local strokeX, strokeY = marks.stroke * scaleX, marks.stroke * scaleY
	local small = marks.cell ~= nil
	if small then
		reachX, strokeX = math.max(1, math.round(reachX)), math.max(1, math.round(strokeX))
		reachY, strokeY = reachX, strokeX
		-- However the map lies on the screen's pixels, they lie so to each other.
		overX, overY = 0, 0
	end
	-- So small a one has no middle that could be seen: it is one object and not four.
	local full = small and (reachX <= FULL or strokeX >= reachX)
	local ring = ringOf(self, if small then reachX else 0)
	local backend, of = ring.backend, ring.of
	backend:lift(sprites.levels:over(nil, "marks"))
	for _, one in self.order do
		one.backend:stack(one == ring, one.backend.order)
	end
	local showing = ring.showing + 1
	ring.showing = showing
	backend:slide(slidX, slidY)
	local clip = if sprites.scissored then sprites.clip else sprites.box
	local least, lowest = clip[1] - slidX, clip[2] - slidY
	local most, highest = clip[3] - slidX, clip[4] - slidY
	local moved, placements, moves = self.moved, self.placements, 0
	local held = ring.held
	for i = 1, marks.count do
		local key = marks.keys[i]
		local x, y = marks.xs[i] * scaleX + overX, marks.ys[i] * scaleY + overY
		if small then
			x, y = math.round(x), math.round(y)
		end
		local left, right, bottom, top = x - reachX, x + reachX, y - reachY, y + reachY
		if left >= most or right <= least or bottom >= highest or top <= lowest then
			continue
		end
		local mark = of[key]
		if mark == nil then
			mark = take(ring)
			of[key] = mark
			held += 1
		end
		mark.showing = showing
		local color = marks.colors[i]
		if mark.color ~= color then
			mark.color = color
			local r, g, b = DrawList.components(color)
			for _, side in mark.sides do
				if side.sprite ~= nil then
					backend:setColor(side.sprite, r / 255, g / 255, b / 255, 1)
				end
			end
		end
		for n, side in mark.sides do
			local x1, y1, x2, y2 = left, bottom, right, top
			-- Of a filled one the first is all of it.
			if n == 1 then
				y2 = if full then top else bottom + strokeY
			elseif n == 2 then
				y1 = top - strokeY
			elseif n == 3 then
				x1 = right - strokeX
			else
				x2 = left + strokeX
			end
			x1, y1, x2, y2 = math.max(x1, least), math.max(y1, lowest), math.min(x2, most), math.min(y2, highest)
			if x1 >= x2 or y1 >= y2 or (full and n > 1) then
				hide(ring, side)
				continue
			end
			-- The backend puts it on whole pixels, and is told of one that is on others.
			local a, b = math.round(x1 + TIE), math.round(y1 + TIE)
			local c, d = math.round(x2 + TIE), math.round(y2 + TIE)
			if side.seen and side.left == a and side.bottom == b and side.right == c and side.top == d then
				continue
			end
			if side.sprite == nil then
				side.sprite = backend:create(LOOK)
				local red, green, blue = DrawList.components(color)
				backend:setColor(side.sprite, red / 255, green / 255, blue / 255, 1)
			end
			side.seen, side.left, side.bottom, side.right, side.top = true, a, b, c, d
			backend:setSize(side.sprite, x2 - x1, y2 - y1)
			local at = moves * 4
			moves += 1
			moved[moves] = side.sprite
			placements[at + 1], placements[at + 2], placements[at + 3], placements[at + 4] =
				(x1 + x2) / 2, (y1 + y2) / 2, 1, 0
		end
	end
	local count = 0
	if held > 0 then
		for key, mark in of do
			-- In no order: they only go off the screen.
			if mark.showing ~= showing then
				of[key] = nil
				give(ring, mark)
			else
				count += 1
			end
		end
	end
	ring.held = count
	backend:move(moved, placements, moves)
	backend:finish()
end

-- Of a pane that was shown.
function ScreenMarks.finish(self: ScreenMarks)
	if not self.stepped then
		for _, ring in self.order do
			giveAll(ring)
		end
	end
end

return ScreenMarks
