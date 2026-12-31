--!strict
-- Rodustry: original file (GPL-3.0).
-- A map's darkness that a host has drawn over some frames (Spread, Sweep, BlockRenderer.updateDarkness): it ends as what upstream draws at
-- once, pixel by pixel, however the area that can be played changed, and on the way the light only goes outward from the area that there was.
local assert = require("../../assert")
local BlockRenderer: any = require("../../../src/core/graphics/BlockRenderer")
local Core: any = require("../../../src/core/arc/Core")
local Draw: any = require("../../../src/core/arc/graphics/g2d/Draw")
local GameState: any = require("../../../src/core/core/GameState")
local Rand = require("../../../src/core/arc/math/Rand")
local Spread = require("../../../src/core/graphics/Spread")
local Sweep = require("../../../src/core/graphics/Sweep")
local Vars: any = require("../../../src/core/Vars")
local World = require("../../../src/core/core/World")
local drawn = require("../../drawn")
local keep = require("../../keep")
local listeners = require("../../../tools/listeners")
local painted: any = require("../../../tools/mirror/painted")

local WIDTH, HEIGHT = 90, 70

type Scene = {
	-- A frame of the renderer that spreads, with so many steps, and of the one that doesn't.
	frame: (steps: number) -> (),
	-- Has the area be another. nil: all of the map.
	area: (x: number?, y: number?, width: number?, height: number?) -> (),
	light: (x: number, y: number) -> (number, number),
	-- Whether both are the same everywhere.
	same: (where: string) -> (),
	sweeps: () -> boolean,
	rand: any,
	tell: (tile: any) -> (),
	-- What a tick has the renderers do with those told of, and the set of them that the second has.
	check: () -> (),
	told: any,
}

local function scene(run: (it: Scene) -> ())
	Vars.init()
	Vars.headless = true
	Vars.content:createBaseContent()
	Vars.content:init()
	Vars.state = GameState.new()
	local list = drawn.setupRenderer()
	local rules = Vars.state.rules
	local later: any, whole: any
	local _, registered = listeners.capture(function()
		Vars.world = World.new()
		later, whole = BlockRenderer.new(), BlockRenderer.new()
	end)
	local function nothing() end
	Vars.renderer.blocks = whole
	Vars.renderer.minimap = { updateAll = nothing, update = nothing, updatePixel = nothing }
	local steps = 0
	local function spread(step: () -> boolean): boolean
		for _ = 1, steps do
			if not step() then
				return false
			end
		end
		return true
	end
	local paint = painted.new()
	local ok, err = xpcall(function()
		local rand = Rand.new(7)
		local tiles = Vars.world:resize(WIDTH, HEIGHT)
		Vars.world:beginMapLoad()
		tiles:fill()
		local stone = Vars.content:block("stone-wall")
		for _ = 1, 25 do
			local x, y = rand:randomInt(0, WIDTH - 12), rand:randomInt(0, HEIGHT - 12)
			for dx = 0, rand:randomInt(3, 11) do
				for dy = 0, rand:randomInt(3, 11) do
					tiles:get(x + dx, y + dy):setBlock(stone)
				end
			end
		end
		Vars.world:addDarkness(tiles)
		Vars.world:endMapLoad()
		Core.camera:resize(240, 160)
		Core.camera.position:set(200, 200)
		Core.camera:update()
		rules.limitMapArea = true
		rules.limitX, rules.limitY, rules.limitWidth, rules.limitHeight = 15, 15, 20, 18
		list:begin()
		Draw.reset()
		Draw.z(0)
		for _, one in { later, whole } do
			one.darkTiles = nil
			one:updateDarkness()
		end
		list:finish()
		paint:read(list)
		local function read(one: any, x: number, y: number): number
			local to = paint.known[one.dark]
			return bit32.band(buffer.readu32(to.pixels, (y * WIDTH + x) * 4), 255)
		end
		local function each(call: (one: any) -> ())
			Spread.run = spread
			call(later)
			Spread.run = nil
			call(whole)
		end
		run({
			rand = rand,
			frame = function(count: number)
				steps = count
				list:begin()
				Draw.reset()
				Draw.z(0)
				each(function(one)
					one:drawDarkness()
				end)
				list:finish()
				paint:read(list)
			end,
			area = function(x: number?, y: number?, width: number?, height: number?)
				rules.limitMapArea = x ~= nil
				if x ~= nil then
					rules.limitX, rules.limitY, rules.limitWidth, rules.limitHeight = x, y, width, height
				end
				list:begin()
				each(function(one)
					one:updateDarkness()
				end)
				list:finish()
				paint:read(list)
			end,
			light = function(x: number, y: number): (number, number)
				return read(later, x, y), read(whole, x, y)
			end,
			same = function(where: string)
				for y = 0, HEIGHT - 1 do
					for x = 0, WIDTH - 1 do
						local is, wants = read(later, x, y), read(whole, x, y)
						assert.truthy(is == wants, `{where}: {x}, {y} is {is}, not {wants}`)
					end
				end
			end,
			sweeps = function(): boolean
				return later.sweep ~= nil
			end,
			tell = function(tile: any)
				later.darkEvents:add(tile:pos())
				whole.darkEvents:add(tile:pos())
			end,
			check = function()
				later:checkChanges()
				whole:checkChanges()
			end,
			told = whole.darkEvents,
		})
	end, debug.traceback)
	Spread.run = nil
	listeners.remove(registered)
	drawn.teardownRenderer()
	assert.equal(ok, true, tostring(err))
end

local function finish(it: Scene, where: string): number
	local frames = 0
	while it.sweeps() do
		it.frame(5)
		frames += 1
		assert.truthy(frames < 1000, `{where} never ends`)
	end
	it.same(where)
	return frames
end

return keep({ Core, Vars }, {
	["the light goes out from the old area, and ends as upstream's"] = function()
		scene(function(it)
			it.same("at first")
			local before: { [number]: number } = {}
			for y = 0, HEIGHT - 1 do
				for x = 0, WIDTH - 1 do
					before[y * WIDTH + x] = (it.light(x, y))
				end
			end
			it.area(5, 6, 70, 55)
			assert.truthy(it.sweeps(), "nothing is drawn as the area changes")
			-- How far a tile is from the area that there was.
			local function away(x: number, y: number): number
				return math.max(15 - x, x - 34, 15 - y, y - 32, 0)
			end
			local frames, between = 0, 0
			while it.sweeps() do
				it.frame(2)
				frames += 1
				-- In the view, 30 by 20 tiles about 25, 25.
				local nearest, furthest = math.huge, 0
				for y = 0, HEIGHT - 1 do
					for x = 0, WIDTH - 1 do
						local is, wants = it.light(x, y)
						local was = before[y * WIDTH + x]
						assert.truthy(is == wants or is == was, `{x}, {y} is {is}, was {was} and will be {wants}`)
						if x >= 10 and x < 40 and y >= 15 and y < 35 and was ~= wants then
							if is == wants then
								furthest = math.max(furthest, away(x, y))
							else
								nearest = math.min(nearest, away(x, y))
							end
						end
					end
				end
				if nearest < math.huge and furthest > 0 then
					between += 1
					assert.truthy(furthest <= nearest + 4, `light at {furthest} tiles, and none yet at {nearest}`)
				end
			end
			it.same("grown")
			assert.truthy(frames > 20, `{frames} frames`)
			assert.truthy(between > 1, `{between} frames with a part of what is seen`)
		end)
	end,

	["however the area changes, it ends as upstream's"] = function()
		scene(function(it)
			local rand = it.rand
			for n, area in
				{
					{ 0, 0, 60, 50 },
					{ 20, 10, 12, 12 },
					{ 60, 50, 20, 15 },
					{ 0, 0, 3, 3 },
					{},
					{ 40, 40, 50, 30 },
					{},
				} :: { { any } }
			do
				it.area(table.unpack(area, 1, 4))
				assert.truthy(finish(it, `area {n}`) > 3, `area {n}`)
			end
			-- One after another, before the last is done.
			for n = 1, 60 do
				local x, y = rand:randomInt(0, 60), rand:randomInt(0, 50)
				if n % 7 == 0 then
					it.area()
				else
					it.area(x, y, rand:randomInt(1, WIDTH - x), rand:randomInt(1, HEIGHT - y))
				end
				for _ = 1, rand:randomInt(0, 6) do
					it.frame(4)
				end
			end
			finish(it, "many")
		end)
	end,

	["a tile that changes meanwhile has its light once the ground around it has"] = function()
		scene(function(it)
			local tiles = Vars.world.tiles
			it.area(5, 5, 80, 60)
			it.frame(1)
			-- Far from the old area, and in it.
			for _, at in { { 80, 60 }, { 20, 20 } } do
				local tile = tiles:get(at[1], at[2])
				tile:setBlock(Vars.content:block("stone-wall"))
				tile.data = 4
				it.tell(tile)
			end
			it.frame(1)
			assert.equal((it.light(80, 60)), 0)
			finish(it, "changed")
			-- And what waited is drawn in the frame after it.
			it.frame(1)
			it.same("after it")
			assert.truthy((it.light(80, 60)) < 255 and (it.light(80, 60)) == (it.light(20, 20)), "both are dark")
		end)
	end,

	["after thousands of tiles changed at once, the frames without a change go through no table, and the darkness stays right"] = function()
		scene(function(it)
			local tiles, told = Vars.world.tiles, it.told
			local wall, air = Vars.content:block("stone-wall"), Vars.content:block("air")
			local walks, slots = 0, 0
			local iterator = told.iterator
			told.iterator = function(self: any): any
				walks += 1
				slots += self.mask + 1
				return iterator(self)
			end
			local function lights(): string
				local out = {}
				for y = 0, HEIGHT - 1 do
					for x = 0, WIDTH - 1 do
						local later, whole = it.light(x, y)
						assert.equal(later, whole)
						table.insert(out, whole)
					end
				end
				return table.concat(out, " ")
			end
			-- As it is when all of the darkness is drawn anew.
			local function anew(): string
				local are = lights()
				it.area()
				finish(it, "anew")
				local wants = lights()
				assert.equal(told.size, 0)
				return if are == wants then "the same" else "another"
			end
			it.area()
			finish(it, "no area")
			for round = 1, 3 do
				local before = lights()
				for y = 0, HEIGHT - 1 do
					for x = 0, WIDTH - 1 do
						tiles:get(x, y):setBlock(if (x // 14 + y // 14 + round) % 2 == 0 then wall else air)
					end
				end
				for _, tile in tiles do
					it.tell(tile)
				end
				assert.truthy(told.size > 6000, `{told.size} tiles`)
				walks = 0
				it.check()
				it.frame(1)
				assert.equal({ walks, told.size }, { 2, 0 })
				local many = lights()
				assert.equal(many == before, false)

				-- A second of nothing.
				for _ = 1, 60 do
					it.check()
					it.frame(1)
				end
				assert.equal(walks, 2)
				assert.equal(lights() == many, true, "nothing changed")
				assert.equal(anew(), "the same", "thousands")

				-- One wall less and what is around it: as many slots as if there had never been more.
				slots = 0
				local cx, cy = 21 + round % 2 * 14, 21
				tiles:get(cx, cy):setBlock(if tiles:get(cx, cy):block() == wall then air else wall)
				for x = cx - Vars.darkRadius, cx + Vars.darkRadius do
					for y = cy - Vars.darkRadius, cy + Vars.darkRadius do
						it.tell(tiles:get(x, y))
					end
				end
				it.check()
				it.frame(1)
				assert.equal({ walks, told.size }, { 4, 0 })
				assert.truthy(slots <= 512, `{slots} slots twice for 81 tiles`)
				assert.equal(lights() == many, false)
				assert.equal(anew(), "the same", "a few")
			end
		end)
	end,

	["each tile has its turn once"] = function()
		local rand = Rand.new(3)
		for _ = 1, 200 do
			local width, height = rand:randomInt(1, 40), rand:randomInt(1, 40)
			local function box(): { number }
				local x, y = rand:randomInt(0, width - 1), rand:randomInt(0, height - 1)
				return { x, y, rand:randomInt(x - 1, width - 1), rand:randomInt(y - 1, height - 1) }
			end
			local sweep, count = Sweep.new(width, height, box(), box()), buffer.create(width * height)
			local steps = 0
			while
				sweep:step(function(x, x2, y)
					assert.truthy(x <= x2, "an empty row")
					for at = x, x2 do
						buffer.writeu8(count, y * width + at, buffer.readu8(count, y * width + at) + 1)
					end
				end)
			do
				steps += 1
			end
			for at = 0, width * height - 1 do
				assert.equal(buffer.readu8(count, at), 1, `{at % width}, {at // width} of {width} by {height}`)
			end
			assert.truthy(steps <= width * height / 96, `{steps} steps`)
		end
	end,

	["without a host all is done at once"] = function()
		local left = 5
		assert.equal(Spread.on(), false)
		assert.equal(
			Spread.each(function(): boolean
				left -= 1
				return left > 0
			end),
			false
		)
		assert.equal(left, 0)
	end,
})
