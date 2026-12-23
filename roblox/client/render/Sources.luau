--!strict
-- Rodustry: original file (GPL-3.0).
-- The pixels of sprites, to draw them into images made as the game runs: each part of a sprite that is asked for, as an
-- EditableImage of its own, read once.
--
--   sources:get(name, u, v, u2, v2)           the pixels, or nil if they can't be had. Yields the first time.
--                                             u2 below u gives them mirrored left to right, and v2 below v top to
--                                             bottom: Roblox doesn't say that it draws an image by a scale below 0.
--   sources:ask(name, u, v, u2, v2, done)     calls done(pixels) now if they are here, or once they are. Never yields.
--
-- An EditableImage can only load images whose owner owns the experience too. One that can't be read is told once in the
-- output, and is nil from then on. So is a sprite without an image, which isn't told.
local AssetService = game:GetService("AssetService")

local Assets = require("./Assets")

local Sources = {}
Sources.__index = Sources

type Known = { pixels: EditableImage? }

export type Sources = typeof(setmetatable(
	{} :: {
		assets: Assets.Assets,
		-- By name and coordinates: the pixels, or none when they can't be had, and the ones who wait for them.
		known: { [string]: Known },
		waiting: { [string]: { thread } },
	},
	Sources
))

function Sources.new(assets: Assets.Assets): Sources
	return setmetatable({
		assets = assets,
		known = {},
		waiting = {},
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
	local ok, made = pcall(function()
		return AssetService:CreateEditableImage({ Size = size })
	end)
	if not ok or made == nil then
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

local function load(self: Sources, name: string, u: number, v: number, u2: number, v2: number): EditableImage?
	local asset = self.assets:get(name)
	if asset == nil then
		return nil
	end
	local ok, whole = pcall(function()
		return AssetService:CreateEditableImageAsync(Content.fromUri(asset.image))
	end)
	if not ok or whole == nil then
		warn(`Rodustry: can't read the image of {name}: {whole}`)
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

function Sources.get(self: Sources, name: string, u: number, v: number, u2: number, v2: number): EditableImage?
	local key = `{name}\0{u}\0{v}\0{u2}\0{v2}`
	local known = self.known[key]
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
		known = { pixels = load(self, name, u, v, u2, v2) }
		self.known[key] = known
		self.waiting[key] = nil
		for _, thread in waiting do
			task.spawn(thread)
		end
	end
	return known.pixels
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
	local known = self.known[`{name}\0{u}\0{v}\0{u2}\0{v2}`]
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
