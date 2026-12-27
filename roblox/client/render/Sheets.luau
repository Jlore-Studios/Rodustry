--!strict
-- Rodustry: original file (GPL-3.0).
-- Lists that are kept (DrawList.CALL), as baked images on the screen, where one by one their sprites would be thousands of
-- labels: a chunk of the map editor's buildings, and the main menu's floor and walls. A step that has a sheet, the name of
-- what it takes the place of, and an area, the box its sprites are in (left, bottom, right, top), is shown this way.
--
-- An area is cut into cells, an image each, and only those in the view are baked, the nearest to its middle first, as
-- sharp as the zoom has use for (Charts). When the step or the sharpness changes, what was there stays until all that is
-- seen of the new one is ready.
local Assets = require("./Assets")
local Prints = require("./Prints")
local Sources = require("./Sources")

local Sheets = {}
Sheets.__index = Sheets

-- A cell's side, in units. As large as a chunk of the floor's.
local UNITS = 240
-- How sharp an image can be, in pixels to a unit.
local BLUNTEST, SHARPEST = 0.5, 4
-- How many cells to keep the images of, at most, when some are out of the view.
local CELLS = 24
-- How long a frame may go on making them, in seconds.
local BUDGET = 0.01
-- How many sprites to sort into cells before asking how long it took.
local AT_ONCE = 500
-- How many frames after a sheet was last seen its images go.
local KEEP = 120
-- How many frames one that there was no memory for waits until it is tried again.
local AGAIN = 300

type Cell = {
	-- From 0, from the bottom left.
	x: number,
	y: number,
	made: boolean,
	-- The last frame it was in the view, and how far it was from the view's middle then.
	seen: number,
	distance: number,
}

type Sheet = {
	step: any,
	sharp: number,
	left: number,
	top: number,
	wide: number,
	high: number,
	cells: { [number]: Cell },
	-- By cell, the sprites that touch it, once they are sorted.
	sorted: { [number]: { number } }?,
	-- Whether any cell of it was made, or is being made.
	begun: boolean,
}

type Record = {
	now: Sheet,
	-- What shows until now is whole.
	last: Sheet?,
	-- Whether it can't be baked, and the frame to try again, if that may help.
	failed: boolean,
	again: number?,
	-- Whether it is tried again: its sprites show until all that is seen of it is made.
	retried: boolean,
	seen: number,
}

export type Sheets = typeof(setmetatable(
	{} :: {
		assets: Assets.Assets,
		version: number,
		prints: Prints.Prints,
		pause: (() -> ())?,
		records: { [string]: Record },
		-- Their names, in the order they came.
		names: { string },
		frame: number,
		-- What the last see gave: a picture, its middle and its size, one after another.
		placed: { any },
		-- Whether a cell is being made, which can take frames, and since when.
		busy: boolean,
		began: number,
	},
	Sheets
))

-- pause lets a frame go by (task.wait). room: another's, to share it.
function Sheets.new(assets: Assets.Assets, sources: Sources.Sources, pause: (() -> ())?, room: Prints.Room?): Sheets
	return setmetatable({
		assets = assets,
		version = assets.version,
		prints = Prints.new(assets, sources, room or Prints.room(), pause),
		pause = pause,
		records = {},
		names = {},
		frame = 0,
		placed = {},
		busy = false,
		began = 0,
	}, Sheets)
end

local function newSheet(step: any, sharp: number): Sheet
	local left, bottom, right, top = table.unpack(step.area)
	return {
		step = step,
		sharp = sharp,
		left = left,
		top = top,
		wide = math.max(1, math.ceil((right - left) / UNITS)),
		high = math.max(1, math.ceil((top - bottom) / UNITS)),
		cells = {},
		sorted = nil,
		begun = false,
	}
end

local function dropSheet(self: Sheets, sheet: Sheet?)
	if sheet ~= nil then
		for _, cell in sheet.cells do
			self.prints:drop(cell)
		end
		table.clear(sheet.cells)
	end
end

-- The cells of a sheet that a box of the world touches: the first and the last across and down, from 0 at the top left.
local function range(sheet: Sheet, view: { number }): (number, number, number, number)
	return math.max(0, (view[1] - sheet.left) // UNITS),
		math.min(sheet.wide - 1, math.ceil((view[3] - sheet.left) / UNITS) - 1),
		math.max(0, (sheet.top - view[4]) // UNITS),
		math.min(sheet.high - 1, math.ceil((sheet.top - view[2]) / UNITS) - 1)
end

-- Notes which cells are in the view. Whether all of them are made.
local function look(self: Sheets, sheet: Sheet, view: { number }): boolean
	local whole = true
	local x1, x2, y1, y2 = range(sheet, view)
	local middleX, middleY = (view[1] + view[3]) / 2, (view[2] + view[4]) / 2
	for y = y1, y2 do
		for x = x1, x2 do
			local index = y * sheet.wide + x
			local cell = sheet.cells[index]
			if cell == nil then
				cell = { x = x, y = y, made = false, seen = -1, distance = 0 }
				sheet.cells[index] = cell
			end
			cell.seen = self.frame
			local dx = sheet.left + (x + 0.5) * UNITS - middleX
			local dy = sheet.top - (y + 0.5) * UNITS - middleY
			cell.distance = dx * dx + dy * dy
			whole = whole and cell.made
		end
	end
	return whole
end

-- Shows what there is of a sheet in the view.
local function place(self: Sheets, sheet: Sheet, view: { number }, transform: { number })
	local across, up, moveX, moveY = transform[1], transform[5], transform[7], transform[8]
	local placed = self.placed
	local x1, x2, y1, y2 = range(sheet, view)
	for y = y1, y2 do
		for x = x1, x2 do
			local cell = sheet.cells[y * sheet.wide + x]
			local picture = if cell ~= nil then self.prints:get(cell) else nil
			if picture ~= nil then
				local at = #placed
				placed[at + 1] = picture
				placed[at + 2] = (sheet.left + (x + 0.5) * UNITS) * across + moveX
				placed[at + 3] = (sheet.top - (y + 0.5) * UNITS) * up + moveY
				placed[at + 4], placed[at + 5] = UNITS * across, UNITS * up
			end
		end
	end
end

-- SpriteFrame's Sheets.see: a step that has a sheet, through a transform, in a box of the list's units.
function Sheets.see(self: Sheets, step: any, transform: { number }, box: { number }): (boolean, { any })
	local placed = self.placed
	table.clear(placed)
	local across, up = transform[1], transform[5]
	-- One that turns or mirrors it, which nothing upstream does, gets its sprites.
	if transform[2] ~= 0 or transform[4] ~= 0 or not (across > 0 and up > 0) then
		return false, placed
	end
	local sharp = BLUNTEST
	while sharp < math.max(across, up) and sharp < SHARPEST do
		sharp *= 2
	end
	local view = {
		(box[1] - transform[7]) / across,
		(box[2] - transform[8]) / up,
		(box[3] - transform[7]) / across,
		(box[4] - transform[8]) / up,
	}

	local record = self.records[step.sheet]
	if record == nil then
		record =
			{ now = newSheet(step, sharp), last = nil, failed = false, again = nil, retried = false, seen = self.frame }
		self.records[step.sheet] = record
		table.insert(self.names, step.sheet)
	end
	record.seen = self.frame
	if record.failed then
		if record.again == nil or self.frame < record.again then
			return false, placed
		end
		record.failed, record.again, record.retried = false, nil, true
		record.now = newSheet(step, sharp)
	end
	local now = record.now
	local whole = look(self, now, view)
	if now.step ~= step or now.sharp ~= sharp then
		-- One that is on the way is finished first, or a stroke that changes the step each frame would show nothing new
		-- until its end.
		if whole or not now.begun then
			if now.begun then
				dropSheet(self, record.last)
				record.last = now
			end
			now = newSheet(step, sharp)
			record.now = now
			whole = look(self, now, view)
		end
	end
	if whole and record.last ~= nil then
		dropSheet(self, record.last)
		record.last = nil
	end
	if record.retried and not whole then
		return false, placed
	end
	record.retried = false
	place(self, record.last or now, view, transform)
	return true, placed
end

-- Sorts a sheet's sprites into the cells they touch. False if it draws something else, or in a way that images can't.
local function sort(sheet: Sheet, pause: () -> ()): boolean
	local list = sheet.step.list
	if list.packed ~= nil then
		list = list:open()
	end
	local sorted: { [number]: { number } } = {}
	for i = 0, list.count - 1 do
		if i % AT_ONCE == AT_ONCE - 1 then
			pause()
		end
		if list:kind(i) ~= list.SPRITE then
			return false
		end
		local texture = list:source(i)
		if texture == nil or texture.name == "white" or bit32.rshift(list:mixColor(i), 24) ~= 0 then
			return false
		end
		local x, y, width, height, rotation = list:rect(i)
		local reachX, reachY = math.abs(width) / 2, math.abs(height) / 2
		if rotation % 180 ~= 0 then
			local reach = math.sqrt(reachX * reachX + reachY * reachY)
			reachX, reachY = reach, reach
		end
		-- One that only comes up to a cell's edge has no pixel in it.
		for row = math.max(0, (sheet.top - y - reachY) // UNITS), math.min(sheet.high - 1, math.ceil((sheet.top - y + reachY) / UNITS) - 1) do
			for column = math.max(0, (x - reachX - sheet.left) // UNITS), math.min(sheet.wide - 1, math.ceil((x + reachX - sheet.left) / UNITS) - 1) do
				local index = row * sheet.wide + column
				local cell = sorted[index]
				if cell == nil then
					cell = {}
					sorted[index] = cell
				end
				table.insert(cell, i)
			end
		end
	end
	sheet.sorted = sorted
	return true
end

local function make(self: Sheets, record: Record, sheet: Sheet, cell: Cell)
	local function pause()
		local wait = self.pause
		if wait ~= nil and os.clock() - self.began > BUDGET then
			wait()
			self.began = os.clock()
		end
	end
	sheet.begun = true
	local ok, lost = true, false
	if sheet.sorted == nil then
		lost = not sort(sheet, pause)
	end
	local sprites = if sheet.sorted ~= nil then sheet.sorted[cell.y * sheet.wide + cell.x] else nil
	if sprites ~= nil then
		ok, lost = self.prints:bake(
			cell,
			{ sheet.step.list },
			sheet.left + cell.x * UNITS,
			sheet.top - cell.y * UNITS,
			UNITS,
			sheet.sharp,
			pause,
			sprites
		)
	end
	if sheet.cells[cell.y * sheet.wide + cell.x] ~= cell then
		-- It went meanwhile.
		self.prints:drop(cell)
		return
	end
	cell.made = true
	if not ok or lost then
		record.failed = true
		record.again = if ok then nil else self.frame + AGAIN
		dropSheet(self, record.now)
		dropSheet(self, record.last)
		record.last = nil
	end
end

local function forget(self: Sheets, name: string)
	local record = self.records[name]
	self.records[name] = nil
	dropSheet(self, record.now)
	dropSheet(self, record.last)
end

-- The images over the limit go, the ones seen the longest ago first, but none that is in the view.
local function trim(self: Sheets)
	local spare: { { sheet: Sheet, index: number, seen: number } } = {}
	local count = 0
	for _, name in self.names do
		local sheet = self.records[name].now
		for index, cell in sheet.cells do
			if cell.made then
				count += 1
				if cell.seen < self.frame then
					table.insert(spare, { sheet = sheet, index = index, seen = cell.seen })
				end
			end
		end
	end
	if count <= CELLS or #spare == 0 then
		return
	end
	table.sort(spare, function(a, b): boolean
		if a.seen ~= b.seen then
			return a.seen < b.seen
		end
		return a.index < b.index
	end)
	for n = 1, math.min(count - CELLS, #spare) do
		local cells, index = spare[n].sheet.cells, spare[n].index
		self.prints:drop(cells[index])
		cells[index] = nil :: any
	end
end

-- The nearest cell that was seen in this frame and isn't made.
local function due(self: Sheets): (Record?, Sheet?, Cell?)
	local record: Record?, sheet: Sheet?, nearest: Cell? = nil, nil, nil
	for _, name in self.names do
		local one = self.records[name]
		if one.seen ~= self.frame or one.failed then
			continue
		end
		for _, cell in one.now.cells do
			if
				not cell.made
				and cell.seen == self.frame
				and (
					nearest == nil
					or cell.distance < nearest.distance
					-- No two of a sheet are both as far and at the same place.
					or (
						cell.distance == nearest.distance
						and one.now == sheet
						and (cell.y < nearest.y or (cell.y == nearest.y and cell.x < nearest.x))
					)
				)
			then
				record, sheet, nearest = one, one.now, cell
			end
		end
	end
	return record, sheet, nearest
end

-- Ends a frame of the screen's. later: something else is being made, which comes first.
function Sheets.finish(self: Sheets, later: boolean?)
	self.prints:sweep()
	if self.version ~= self.assets.version then
		-- What was made without an image may have one now.
		self.version = self.assets.version
		self.prints.sources:retry()
		for _, name in self.names do
			forget(self, name)
		end
		table.clear(self.names)
	end
	for n = #self.names, 1, -1 do
		if self.frame - self.records[self.names[n]].seen >= KEEP then
			forget(self, self.names[n])
			table.remove(self.names, n)
		end
	end
	if not self.busy and not later then
		self.began = os.clock()
		while not self.busy do
			local record, sheet, cell = due(self)
			if record == nil or sheet == nil or cell == nil then
				break
			end
			self.busy = true
			coroutine.wrap(function()
				local ok, why: any = pcall(make, self, record, sheet, cell)
				self.busy = false
				if not ok then
					record.failed = true
					error(why, 0)
				end
			end)()
			if os.clock() - self.began > BUDGET then
				break
			end
		end
	end
	trim(self)
	self.frame += 1
end

return Sheets
