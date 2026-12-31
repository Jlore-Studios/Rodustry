--!strict
-- Rodustry: original file (GPL-3.0).
-- Which part shows what, as the world has it (SpriteFrame.sized). Roblox shows where a part is at once, and how large it is a picture later
-- when much changes: a part that was another triangle in the last picture is seen as that one, in the new one's place. So what stays
-- as it is keeps a part of its size, however much comes and goes before it, and the picture is the same as if all was drawn anew.

local assert = require("../assert")
local drawn = require("../drawn")
local newBackend = require("./backend")
local Core: any = require("../../src/core/arc/Core")
local Draw = require("../../src/core/arc/graphics/g2d/Draw")
local Fill = require("../../src/core/arc/graphics/g2d/Fill")
local Rand = require("../../src/core/arc/math/Rand")
local SpriteFrame = require("../../roblox/client/render/SpriteFrame")
local Texture = require("../../src/core/arc/graphics/Texture")
local TextureRegion = require("../../src/core/arc/graphics/g2d/TextureRegion")

local TAU = math.pi * 2

local function frame(list: any, sprites: any, draw: () -> ())
	list:begin()
	Draw.reset()
	draw()
	list:finish()
	sprites:show(list, -1000, -1000, 1000, 1000)
end

-- A backend that also notes by how much each part that the last picture showed was told another size.
local function setup(): (any, any, any, { number })
	local list, backend = drawn.setup(), newBackend()
	local off: { number } = {}
	local setSize = backend.setSize
	function backend.setSize(self: any, sprite: any, width: number, height: number)
		if sprite.width ~= nil then
			table.insert(off, math.max(math.abs(sprite.width - width), math.abs(sprite.height - height)))
		end
		setSize(self, sprite, width, height)
	end
	local sprites: any = SpriteFrame.new(backend)
	sprites.sized = true
	return list, sprites, backend, off
end

local function cleanup()
	Core.batch, Core.camera, Core.atlas = nil, nil, nil
end

-- A shield as a force projector's: triangles around its middle, no two of a size. And a bar for each, as a laser is one.
local function shield(x: number, y: number, radius: number, sides: number)
	for i = 0, sides - 1 do
		local a, b = i / 30 * TAU, (i + 0.8) / 30 * TAU
		local one, two = radius + i * 3, radius * 0.7 + i * 5
		Fill.tri(x, y, x + math.cos(a) * one, y + math.sin(a) * one, x + math.cos(b) * two, y + math.sin(b) * two)
		Fill.rect(x, y + i * 40, radius * 3 + i * 7, 2 + i % 3)
	end
end

local function most(off: { number }): number
	return if #off == 0 then 0 else math.max(table.unpack(off))
end

-- How many sprites of one picture aren't in the other: a sprite may stay a little off its place before it is told.
local function missing(backend: any, other: any): number
	local rest, count = other.visible(), 0
	for _, a in backend.visible() do
		local found: number? = nil
		for i, b in rest do
			local turned = math.abs((a.rotation - b.rotation + 180) % 360 - 180)
			if
				a.look.kind == b.look.kind
				and a.look.image == b.look.image
				and a.level == b.level
				and a.flipX == b.flipX
				and a.flipY == b.flipY
				and turned * (a.width + a.height) < 1
				and math.abs(a.x - b.x) + math.abs(a.y - b.y) < 0.01
				and math.abs(a.width - b.width) + math.abs(a.height - b.height) < 0.01
				and math.abs(a.r - b.r) + math.abs(a.g - b.g) + math.abs(a.b - b.b) + math.abs(a.a - b.a) < 0.01
			then
				found = i
				break
			end
		end
		if found == nil then
			count += 1
		else
			table.remove(rest, found)
		end
	end
	return count + #rest
end

return {
	["a shield and a laser keep their parts when others come and go before them"] = function()
		local list, sprites, _, off = setup()
		local before = 0
		local function draw()
			if before > 0 then
				shield(-300, -200, 25, before)
			end
			shield(100, 0, 60, 9)
		end
		-- One more, many more than a glance down the pool finds, and all of them gone.
		for _, count in { 0, 1, 2, 20, 0, 17, 0 } do
			before = count
			frame(list, sprites, draw)
			table.clear(off)
			frame(list, sprites, draw)
			assert.equal(#off, 0)
		end
		for _, count in { 1, 0, 20, 0, 17, 16, 0 } do
			before = count
			table.clear(off)
			frame(list, sprites, draw)
			-- The first ones come with parts of their own, or with those of their size that wait.
			assert.equal(#off, 0)
		end
		cleanup()
	end,

	["what is new takes the part that is nearest its size, and leaves the others theirs"] = function()
		local list, sprites, _, off = setup()
		local long = 200
		local function draw()
			Fill.rect(0, 0, long, 4)
			Fill.rect(0, 50, 40, 40)
			Fill.rect(0, 100, 100, 10)
		end
		frame(list, sprites, draw)
		long = 100
		table.clear(off)
		frame(list, sprites, function()
			-- The long one went, another came at the end that is nearly it.
			Fill.rect(0, 50, 40, 40)
			Fill.rect(0, 100, 100, 10)
			Fill.rect(300, 0, 203, 4)
		end)
		assert.equal(#off, 1)
		assert.near(most(off), 3, 1e-3)
		cleanup()
	end,

	["what shrinks a little in each picture keeps its part"] = function()
		local list, sprites, backend, off = setup()
		local size = 60
		local function draw()
			for i = 1, 6 do
				Fill.rect(i * 80, 0, size + i, size - i)
			end
		end
		frame(list, sprites, draw)
		table.clear(off)
		for _ = 1, 20 do
			size *= 0.95
			frame(list, sprites, draw)
		end
		assert.truthy(most(off) < 4)
		assert.equal(#backend.sprites, 6)
		cleanup()
	end,

	["of a rough crowd's effects those that shrink take the parts of those that were as large"] = function()
		-- A trail: in each picture its last spot goes and a new one comes, and each is a little smaller. They are never as
		-- old as those of the last picture were. And a unit's own spot, which shrinks too.
		local region = TextureRegion.new(Texture.new(8, 8, "circle"))
		local function trail(rough: boolean): (number, any)
			local list, sprites, backend, off = setup()
			sprites.rough = rough
			local wants
			local function picture(n: number)
				wants = {}
				list:begin()
				Draw.reset()
				for spot = n, n + 19 do
					local size = 8 * (1 - (spot - n + n * 0.618 % 1) / 20)
					list:own({ effect = {}, x = spot * 5, y = 0 })
					Draw.rect(region, spot * 5, 0, size, size)
					list:own(nil)
					wants[spot * 5] = size
				end
				list:own({ x = 0, y = 50, type = {} })
				Draw.rect(region, 0, 50, 20 - n / 7, 20 - n / 7)
				list:own(nil)
				list:finish()
				sprites:show(list, -1000, -1000, 1000, 1000)
			end
			for n = 1, 5 do
				picture(n)
			end
			table.clear(off)
			for n = 6, 25 do
				picture(n)
				local seen = 0
				for _, one in backend.visible() do
					if one.y > 25 then
						assert.near(one.width, 20 - n / 7, 1e-5, "a unit's is as large as it is")
					else
						seen += 1
						local want = wants[math.round(one.x)]
						assert.near(one.width, want, if rough then want * 0.125 else 1e-5)
						assert.equal(one.height, one.width)
					end
				end
				assert.equal(seen, 20)
			end
			cleanup()
			return #off, #backend.sprites
		end
		local told, parts = trail(false)
		assert.equal({ told, parts }, { 21 * 20, 21 })
		told, parts = trail(true)
		-- The unit's own in each, and a few of the spots.
		assert.equal(parts, 21)
		assert.truthy(told < 21 * 20 / 3, told)
	end,

	["the picture is the one that is drawn anew"] = function()
		local list, sprites, backend = setup()
		local rand = Rand.new(11)
		local region = TextureRegion.new(Texture.new(8, 8, "circle"))
		type Thing = {
			kind: number,
			x: number,
			y: number,
			w: number,
			h: number,
			turn: number,
			color: number,
			shrinks: number,
		}
		local things: { Thing } = {}
		for _ = 1, 150 do
			for _ = 1, rand:randomInt(0, 9) do
				table.insert(things, rand:randomInt(1, #things + 1), {
					kind = rand:randomInt(1, 4),
					x = rand:random(-400, 400),
					y = rand:random(-400, 400),
					w = rand:random(1, 120),
					h = rand:random(1, 60),
					turn = rand:random(0, 360),
					color = rand:random(0.2, 1),
					shrinks = if rand:chance(0.5) then 1 else rand:random(0.6, 0.98),
				})
			end
			for _ = 1, rand:randomInt(0, math.min(9, #things)) do
				table.remove(things, rand:randomInt(1, #things))
			end
			for _, thing in things do
				thing.w *= thing.shrinks
				thing.h *= thing.shrinks
			end
			local function draw()
				for _, t in things do
					Draw.color(t.color, 1, 1 - t.color, 1)
					if t.kind == 1 then
						Fill.rect(t.x, t.y, t.w, t.h, t.turn)
					elseif t.kind == 2 then
						Fill.tri(t.x, t.y, t.x + t.w, t.y, t.x + t.w / 3, t.y + t.h)
					else
						Draw.rect(region, t.x, t.y, t.w * (if t.kind == 3 then 1 else -1), t.h, t.turn)
					end
				end
				Draw.reset()
			end
			frame(list, sprites, draw)
			local anew = newBackend()
			frame(list, SpriteFrame.new(anew), draw)
			assert.equal(missing(backend, anew), 0)
		end
		cleanup()
	end,
}
