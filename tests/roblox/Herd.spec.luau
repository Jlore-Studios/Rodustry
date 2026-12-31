--!strict
-- Rodustry: original file (GPL-3.0).
-- The sprites of a large crowd's units (roblox/client/render/Herd): how far one may be from its unit at most, in pictures and between them, that it is
-- told no more than that needs, and that no unit has another's.
local assert = require("../assert")
local DrawList: any = require("../../src/view/DrawList")
local Herd = require("../../roblox/client/render/Herd")
local newBackend = require("./backend")
local Rand: any = require("../../src/core/arc/math/Rand")

-- How many of the screen's pixels go to a unit of the world.
local PIXELS = 4
local WIDTH, REACH = 24, 14

type Rig = {
	herd: any,
	backend: any,
	list: any,
	texture: any,
	regions: { any },
	units: { any },
	frame: number,
	left: number,
	adds: boolean?,
}

local function setup(): Rig
	local backend = newBackend()
	local texture = { object = { name = "sheet" } }
	local regions = {}
	for n = 0, 7 do
		regions[n + 1] = { texture = texture, u = n / 8, v = 0, u2 = (n + 1) / 8, v2 = 1 }
	end
	return {
		herd = Herd.new(backend),
		backend = backend,
		list = DrawList.new(),
		texture = texture,
		regions = regions,
		units = {},
		frame = 0,
		left = math.huge,
	}
end

local function unitAt(x: number, y: number): any
	return { x = x, y = y, turn = 0, cell = 1, color = DrawList.PLAIN }
end

-- A picture of all units, and of a shadow for each if it is asked for.
local function picture(rig: Rig, shadows: boolean?): boolean
	local list, waits = rig.list, false
	rig.frame += 1
	list:begin()
	list:setSort(true)
	local under, file = list:apart(1), list:apart(2)
	under.slack = 3
	DrawList.run(under, rig.texture, WIDTH, WIDTH, REACH)
	DrawList.run(file, rig.texture, WIDTH, WIDTH, REACH)
	for n, unit in rig.units do
		list.owned = n
		list.entities[n], list.entityX[n], list.entityY[n] = unit, unit.x, unit.y
		file.count = n
		file.regions[n], file.xs[n], file.ys[n], file.turns[n] = rig.regions[unit.cell], unit.x, unit.y, unit.turn
		file.colors[n], file.owners[n] = unit.color, n
		under.count = n
		under.regions[n], under.xs[n], under.ys[n], under.turns[n] = rig.regions[8], unit.x - 12, unit.y - 13, unit.turn
		under.colors[n], under.owners[n] = DrawList.PLAIN, n
	end
	rig.herd:begin(rig.frame, PIXELS, rig.adds)
	for i, one in (if shadows then { under, file } else { file }) :: { any } do
		if one.count > 0 then
			local left, wait = rig.herd:show(one, list, i * 100, -200, -200, 200, 200, rig.left)
			rig.left, waits = left, waits or wait
		end
	end
	rig.herd:finish(rig.frame)
	list:setSort(false)
	list:finish()
	return waits
end

-- The sprite of a unit, or its shadow.
local function spriteOf(rig: Rig, unit: any, shadow: boolean?): any
	local pen: any = (if shadow then rig.herd.shades else rig.herd.pens)[rig.texture.object]
	local slot = pen.of[unit]
	return if slot ~= nil then slot.sprite else nil
end

local function turned(a: number, b: number): number
	return math.abs((a - b + 180) % 360 - 180)
end

return {
	["a sprite is never further from its unit than it may be, however long it walks"] = function()
		for _, swaps in { false, true } do
			Herd.SWAPS = swaps
			local rig, rand = setup(), Rand.new(3)
			for _ = 1, 60 do
				table.insert(rig.units, unitAt(rand:range(150), rand:range(150)))
			end
			local had: { [any]: any }, exchanged = {}, 0
			local far, askew, shade = Herd.STILL / PIXELS, Herd.STILL_TURN, 0
			for _ = 1, 400 do
				for _, unit in rig.units do
					unit.x += rand:range(0.3)
					unit.y += 0.05
					unit.turn += rand:range(1)
					unit.cell = rand:random(1, 7) // 1
				end
				picture(rig, true)
				for _, unit in rig.units do
					local sprite, cast = spriteOf(rig, unit), spriteOf(rig, unit, true)
					exchanged += if had[unit] ~= nil and had[unit] ~= sprite then 1 else 0
					had[unit] = sprite
					assert.truthy(
						math.abs(sprite.x - unit.x) <= far + 1e-9 and math.abs(sprite.y - unit.y) <= far + 1e-9
					)
					assert.truthy(turned(sprite.rotation, unit.turn) <= askew + 1e-9)
					assert.equal(sprite.u, rig.regions[unit.cell].u)
					shade = math.max(shade, math.abs(cast.x + 12 - unit.x), math.abs(cast.y + 13 - unit.y))
					assert.truthy(turned(cast.rotation, unit.turn) <= askew * 3 + 1e-9)
				end
			end
			assert.truthy(shade <= far * 3 + 1e-9 and shade > far)
			-- What walks half a unit in ten pictures isn't told in each, but for one that takes another sprite.
			assert.truthy(rig.backend.calls.moved - exchanged < 400 * 120 / 4, tostring(rig.backend.calls.moved))
			assert.equal(exchanged > 0, swaps)
		end
	end,

	["a unit's next step is a sprite that shows it already, on the unit's own level"] = function()
		local told: { [boolean]: number } = {}
		for _, swaps in { false, true } do
			Herd.SWAPS = swaps
			local rig = setup()
			for n = 1, 40 do
				table.insert(rig.units, unitAt(n * 8 - 160, 0))
			end
			local levels: { [any]: number } = {}
			local before = 0
			for turn = 1, 200 do
				if turn == 161 then
					before = rig.backend.calls.part
				end
				for n, unit in rig.units do
					unit.cell = (turn // 3 + n) % 7 + 1
				end
				picture(rig)
				local taken = {}
				for _, unit in rig.units do
					local sprite = spriteOf(rig, unit)
					assert.truthy(sprite.shown and not taken[sprite])
					taken[sprite] = true
					assert.equal(sprite.u, rig.regions[unit.cell].u)
					levels[unit] = levels[unit] or sprite.level
					assert.equal(sprite.level, levels[unit])
				end
				assert.equal(#rig.backend.visible(), 40)
			end
			told[swaps] = rig.backend.calls.part - before
			if swaps then
				-- A late client has none to spare.
				local late = setup()
				late.adds, late.units = false, rig.units
				for turn = 1, 60 do
					for n, unit in rig.units do
						unit.cell = (turn // 3 + n) % 7 + 1
					end
					picture(late)
				end
				assert.equal(late.herd:count(), 40)
			end
			-- Two for each, and some.
			assert.truthy(rig.herd:count() <= if swaps then 40 * 2 + 32 else 40, tostring(rig.herd:count()))
			-- And they go with the units.
			rig.units = {}
			for _ = 1, 1210 do
				picture(rig)
			end
			assert.equal({ rig.herd:count(), #rig.herd.order }, { 0, 0 })
		end
		Herd.SWAPS = true
		assert.truthy(told[false] > 400, tostring(told[false]))
		assert.equal(told[true], 0)
	end,

	["a turn over 0 degrees is a small one"] = function()
		local rig = setup()
		rig.units = { unitAt(0, 0) }
		rig.units[1].turn = 359.5
		picture(rig)
		local moved = rig.backend.calls.moved
		rig.units[1].turn = 360.5
		picture(rig)
		assert.equal(rig.backend.calls.moved, moved)
		rig.units[1].turn = 365
		picture(rig)
		assert.equal(rig.backend.calls.moved, moved + 1)
		assert.near(spriteOf(rig, rig.units[1]).rotation, 5, 1e-9)
	end,

	["each keeps its sprite and its level while others come and go, and nobody has another's"] = function()
		local rig, rand = setup(), Rand.new(5)
		local had: { [any]: any } = {}
		for _ = 1, 300 do
			if #rig.units < 40 or rand:chance(0.5) then
				table.insert(rig.units, unitAt(rand:range(150), rand:range(150)))
			else
				table.remove(rig.units, rand:random(1, #rig.units) // 1)
			end
			picture(rig)
			local taken = {}
			for _, unit in rig.units do
				local sprite = spriteOf(rig, unit)
				assert.truthy(sprite ~= nil and sprite.shown and not taken[sprite])
				taken[sprite] = true
				local before = had[unit] or { sprite = sprite, level = sprite.level }
				had[unit] = before
				assert.truthy(before.sprite == sprite and before.level == sprite.level)
				assert.truthy(sprite.level >= 100 and sprite.level < 100 + Herd.TALL)
			end
			assert.equal(#rig.backend.visible(), #rig.units)
		end
		-- One that left gives its sprite to the next who comes.
		assert.truthy(rig.herd:count() <= 60, tostring(rig.herd:count()))
	end,

	["one that leaves the view is hidden, and one that nobody has for long is let go of"] = function()
		local rig = setup()
		rig.units = { unitAt(0, 0), unitAt(50, 0) }
		picture(rig)
		rig.units[2].x = 500
		picture(rig)
		assert.equal({ #rig.backend.visible(), rig.herd:count() }, { 1, 2 })
		-- And a unit isn't held on to.
		assert.equal((rig.herd.pens :: any)[rig.texture.object].of[rig.units[2]], nil)
		for _ = 1, 610 do
			picture(rig)
		end
		assert.equal(rig.herd:count(), 1)
		rig.units = {}
		for _ = 1, 610 do
			picture(rig)
		end
		assert.equal({ rig.herd:count(), #rig.herd.order }, { 0, 0 })
		for _, sprite in rig.backend.sprites do
			assert.equal(sprite.alive, false)
		end
	end,

	["a type that is gone lets go of its sprites while another keeps moving"] = function()
		local rig = setup()
		local other = { object = { name = "another sheet" } }
		local own = { texture = other, u = 0, v = 0, u2 = 1, v2 = 1 }
		local walkers, fliers = {}, {}
		for n = 1, 20 do
			walkers[n], fliers[n] = unitAt(n * 10 - 100, 0), unitAt(n * 10 - 100, 50)
		end
		-- Two sheets in one file, as two types on a layer are.
		local function both(units: { any }, more: { any })
			local list, count = rig.list, 0
			rig.frame += 1
			list:begin()
			list:setSort(true)
			local _, file = list:apart(1), list:apart(2)
			for _, crowd in { { units, rig.texture, rig.regions[1] }, { more, other, own } } :: { any } do
				if #crowd[1] > 0 then
					DrawList.run(file, crowd[2], WIDTH, WIDTH, REACH)
				end
				for _, unit in crowd[1] do
					count += 1
					list.entities[count], list.entityX[count], list.entityY[count] = unit, unit.x, unit.y
					file.count = count
					file.regions[count], file.xs[count], file.ys[count], file.turns[count] = crowd[3], unit.x, unit.y, 0
					file.colors[count], file.owners[count] = DrawList.PLAIN, count
				end
			end
			list.owned = count
			rig.herd:begin(rig.frame, PIXELS)
			rig.herd:show(file, list, 0, -900, -900, 900, 900, math.huge)
			rig.herd:finish(rig.frame)
			list:setSort(false)
			list:finish()
		end
		both(walkers, fliers)
		assert.equal(rig.herd:count(), 40)
		for _ = 1, 700 do
			for _, unit in fliers do
				-- Further than a sprite may be off, in each picture.
				unit.x += 0.6
			end
			both({}, fliers)
			local pen = rig.herd.pens[other.object]
			for _, unit in fliers do
				assert.near(pen.of[unit].sprite.x, unit.x, 1e-9)
			end
		end
		assert.equal({ rig.herd:count(), #rig.backend.visible() }, { 20, 20 })
	end,

	["a large type lies over a small one, whoever came first"] = function()
		for _, order in { { 24, 36 }, { 36, 24 } } do
			local rig = setup()
			local lowest, highest = { [24] = math.huge, [36] = math.huge }, { [24] = -math.huge, [36] = -math.huge }
			local list = rig.list
			list:begin()
			list:setSort(true)
			local file = list:apart(1)
			for k, width in order do
				local texture = { object = { name = `sheet {width}` } }
				DrawList.run(file, texture, width, width, width / 2)
				for n = 1, 40 do
					local at = (k - 1) * 40 + n
					list.entities[at], list.entityX[at], list.entityY[at] = {}, 0, 0
					file.count, list.owned = at, at
					file.regions[at] = { texture = texture, u = 0, v = 0, u2 = 1, v2 = 1 }
					file.xs[at], file.ys[at], file.turns[at] = 0, 0, 0
					file.colors[at], file.owners[at] = DrawList.PLAIN, at
				end
			end
			rig.herd:begin(1, PIXELS)
			rig.herd:show(file, list, 100, -200, -200, 200, 200, math.huge)
			rig.herd:finish(1)
			for _, sprite in rig.backend.visible() do
				local width = sprite.width
				lowest[width], highest[width] =
					math.min(lowest[width], sprite.level), math.max(highest[width], sprite.level)
			end
			assert.truthy(lowest[36] > highest[24], `{lowest[36]} over {highest[24]}`)
			assert.truthy(lowest[24] >= 100 and highest[36] < 100 + Herd.TALL)
			list:setSort(false)
			list:finish()
		end
	end,

	["who is nowhere has no sprite, and what has to wait comes in the next picture"] = function()
		local rig = setup()
		rig.units = { unitAt(0, 0), unitAt(0 / 0, 0), unitAt(20, 0) }
		rig.left = 1
		assert.equal(picture(rig), true)
		assert.equal(#rig.backend.visible(), 1)
		rig.left = 10
		assert.equal(picture(rig), false)
		assert.equal(#rig.backend.visible(), 2)
	end,

	["shadows go along between two pictures, and are off by no more than they may"] = function()
		local rig, rand = setup(), Rand.new(9)
		for _ = 1, 30 do
			table.insert(rig.units, unitAt(rand:range(100), rand:range(100)))
		end
		picture(rig, true)
		local moved, placements, all = {}, {}, 0
		for _ = 1, 200 do
			local xs, ys = {}, {}
			for n, unit in rig.units do
				unit.x += 0.2
				xs[n], ys[n] = unit.x, unit.y
			end
			local count = rig.herd:glide(rig.units, xs, ys, moved, placements, 0)
			rig.backend:move(moved, placements, count)
			all += count
			for _, unit in rig.units do
				local cast = spriteOf(rig, unit, true)
				assert.truthy(math.abs(cast.x + 12 - unit.x) <= 3 * Herd.STILL / PIXELS + 1e-9)
			end
		end
		assert.truthy(all <= 200 * 30 / 7, tostring(all))
		rig.herd:destroy()
		assert.equal(#rig.backend.visible(), 0)
	end,
}
