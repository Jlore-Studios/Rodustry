--!strict
-- Rodustry: original file (GPL-3.0).
-- Shows a draw list (src/view/DrawList) through a backend. A draw list says what one frame draws, from nothing; a
-- backend's sprites stay until they are changed. So each frame, every command takes a sprite of its look that an
-- earlier frame made, and the backend hears only of what differs from that frame.
--
-- What it can't show the way upstream's shader does:
--   - A mix color turns the tint toward it, where upstream turns the pixel toward it.
--   - Additive blending draws as normal blending.
--   - A quad's four colors become their average, and a quad of a texture that isn't a rectangle shows no texture.
--   - Steps (projection, transform, stencil, blit, call) go to onStep, which a renderer may handle.
local Backend = require("./Backend")
local Levels = require("./Levels")
local Shapes = require("./Shapes")

local SpriteFrame = {}
SpriteFrame.__index = SpriteFrame

-- A sprite, and what the backend was last told about it.
type Slot = {
	sprite: Backend.Sprite,
	shown: boolean,
	x: number,
	y: number,
	level: number,
	rotation: number,
	width: number,
	height: number,
	flipX: boolean,
	flipY: boolean,
	color: number,
	alpha: number,
}

-- The sprites of one look: the first `used` show this frame, and `last` did in the frame before.
type Pool = { look: Backend.Look, slots: { Slot }, used: number, last: number, idle: number }

export type SpriteFrame = typeof(setmetatable(
	{} :: {
		backend: Backend.Backend,
		levels: Levels.Levels,
		pools: { [string]: Pool },
		-- The pools in the order they were made, so that nothing depends on a hash table's order.
		order: { Pool },
		moved: { Backend.Sprite },
		placements: { number },
		moves: number,
		triangles: { Shapes.RightTriangle },
		onStep: ((list: any, index: number) -> ())?,
		-- How many frames a pool keeps sprites it doesn't use.
		keep: number,
	},
	SpriteFrame
))

-- Differences smaller than these aren't sent: a hundredth of a pixel, at 32 pixels to a tile.
local STILL = 0.0025
local STILL_TURN = 0.01

function SpriteFrame.new(backend: Backend.Backend): SpriteFrame
	return setmetatable({
		backend = backend,
		levels = Levels.new(),
		pools = {},
		order = {},
		moved = {},
		placements = {},
		moves = 0,
		triangles = {},
		onStep = nil :: ((list: any, index: number) -> ())?,
		keep = 600,
	}, SpriteFrame)
end

local function poolOf(
	self: SpriteFrame,
	key: string,
	kind: "image" | "rect" | "triangle",
	image: string?,
	u: number,
	v: number,
	u2: number,
	v2: number
): Pool
	local pool = self.pools[key]
	if pool == nil then
		pool = {
			look = { kind = kind, image = image, u = u, v = v, u2 = u2, v2 = v2 },
			slots = {},
			used = 0,
			last = 0,
			idle = 0,
		}
		self.pools[key] = pool
		table.insert(self.order, pool)
	end
	return pool
end

-- The pool of an image between texture coordinates. The one white pixel is a plain rectangle.
local function imagePool(self: SpriteFrame, image: string, u: number, v: number, u2: number, v2: number): Pool
	if image == "white" then
		return poolOf(self, "\0rect", "rect", nil, 0, 0, 1, 1)
	end
	local key = if u == 0 and v == 0 and u2 == 1 and v2 == 1 then image else `{image}\0{u}\0{v}\0{u2}\0{v2}`
	return poolOf(self, key, "image", image, u, v, u2, v2)
end

-- Puts a sprite of a look on the screen, reusing the one that was as far down the pool in the last frame.
local function show(
	self: SpriteFrame,
	pool: Pool,
	x: number,
	y: number,
	level: number,
	rotation: number,
	width: number,
	height: number,
	flipX: boolean,
	flipY: boolean,
	color: number,
	alpha: number
)
	local backend = self.backend
	local used = pool.used + 1
	pool.used = used
	local slot = pool.slots[used]
	if slot == nil then
		slot = {
			sprite = backend:create(pool.look),
			shown = false,
			x = 0,
			y = 0,
			level = 0,
			rotation = 0,
			width = -1,
			height = -1,
			flipX = false,
			flipY = false,
			color = -1,
			alpha = -1,
		}
		pool.slots[used] = slot
	end
	if math.abs(slot.width - width) > STILL or math.abs(slot.height - height) > STILL then
		slot.width, slot.height = width, height
		backend:setSize(slot.sprite, width, height)
	end
	if slot.flipX ~= flipX or slot.flipY ~= flipY then
		slot.flipX, slot.flipY = flipX, flipY
		backend:setFlip(slot.sprite, flipX, flipY)
	end
	if slot.color ~= color or slot.alpha ~= alpha then
		slot.color, slot.alpha = color, alpha
		backend:setColor(
			slot.sprite,
			bit32.extract(color, 0, 8) / 255,
			bit32.extract(color, 8, 8) / 255,
			bit32.extract(color, 16, 8) / 255,
			alpha
		)
	end
	if
		not slot.shown
		or slot.level ~= level
		or math.abs(slot.x - x) > STILL
		or math.abs(slot.y - y) > STILL
		or math.abs(slot.rotation - rotation) > STILL_TURN
	then
		slot.shown = true
		slot.x, slot.y, slot.level, slot.rotation = x, y, level, rotation
		local moves = self.moves
		self.moved[moves + 1] = slot.sprite
		local at = moves * 4
		local placements = self.placements
		placements[at + 1], placements[at + 2], placements[at + 3], placements[at + 4] = x, y, level, rotation
		self.moves = moves + 1
	end
end

-- A color's red, green and blue as one number, tinted toward a mix color, and its alpha.
local function tint(list: any, color: number, mix: number): (number, number)
	local r, g, b, a = list.components(color)
	local mr, mg, mb, ma = list.components(mix)
	if ma > 0 then
		local t = ma / 255
		r *= 1 + (mr / 255 - 1) * t
		g *= 1 + (mg / 255 - 1) * t
		b *= 1 + (mb / 255 - 1) * t
	end
	local packed = bit32.bor(math.round(r), bit32.lshift(math.round(g), 8), bit32.lshift(math.round(b), 16))
	return packed, math.min(1, a / 255)
end

local function finite(a: number, b: number, c: number, d: number, e: number): boolean
	return (a + b + c + d + e) * 0 == 0
end

-- A texture's name: the error sprite's for a region without a texture, or a texture without a name.
local function nameOf(texture: any): string
	return if texture == nil or texture.name == nil then "error" else texture.name
end

-- Shows a finished draw list: what lies in the box from (left, bottom) to (right, top), in world units.
function SpriteFrame.show(self: SpriteFrame, list: any, left: number, bottom: number, right: number, top: number)
	local levels = self.levels
	levels:clear()
	self.moves = 0
	for _, pool in self.order do
		pool.last = pool.used
		pool.used = 0
	end

	local function outside(x: number, y: number, width: number, height: number): boolean
		-- Turned any way, a box stays within half its diagonal.
		local reach = math.sqrt(width * width + height * height) / 2
		return x + reach < left or x - reach > right or y + reach < bottom or y - reach > top
	end

	local SPRITE, QUAD = list.SPRITE, list.QUAD
	for i = 0, list.count - 1 do
		local kind = list:kind(i)
		if kind == SPRITE then
			local x, y, width, height, rotation = list:rect(i)
			if
				not finite(x, y, width, height, rotation)
				or width == 0
				or height == 0
				or outside(x, y, width, height)
			then
				continue
			end
			local color, alpha = tint(list, list:color(i), list:mixColor(i))
			if alpha <= 0 then
				continue
			end
			local image = nameOf(list:source(i))
			-- A region that runs backwards over its texture is a flipped one.
			local u, v, u2, v2 = list:uv(i)
			local flipX, flipY = (width < 0) ~= (u2 < u), (height < 0) ~= (v2 < v)
			if image == "white" then
				flipX, flipY = false, false
			end
			local pool = imagePool(self, image, math.min(u, u2), math.min(v, v2), math.max(u, u2), math.max(v, v2))
			width, height = math.abs(width), math.abs(height)
			local level = levels:place(x, y, width, height, rotation)
			show(self, pool, x, y, level, rotation % 360, width, height, flipX, flipY, color, alpha)
		elseif kind == QUAD then
			self:quad(list, i, outside)
		elseif self.onStep ~= nil then
			self.onStep(list, i)
		end
	end

	-- What the last frame showed and this one doesn't.
	local backend = self.backend
	for _, pool in self.order do
		for n = pool.used + 1, pool.last do
			local slot = pool.slots[n]
			slot.shown = false
			backend:hide(slot.sprite)
		end
		if #pool.slots > pool.used then
			pool.idle += 1
			if pool.idle > self.keep then
				pool.idle = 0
				for n = #pool.slots, pool.used + 1, -1 do
					backend:destroy(pool.slots[n].sprite)
					pool.slots[n] = nil
				end
			end
		else
			pool.idle = 0
		end
	end

	if self.moves > 0 then
		backend:move(self.moved, self.placements, self.moves)
	end
end

function SpriteFrame.quad(self: SpriteFrame, list: any, i: number, outside: (number, number, number, number) -> boolean)
	local x1, y1, c1, u1, v1 = list:corner(i, 0)
	local x2, y2, c2 = list:corner(i, 1)
	local x3, y3, c3, u3, v3 = list:corner(i, 2)
	local x4, y4, c4 = list:corner(i, 3)
	if not finite(x1, x2, x3, x4, 0) or not finite(y1, y2, y3, y4, 0) then
		return
	end
	local minX, maxX = math.min(x1, x2, x3, x4), math.max(x1, x2, x3, x4)
	local minY, maxY = math.min(y1, y2, y3, y4), math.max(y1, y2, y3, y4)
	local centerX, centerY = (minX + maxX) / 2, (minY + maxY) / 2
	if outside(centerX, centerY, maxX - minX, maxY - minY) then
		return
	end

	local color, alpha = tint(list, c1, list:mixColor(i))
	if c2 ~= c1 or c3 ~= c1 or c4 ~= c1 then
		-- The average of the four, each weighed by its alpha, so that a clear corner gives no color.
		local r, g, b, sum = 0, 0, 0, 0
		for _, c in { c1, c2, c3, c4 } do
			local tinted, a = tint(list, c, list:mixColor(i))
			r += bit32.extract(tinted, 0, 8) * a
			g += bit32.extract(tinted, 8, 8) * a
			b += bit32.extract(tinted, 16, 8) * a
			sum += a
		end
		if sum > 0 then
			color = bit32.bor(
				math.round(r / sum),
				bit32.lshift(math.round(g / sum), 8),
				bit32.lshift(math.round(b / sum), 16)
			)
		end
		alpha = sum / 4
	end
	if alpha <= 0 then
		return
	end

	local rect = Shapes.rect(x1, y1, x2, y2, x3, y3, x4, y4)
	if rect ~= nil then
		local image = nameOf(list:source(i))
		local pool: Pool
		local flipX, flipY = false, false
		-- Texture coordinates that span nothing show one color: the texture isn't seen.
		if u1 == u3 or v1 == v3 then
			pool = imagePool(self, "white", 0, 0, 1, 1)
		else
			pool = imagePool(self, image, math.min(u1, u3), math.min(v1, v3), math.max(u1, u3), math.max(v1, v3))
			if image ~= "white" then
				-- The first corner is the bottom left, where v is the larger of the two.
				flipX, flipY = u3 < u1, rect.flipped ~= (v1 < v3)
			end
		end
		local level = self.levels:place(rect.x, rect.y, rect.width, rect.height, rect.rotation)
		show(
			self,
			pool,
			rect.x,
			rect.y,
			level,
			rect.rotation % 360,
			rect.width,
			rect.height,
			flipX,
			flipY,
			color,
			alpha
		)
		return
	end

	-- One level for all of its triangles, which don't cover each other.
	local triangles = self.triangles
	table.clear(triangles)
	Shapes.quad(triangles, x1, y1, x2, y2, x3, y3, x4, y4)
	if #triangles == 0 then
		return
	end
	local level = self.levels:place(centerX, centerY, maxX - minX, maxY - minY, 0)
	local pool = poolOf(self, "\0triangle", "triangle", nil, 0, 0, 1, 1)
	for _, t in triangles do
		show(self, pool, t.x, t.y, level, t.rotation % 360, t.width, t.height, false, t.flipped, color, alpha)
	end
end

-- Destroys every sprite.
function SpriteFrame.destroy(self: SpriteFrame)
	for _, pool in self.order do
		for _, slot in pool.slots do
			self.backend:destroy(slot.sprite)
		end
	end
	table.clear(self.pools)
	table.clear(self.order)
end

return SpriteFrame
