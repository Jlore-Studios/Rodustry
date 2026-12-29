--!strict
-- Rodustry: original file (GPL-3.0).
-- The pixels of sprites, to draw them into images made as the game runs: each part of a sprite that is asked for, as an
-- EditableImage of its own, read once.
--
--   sources:get(name, u, v, u2, v2, others)   the pixels, or nil if they can't be had. Yields the first time.
--                                             u2 below u gives them mirrored left to right, and v2 below v top to
--                                             bottom: Roblox doesn't say that it draws an image by a scale below 0.
--                                             others() gives what else the caller will ask for, which is then read too.
--   sources:tinted(name, u, v, u2, v2, r, g, b, a, others)    the same in a color
--   sources:ask(name, u, v, u2, v2, done)     calls done(pixels) now if they are here, or once they are. Never yields.
--   sources:fresh(name, u, v, u2, v2)         the pixels as the caller's own, to change (repaint). Yields.
--
-- An EditableImage can only load images whose owner owns the experience too. One that can't be read is told once in the
-- output, and is nil from then on. So is a sprite without an image, which isn't told.
--
-- A page of sprites is read once for all who wait for a part of it, and the last one stays for who comes next: what is
-- asked for together is on a few, and a page's pixels take megabytes. Reading one takes Roblox some frames. So who will ask for
-- many parts says so (others): then the pages are read side by side, and each once, where one after another would have the same
-- ones read again and again.
local AssetService = game:GetService("AssetService")

local Assets = require("./Assets")
local Editable = require("./Editable")

local Sources = {}
Sources.__index = Sources

-- How many colored parts to keep.
local TINTS = 256

-- How many pages to read side by side.
local TOGETHER = 6

type Known = { pixels: EditableImage? }

-- A part of a sprite: its name and coordinates, as get has them.
export type Part = { name: string, u: number, v: number, u2: number, v2: number }

export type Sources = typeof(setmetatable(
	{} :: {
		assets: Assets.Assets,
		-- By name and coordinates: the pixels, or none when they can't be had, and the ones who wait for them.
		known: { [string]: Known },
		waiting: { [string]: { thread } },
		-- The last page that was read, and by image, the ones who wait for a page.
		page: { image: string, pixels: EditableImage }?,
		reading: { [string]: { thread } },
		-- What tinted made.
		tints: { [string]: EditableImage },
		tintCount: number,
	},
	Sources
))

function Sources.new(assets: Assets.Assets): Sources
	return setmetatable({
		assets = assets,
		known = {},
		waiting = {},
		page = nil :: { image: string, pixels: EditableImage }?,
		reading = {},
		tints = {},
		tintCount = 0,
	}, Sources)
end

-- An image of its own with the pixels of a box of another, mirrored if asked. Nil if there is no memory for one.
function Sources.copy(
	from: EditableImage,
	corner: Vector2,
	size: Vector2,
	across: boolean,
	down: boolean
): EditableImage?
	local made = Editable.new(size.X, size.Y)
	if made == nil then
		return nil
	end
	local pixels = from:ReadPixelsBuffer(corner, size)
	if across or down then
		local columns, rows = size.X, size.Y
		local turned = buffer.create(columns * rows * 4)
		for row = 0, rows - 1 do
			local other = if down then rows - 1 - row else row
			for column = 0, columns - 1 do
				local pixel = if across then columns - 1 - column else column
				local value = buffer.readu32(pixels, (other * columns + pixel) * 4)
				buffer.writeu32(turned, (row * columns + column) * 4, value)
			end
		end
		pixels = turned
	end
	made:WritePixelsBuffer(Vector2.zero, size, pixels)
	return made
end

local function read(name: string, image: string): EditableImage?
	if Editable.refused() then
		return nil
	end
	local ok, whole = pcall(function()
		return AssetService:CreateEditableImageAsync(Content.fromUri(image))
	end)
	if not ok or whole == nil then
		warn(`Rodustry: can't read the image of {name}: {whole}`)
		return nil
	end
	return whole
end

-- A page's pixels, which are there until the caller yields.
local function pageOf(self: Sources, name: string, image: string): EditableImage?
	while true do
		local page = self.page
		if page ~= nil and page.image == image then
			return page.pixels
		end
		local readers = self.reading[image]
		if readers ~= nil then
			table.insert(readers, coroutine.running())
			if not coroutine.yield() then
				return nil
			end
		else
			readers = {}
			self.reading[image] = readers
			local pixels = read(name, image)
			self.reading[image] = nil
			if pixels ~= nil then
				if self.page ~= nil then
					self.page.pixels:Destroy()
				end
				self.page = { image = image, pixels = pixels }
			end
			for _, thread in readers do
				task.spawn(thread, pixels ~= nil)
			end
			if pixels == nil then
				return nil
			end
		end
		-- One who goes on before this one can have read another page. Then this one is read again.
	end
end

local function load(self: Sources, name: string, u: number, v: number, u2: number, v2: number): EditableImage?
	local asset = self.assets:get(name)
	if asset == nil then
		return nil
	end
	if asset.left ~= nil and asset.top ~= nil then
		local page = pageOf(self, name, asset.image)
		if page == nil then
			return nil
		end
		local wide, tall = asset.width, asset.height
		local from = Vector2.new(math.round(math.min(u, u2) * wide), math.round(math.min(v, v2) * tall))
		local to = Vector2.new(math.round(math.max(u, u2) * wide), math.round(math.max(v, v2) * tall))
		return Sources.copy(page, Vector2.new(asset.left, asset.top) + from, to - from, u2 < u, v2 < v)
	end
	local whole = read(name, asset.image)
	if whole == nil then
		return nil
	end
	local size = whole.Size
	local corner = Vector2.new(math.round(math.min(u, u2) * size.X), math.round(math.min(v, v2) * size.Y))
	local far = Vector2.new(math.round(math.max(u, u2) * size.X), math.round(math.max(v, v2) * size.Y))
	if corner == Vector2.zero and far == size and u <= u2 and v <= v2 then
		return whole
	end
	local part = Sources.copy(whole, corner, far - corner, u2 < u, v2 < v)
	whole:Destroy()
	return part
end

local function keyOf(name: string, u: number, v: number, u2: number, v2: number): string
	return `{name}\0{u}\0{v}\0{u2}\0{v2}`
end

-- Has all of these parts here, but for those that can't be had. Yields until they are.
function Sources.prepare(self: Sources, parts: { Part })
	local images: { { Part } } = {}
	local byImage: { [string]: { Part } } = {}
	local seen: { [string]: boolean } = {}
	for _, part in parts do
		local key = keyOf(part.name, part.u, part.v, part.u2, part.v2)
		local asset = self.assets:get(part.name)
		if asset == nil or seen[key] or self.known[key] ~= nil then
			continue
		end
		seen[key] = true
		-- An image of a sprite's own isn't kept for the next part of it.
		local known = if asset.left ~= nil then byImage[asset.image] else nil
		local on: { Part } = known or {}
		if known == nil then
			byImage[asset.image] = on
			table.insert(images, on)
		end
		table.insert(on, part)
	end
	local next, left = 0, math.min(TOGETHER, #images)
	local caller, waits = coroutine.running(), false
	for _ = 1, left do
		task.spawn(function()
			while next < #images do
				next += 1
				-- After the first, the page is here for the rest.
				for _, part in images[next] do
					self:get(part.name, part.u, part.v, part.u2, part.v2)
				end
			end
			left -= 1
			if left == 0 and waits then
				task.spawn(caller)
			end
		end)
	end
	if left > 0 then
		waits = true
		coroutine.yield()
	end
end

function Sources.get(
	self: Sources,
	name: string,
	u: number,
	v: number,
	u2: number,
	v2: number,
	others: (() -> { Part })?
): EditableImage?
	local key = keyOf(name, u, v, u2, v2)
	local known = self.known[key]
	if known == nil and others ~= nil then
		self:prepare(others())
		known = self.known[key]
	end
	if known == nil then
		local waiting = self.waiting[key]
		if waiting ~= nil then
			-- Another reads it now.
			table.insert(waiting, coroutine.running())
			coroutine.yield()
			return self.known[key].pixels
		end
		waiting = {}
		self.waiting[key] = waiting
		-- Others may wait for it by now, and would for good.
		local ok, pixels: any = pcall(load, self, name, u, v, u2, v2)
		if not ok then
			warn(`Rodustry: can't read a part of {name}: {pixels}`)
		end
		known = { pixels = if ok then pixels else nil }
		self.known[key] = known
		self.waiting[key] = nil
		for _, thread in waiting do
			task.spawn(thread)
		end
	end
	return known.pixels
end

function Sources.fresh(self: Sources, name: string, u: number, v: number, u2: number, v2: number): EditableImage?
	local known = self.known[keyOf(name, u, v, u2, v2)]
	if known ~= nil and known.pixels ~= nil then
		return Sources.copy(known.pixels, Vector2.zero, known.pixels.Size, false, false)
	end
	return load(self, name, u, v, u2, v2)
end

-- Changes an image's pixels, each a number with red in its lowest 8 bits, then green, blue and alpha.
function Sources.repaint(image: EditableImage, change: (pixel: number) -> number)
	local size = image.Size
	local pixels = image:ReadPixelsBuffer(Vector2.zero, size)
	for at = 0, buffer.len(pixels) - 4, 4 do
		buffer.writeu32(pixels, at, change(buffer.readu32(pixels, at)))
	end
	image:WritePixelsBuffer(Vector2.zero, size, pixels)
end

-- What get gives, in a color, whose parts are from 0 to 255. Yields as that does.
function Sources.tinted(
	self: Sources,
	name: string,
	u: number,
	v: number,
	u2: number,
	v2: number,
	red: number,
	green: number,
	blue: number,
	alpha: number,
	others: (() -> { Part })?
): EditableImage?
	local plain = self:get(name, u, v, u2, v2, others)
	if plain == nil then
		return nil
	end
	local key = `{name}\0{u}\0{v}\0{u2}\0{v2}\0{red}\0{green}\0{blue}\0{alpha}`
	local known: EditableImage? = self.tints[key]
	if known ~= nil then
		return known
	end
	if self.tintCount >= TINTS then
		-- A map can have any number of colors. Who has one now has drawn it before this can be called again.
		for _, image in self.tints do
			image:Destroy()
		end
		table.clear(self.tints)
		self.tintCount = 0
	end
	local made = self:fresh(name, u, v, u2, v2)
	if made == nil then
		return plain
	end
	Sources.repaint(made, function(pixel: number): number
		return bit32.bor(
			math.round(bit32.band(pixel, 0xff) * red / 255),
			bit32.lshift(math.round(bit32.extract(pixel, 8, 8) * green / 255), 8),
			bit32.lshift(math.round(bit32.extract(pixel, 16, 8) * blue / 255), 16),
			bit32.lshift(math.round(bit32.rshift(pixel, 24) * alpha / 255), 24)
		)
	end)
	self.tints[key] = made
	self.tintCount += 1
	return made
end

function Sources.ask(
	self: Sources,
	name: string,
	u: number,
	v: number,
	u2: number,
	v2: number,
	done: (EditableImage?) -> ()
)
	local known = self.known[keyOf(name, u, v, u2, v2)]
	if known ~= nil then
		done(known.pixels)
		return
	end
	task.spawn(function()
		done(self:get(name, u, v, u2, v2))
	end)
end

-- What couldn't be had is looked for again: there are more images now.
function Sources.retry(self: Sources)
	for key, known in self.known do
		if known.pixels == nil then
			self.known[key] = nil
		end
	end
end

return Sources
