--!strict
-- Rodustry: original file (GPL-3.0).
-- Two or three items on a belt as one sprite (src/view/Rows): that it is what the items are, one over the other as upstream has them and where they lie,
-- that it is there from far above alone, and that nothing is late: until an image is there, or where there can be none, it is as ever.
local Color: any = require("../../src/core/arc/graphics/Color")
local Core: any = require("../../src/core/arc/Core")
local Draw: any = require("../../src/core/arc/graphics/g2d/Draw")
local Rand: any = require("../../src/core/arc/math/Rand")
local Rows: any = require("../../src/view/Rows")
local Vars: any = require("../../src/core/Vars")
local assert = require("../assert")
local drawn: any = require("../drawn")
local keep = require("../keep")

local FAR, NEAR = 1.5, 4
local LAYER = 30
-- What Rows has: pixels of an item, how many the next one is on, how many are clear around it, and the pictures until all are rows, and items again.
local ITEM, STEP, EDGE = 16, 10, 1
local ALL, BACK = 10 + 60, 20

type Pixels = { data: buffer, width: number, height: number }
type Belt = { x: number, y: number, rotation: number, len: number, xs: { number }, ys: { number }, ids: { any } }

local function noise(rand: any, width: number, height: number): Pixels
	local data = buffer.create(width * height * 4)
	for at = 0, width * height * 4 - 1 do
		buffer.writeu8(data, at, if at % 4 == 3 and rand:chance(0.6) then 255 else rand:random(0, 255) // 1)
	end
	return { data = data, width = width, height = height }
end

-- Six kinds of items, and what reads their pictures and makes images.
local function setup(options: { read: any?, make: any? }?): any
	local given = options or {}
	local rand = Rand.new(3)
	local list = drawn.setup()
	Vars.world = {
		unitWidth = function(): number
			return 1600
		end,
		unitHeight = function(): number
			return 800
		end,
	}
	local pixels: { [any]: Pixels }, images: { any } = {}, {}
	local items = {}
	for i = 1, 6 do
		local icon = {
			name = `item-{i}`,
			texture = { name = `item-{i}`, width = 32, height = 32 },
			u = 0,
			v = 0,
			u2 = 1,
			v2 = 1,
		}
		items[i] = { id = i - 1, fullIcon = icon }
		pixels[icon] = noise(rand, ITEM, ITEM)
	end
	local rows = Rows.new(given.read or function(region: any, ready: (Pixels?) -> ())
		ready(pixels[region])
	end, given.make or function(width: number, height: number, data: buffer, ready: (any) -> ())
		local object = { Size = { X = width, Y = height }, data = data }
		table.insert(images, object)
		ready(object)
	end)
	return { list = list, rows = rows, items = items, pixels = pixels, images = images }
end

-- A belt with these items, the first at its end, as full ones have them.
local function belt(x: number, y: number, rotation: number, ids: { any }): Belt
	local ys, xs = {}, {}
	for i = 1, #ids do
		xs[i], ys[i] = 0, 0.1 + (i - 1) * 0.4
	end
	return { x = x, y = y, rotation = rotation, len = #ids, xs = xs, ys = ys, ids = ids }
end

-- Four at once, for that is how many an image is made for.
local function four(world: any): { Belt }
	local i = world.items
	return {
		belt(100, 100, 0, { i[1], i[2], i[3] }),
		belt(200, 100, 1, { i[4], i[5], i[6] }),
		belt(300, 100, 2, { i[1], i[2] }),
		belt(400, 100, 3, { i[2], i[4], i[6] }),
	}
end

-- What Rows says of one, asked as ConveyorBuild.drawHeld does.
local function ask(rows: any, build: Belt): (number, number)
	local xs, ys, ids = build.xs, build.ys, build.ids
	return rows:of(
		build,
		LAYER,
		build.len,
		vector.create(xs[1] or 0, xs[2] or 0, xs[3] or 0),
		vector.create(ys[1] or 0, ys[2] or 0, ys[3] or 0),
		ids[1],
		ids[2],
		ids[3]
	)
end

-- One picture. What Rows says of each, and how many sprites it drew.
local function picture(world: any, belts: { Belt }, pixels: number): ({ { number } }, number)
	local said = {}
	world.list:begin()
	Draw.reset()
	world.list:setSort(true)
	local asks = world.rows:asks()
	for i, build in belts do
		said[i] = if asks then { ask(world.rows, build) } else { 0, 0 }
	end
	world.list:setSort(false)
	world.list:finish()
	world.rows:next(pixels, 0, 0, 1000, 1000)
	return said, world.list.count
end

-- How many are rows.
local function rowed(said: { { number } }): number
	local count = 0
	for _, answer in said do
		count += if answer[1] ~= 0 then 1 else 0
	end
	return count
end

local function far(world: any, belts: { Belt })
	for _ = 1, 32 + ALL + 1 do
		picture(world, belts, FAR)
	end
end

-- Where an item is, and its layer (Conveyor.draw).
local WAYS = { { 1, 0 }, { 0, 1 }, { -1, 0 }, { 0, -1 } }
local function place(build: Belt, i: number): (number, number, number)
	local way, along = WAYS[build.rotation + 1], (build.ys[i] - 0.5) * 8
	local x, y = build.x + way[1] * along, build.y + way[2] * along
	return x, y, LAYER + (x / 1600 + y / 800) * 0.01
end

return keep({ Core, Vars, Rows }, {
	["a row is its items one over the other, where they lie"] = function()
		local world = setup()
		local belts = four(world)
		far(world, belts)
		local said, count = picture(world, belts, FAR)
		assert.equal(count, 4)
		assert.equal(#world.images, 1)
		for n, build in belts do
			assert.equal(said[n], { 1, build.len })
			-- Those further on in the order of their layers are over the others.
			local order = {}
			local x, y, layer = 0, 0, 0
			for i = 1, build.len do
				local itsX, itsY, its = place(build, i)
				x += itsX / build.len
				y += itsY / build.len
				layer += its / build.len
				table.insert(order, { item = build.ids[i], layer = its })
			end
			table.sort(order, function(a: any, b: any): boolean
				return a.layer < b.layer
			end)
			local at = -1
			for i = 0, count - 1 do
				local itsX = world.list:rect(i)
				at = if math.abs(itsX - x) < 20 then i else at
			end
			local itsX, itsY, width, height, turned = world.list:rect(at)
			assert.near(itsX, x, 1e-3)
			assert.near(itsY, y, 1e-3)
			assert.equal(turned, 0)
			assert.near(world.list:layer(at), layer, 1e-5)
			local up = build.rotation % 2 == 1
			local long = (build.len - 1) * STEP + ITEM + 2 * EDGE
			local pixel = Vars.itemSize / ITEM
			assert.near(if up then height else width, long * pixel, 1e-3)
			assert.near(if up then width else height, (ITEM + 2 * EDGE) * pixel, 1e-3)
			-- What the items' sprites reach over, by less than a tenth of a pixel of the screen from so far.
			assert.near((long - 2 * EDGE) * pixel, (build.len - 1) * 3.2 + Vars.itemSize, 0.16)

			local object = world.images[1]
			local u, v = world.list:uv(at)
			local left, top = math.round(u * object.Size.X), math.round(v * object.Size.Y)
			local wide, high = if up then ITEM + 2 * EDGE else long, if up then long else ITEM + 2 * EDGE
			for row = 0, high - 1 do
				for column = 0, wide - 1 do
					local from = ((top + row) * object.Size.X + left + column) * 4
					local alpha = buffer.readu8(object.data, from + 3) / 255
					for ground = 0, 255, 255 do
						for channel = 0, 2 do
							local want: number = ground
							for i, one in order do
								local on = (i - 1) * STEP + EDGE
								local ix = column - (if up then EDGE else on)
								local iy = row - (if up then high - on - ITEM else EDGE)
								if ix >= 0 and ix < ITEM and iy >= 0 and iy < ITEM then
									local its = world.pixels[one.item.fullIcon].data
									local own = buffer.readu8(its, (iy * ITEM + ix) * 4 + 3) / 255
									want = want * (1 - own) + buffer.readu8(its, (iy * ITEM + ix) * 4 + channel) * own
								end
							end
							local got = ground * (1 - alpha) + buffer.readu8(object.data, from + channel) * alpha
							assert.near(got, want, 3, `belt {n}, {column} {row}`)
						end
					end
				end
			end
		end
	end,

	["near, and once it is near again, all are items"] = function()
		local world = setup()
		local belts = four(world)
		for _ = 1, 200 do
			assert.equal(rowed((picture(world, belts, NEAR))), 0)
		end
		far(world, belts)
		assert.equal(rowed((picture(world, belts, FAR))), 4)
		-- A little nearer they stay, or they would come and go.
		picture(world, belts, 2.4)
		assert.equal(rowed((picture(world, belts, 2.4))), 4)
		for _ = 1, BACK + 1 do
			picture(world, belts, NEAR)
		end
		for _ = 1, 100 do
			local said, count = picture(world, belts, NEAR)
			assert.equal(rowed(said), 0)
			assert.equal(count, 0)
		end
		assert.equal(world.rows:asks(), world.rows.turn % 32 == 0)
	end,

	["what was in view changes little by little, and what comes into view is a row at once"] = function()
		local world = setup()
		local i = world.items
		local belts = {}
		for n = 0, 59 do
			table.insert(belts, belt(100 + n % 10 * 8, 100 + n // 10 * 8, n % 4, { i[1], i[2], i[3] }))
			table.insert(belts, belt(2000 + n % 10 * 8, 100 + n // 10 * 8, n % 4, { i[2], i[3], i[4] }))
		end
		-- The images are there after a while near them too, so that they are when a player zooms out.
		for _ = 1, 400 do
			picture(world, belts, NEAR)
		end
		assert.equal(#world.images, 1)
		picture(world, belts, FAR)
		local before = 0
		for _ = 1, 62 do
			local said = picture(world, belts, FAR)
			local seen, others = 0, 0
			for at, answer in said do
				local is = if answer[1] ~= 0 then 1 else 0
				seen += if at % 2 == 1 then is else 0
				others += if at % 2 == 0 then is else 0
			end
			assert.equal(others, 60)
			assert.truthy(seen - before <= 6, `{seen - before} at once`)
			before = seen
		end
		assert.equal(before, 60)
	end,

	["an image lies under the items until Roblox may have it"] = function()
		local world = setup()
		local belts = four(world)
		local lay = 0
		for _ = 1, 32 + ALL do
			local said, count = picture(world, belts, FAR)
			if rowed(said) == 0 and count > 0 then
				lay += 1
				for at = 0, count - 1 do
					assert.truthy(world.list:layer(at) < LAYER)
				end
			end
		end
		assert.truthy(lay >= 10)
	end,

	["items that aren't an item's space apart, or not in the middle, are drawn by themselves"] = function()
		local world = setup()
		local belts, i = four(world), world.items
		local wide = belt(500, 100, 0, { i[1], i[2], i[3] })
		wide.ys = { 0, 0.46, 0.92 }
		local aside = belt(600, 100, 0, { i[1], i[2], i[3] })
		aside.xs = { 0, 0.3, 0 }
		local two = belt(700, 100, 0, { i[1], i[2], i[3] })
		two.ys = { 0, 0.55, 0.95 }
		local one = belt(800, 100, 0, { i[1] })
		local all = { wide, aside, two, one }
		for _, build in belts do
			table.insert(all, build)
		end
		-- The row of the third's last two.
		table.insert(all, belt(900, 100, 0, { i[2], i[3] }))
		far(world, all)
		local said = picture(world, all, FAR)
		assert.equal({ said[1], said[2], said[3], said[4] }, { { 0, 0 }, { 0, 0 }, { 2, 3 }, { 0, 0 } })
		assert.equal(rowed(said), 6)
	end,

	["other pictures of the items are painted anew, and until then they are items"] = function()
		local world = setup()
		local belts = four(world)
		far(world, belts)
		assert.equal(rowed((picture(world, belts, FAR))), 4)
		local icon = table.clone(world.items[1].fullIcon)
		world.pixels[icon] = noise(Rand.new(9), 24, 20)
		world.items[1].fullIcon = icon
		for _ = 1, 32 do
			picture(world, belts, FAR)
		end
		assert.equal(rowed((picture(world, belts, FAR))), 0)
		far(world, belts)
		assert.equal(rowed((picture(world, belts, FAR))), 4)
		assert.equal(#world.images, 2)
	end,

	["without pixels, without images and switched off it is as ever"] = function()
		local function never(world: any)
			local belts = four(world)
			for _ = 1, 300 do
				local said, count = picture(world, belts, FAR)
				assert.equal(rowed(said), 0)
				assert.equal(count, 0)
			end
		end
		never(setup({
			read = function(_region: any, ready: (Pixels?) -> ())
				ready(nil)
			end,
		}))
		never(setup({ make = function() end }))
		Rows.on = false
		never(setup())
		Rows.on = true
	end,

	["a picture made smaller has the mean of what lies in each of its pixels"] = function()
		local white, red = Color.valueOf("ffffff"), Color.valueOf("ff0000")
		local data = buffer.create(32 * 32 * 4)
		for at = 0, 32 * 32 - 1 do
			local color = if at % 2 == 0 then white else red
			-- Every other row is clear: half as much of it.
			local clear = at // 32 % 2 == 0
			for channel, value in { color.r, color.g, color.b, if clear then 0 else 1 } do
				buffer.writeu8(data, at * 4 + channel - 1, value * 255)
			end
		end
		local small = Rows.small({ data = data, width = 32, height = 32 })
		for at = 0, ITEM * ITEM - 1 do
			assert.equal(buffer.readu32(small, at * 4), 0x808080ff)
		end
	end,
})
