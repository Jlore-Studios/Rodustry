--!strict
-- Rodustry: original file (GPL-3.0).
-- A picture that is worked out in slices (roblox/client/render/LaidDown, SpriteFrame's later): until it is laid down the one before it is seen as a whole and
-- glides on, and then all of the new one is where it would be had it been shown at once.
local assert = require("../assert")
local drawn = require("../drawn")
local newBackend = require("./backend")
local Core: any = require("../../src/core/arc/Core")
local Draw: any = require("../../src/core/arc/graphics/g2d/Draw")
local DrawList: any = require("../../src/view/DrawList")
local Herd = require("../../roblox/client/render/Herd")
local LaidDown = require("../../roblox/client/render/LaidDown")
local Rand: any = require("../../src/core/arc/math/Rand")
local SpriteFrame = require("../../roblox/client/render/SpriteFrame")

local REACH = 400

-- A backend as the world's: it hides several at once, and says whether a sprite can show a look. It notes all that it is told.
local function world(): any
	local backend = newBackend()
	backend.told = 0
	local function told(name: string)
		local real = backend[name]
		backend[name] = function(...: any): ...any
			backend.told += 1
			return real(...)
		end
	end
	local move = backend.move
	function backend.move(self: any, sprites: any, places: any, count: number, hidden: any, hides: number?)
		local twice = {}
		for n = 1, count do
			assert.truthy(not twice[sprites[n]], "moved twice in one call")
			assert.truthy(sprites[n].alive, "moved after it went")
			twice[sprites[n]] = true
		end
		move(self, sprites, places, count)
		for n = 1, hides or 0 do
			assert.truthy(not twice[hidden[n]], "moved and hidden")
			hidden[n].shown = false
		end
	end
	function backend.hideAll(_self: any, sprites: any, count: number)
		for n = 1, count do
			sprites[n].shown = false
		end
	end
	function backend.mayLook(): boolean
		return not backend.stiff
	end
	for _, name in { "setSize", "setFlip", "setLook", "setPart", "setColor", "move", "hide", "hideAll", "destroy" } do
		told(name)
	end
	return backend
end

-- All that is seen, in no order. any_: without the levels of a large crowd's units, which are by the number of the sprite that each has, and that is any.
local function seen(backend: any, any_: boolean?): { string }
	local out = {}
	for _, s in backend.visible() do
		local look = s.look
		table.insert(
			out,
			string.format(
				"%s %s %.2f %.2f level %.3f turn %.2f size %.2f %.2f color %.3f %.3f %.3f %.3f part %s",
				tostring(look.image or look.kind),
				if look.object ~= nil then look.object.name else "",
				s.x,
				s.y,
				if any_ and look.object ~= nil and look.object.name == "crowd" then 0 else s.level,
				s.rotation,
				s.width,
				s.height,
				s.r,
				s.g,
				s.b,
				s.a,
				tostring(s.u)
			)
		)
	end
	table.sort(out)
	return out
end

-- That two are the same, or which are in one of them alone.
local function same(now: { string }, should: { string }, when: string)
	local count: { [string]: number } = {}
	for _, one in now do
		count[one] = (count[one] or 0) + 1
	end
	for _, one in should do
		count[one] = (count[one] or 0) - 1
	end
	local out = {}
	for one, by in count do
		if by ~= 0 then
			table.insert(out, `{one} {if by > 0 then "too many" else "missing"}`)
		end
	end
	table.sort(out)
	assert.truthy(#out == 0, `{when}: {#out} of {#should} differ: {table.concat(out, "; ", 1, math.min(#out, 6))}`)
end

-- A fight that goes on by itself: the same one for the same seed.
local function fight(seed: number, count: number): any
	local rand = Rand.new(seed)
	local list = drawn.setup()
	local atlas = Core.atlas
	local regions = { atlas:find("plain"), atlas:find("wide"), atlas:find("half") }
	local sheet = { object = { name = "crowd" } }
	local cells = {}
	for n = 0, 7 do
		cells[n + 1] = { texture = sheet, u = n / 8, v = 0, u2 = (n + 1) / 8, v2 = 1 }
	end
	local self: any = { list = list, things = {} }
	local id = 0
	local function add()
		id += 1
		local kind = ({ "parts", "picture", "crowd", "bullet", "effect" })[id % 5 + 1]
		local thing: any = {
			id = id,
			kind = kind,
			x = rand:random(-300, 300) // 1,
			y = rand:random(-300, 300) // 1,
			vx = rand:random(-6, 6) // 1 / 2,
			vy = rand:random(-6, 6) // 1 / 2,
			turn = 0,
			region = regions[id % 3 + 1],
			mounts = if kind == "bullet" or kind == "effect" then nil else {},
		}
		if kind == "picture" then
			local picture = DrawList.new()
			local batch = Core.batch
			Core.batch = picture
			picture:begin()
			Draw.reset()
			Draw.rect(regions[1], 0, 0, 10, 10)
			Draw.rect(regions[2], 3, 2, 6, 4)
			picture:finish()
			Core.batch = batch
			for field, value in
				{
					z = 60,
					key = 60,
					x = 0,
					y = 0,
					turn = 0,
					middleX = 0,
					middleY = 0,
					halfX = 8,
					halfY = 8,
					version = 1,
					tone = 1,
				}
			do
				picture[field] = value
			end
			thing.picture = picture
		end
		table.insert(self.things, thing)
	end
	for _ = 1, count do
		add()
	end
	-- Some go and others come, and all of them go on. Then it is drawn.
	function self.step()
		for n = #self.things, 1, -1 do
			if rand:chance(0.12) then
				table.remove(self.things, n)
				add()
			end
		end
		for _, thing in self.things do
			if rand:chance(0.7) then
				thing.x += thing.vx
				thing.y += thing.vy
			end
			thing.turn += rand:random(-9, 9) // 1
			thing.cell = rand:random(1, 7) // 1
			thing.tone = rand:random(0, 4) // 1 / 4
		end
		list:begin()
		Draw.reset()
		list:setSort(true)
		local under, over = list:apart(1), list:apart(2)
		under.slack = 3
		DrawList.run(under, sheet, 24, 24, 14)
		DrawList.run(over, sheet, 24, 24, 14)
		local function put(file: any, thing: any, cell: any, x: number, y: number)
			local n = file.count + 1
			file.count = n
			file.regions[n], file.xs[n], file.ys[n], file.turns[n] = cell, x, y, thing.turn
			file.colors[n], file.owners[n] = DrawList.PLAIN, list.owner
		end
		for _, thing in self.things do
			local x, y = thing.x, thing.y
			if thing.kind == "effect" then
				-- Nobody's, and another one in each picture.
				Draw.z(120)
				Draw.color(1, thing.tone, 0, 1 - thing.tone / 2)
				Draw.rect(thing.region, x, y, 4 + thing.tone * 8, 4 + thing.tone * 8)
				Draw.color()
				continue
			end
			list:own(thing)
			if thing.kind == "crowd" then
				put(under, thing, cells[8], x - 6, y - 7)
				put(over, thing, cells[thing.cell], x, y)
			elseif thing.kind == "picture" then
				Draw.z(60)
				thing.picture.key = list.intZ
				list:again(thing.picture, x, y, thing.turn)
			else
				Draw.z(if thing.kind == "bullet" then 100 else 70)
				Draw.color(1, 1, thing.tone, 1)
				Draw.rect(thing.region, x, y, 12, 12, thing.turn)
				if thing.kind == "parts" then
					Draw.rect(regions[1], x + 5, y - 3, 6, 3, thing.turn)
					Draw.rect(regions[3], x - 5, y - 3, 6, 3, thing.turn)
				end
				Draw.color()
			end
			list:own(nil)
		end
		list:setSort(false)
		list:finish()
	end
	-- Between two pictures they go a little way on.
	function self.go(by: number)
		for _, thing in self.things do
			thing.x += thing.vx * by
			thing.y += thing.vy * by
		end
	end
	return self
end

-- How far one of a large crowd may be from where it is, and its shadow: which way it came there is no picture's matter, so two that are the same fight
-- agree only without that.
local STILL, STILL_TURN = Herd.STILL, Herd.STILL_TURN

local function exactly()
	Herd.STILL, Herd.STILL_TURN = 0, 0
end

local function cleanup()
	Herd.STILL, Herd.STILL_TURN = STILL, STILL_TURN
	Core.batch, Core.camera, Core.atlas = nil, nil, nil
end

local function frameOf(backend: any): any
	return SpriteFrame.new(backend, { near = 8, together = true })
end

local function show(sprites: any, list: any, later: any?)
	sprites:show(list, -REACH, -REACH, REACH, REACH, 4, 0, later)
end

local PICTURES = 60

return {
	["a picture that is worked out in slices is the one that is shown at once, and until then the last one is seen whole and glides"] = function()
		for seed = 1, 4 do
			exactly()
			-- What was seen after each step, and beside it: the last picture where it had gone to by then.
			local before, after = {}, {}
			local one, backend = fight(seed, 90), world()
			local sprites = frameOf(backend)
			for n = 1, PICTURES do
				one.step()
				local places = {}
				for i, thing in one.things do
					places[i] = { thing.x, thing.y }
				end
				one.go(0.5)
				sprites:glide()
				before[n] = seen(backend)
				show(sprites, one.list)
				sprites:glide()
				after[n] = seen(backend)
			end
			local moved = backend.calls.moved
			cleanup()

			exactly()
			local other, slow = fight(seed, 90), world()
			local parts, later = frameOf(slow), LaidDown.new()
			later:watch(slow, LaidDown.SPRITES)
			local waits, most = 0, 0
			for n = 1, PICTURES do
				other.step()
				local went, here, told = false, 0, slow.told
				later.wait = function(name: string?)
					waits += 1
					here += 1
					if name ~= nil then
						return
					end
					if not went then
						went = true
						other.go(0.5)
					end
					-- Nothing was told since the last wait, and now only where the last picture goes.
					assert.equal(slow.told, told)
					parts:glide()
					assert.truthy(slow.told - told <= 1)
					told = slow.told
					if here % 7 == 1 then
						same(seen(slow), before[n], `fight {seed}, picture {n}, wait {here}`)
					end
				end
				show(parts, other.list, later)
				if not went then
					-- The first is shown at once.
					assert.equal(n, 1)
					other.go(0.5)
					parts:glide()
				end
				most = math.max(most, here)
				assert.equal({ later.held, later.size, parts.old == nil } :: any, { false, 0, true } :: any)
				same(seen(slow), after[n], `fight {seed}, picture {n}`)
			end
			assert.truthy(waits > PICTURES * 3, `it waited {waits} times`)
			assert.truthy(moved > 1000)
			cleanup()
		end
	end,

	["a picture is worked out in pieces of a few sprites, and nothing that left comes back as it is laid down"] = function()
		local one, backend = fight(7, 400), world()
		local sprites, later = frameOf(backend), LaidDown.new()
		later:watch(backend, LaidDown.SPRITES)
		-- What is told in all, by the piece it was told in: what is kept grows by so much between two waits.
		local size, most, pieces = 0, 0, 0
		later.wait = function()
			pieces += 1
			most = math.max(most, later.size - size)
			size = later.size
		end
		for n = 1, 20 do
			one.step()
			size = 0
			show(sprites, one.list, later)
			if n > 1 then
				local there = {}
				for _, thing in one.things do
					if thing.kind ~= "effect" then
						there[thing] = true
					end
				end
				for i = 1, sprites.entityCount do
					assert.truthy(there[sprites.entities[i]])
				end
			end
		end
		assert.truthy(pieces >= 19 * (400 // 32), `{pieces} pieces`)
		-- Of 32 sprites each is told what is new of it: some twenty numbers at most.
		assert.truthy(most > 0 and most <= 32 * 32, `{most} in one piece`)
		cleanup()
	end,

	["a frame that failed while it waited leaves whole pictures: the next one is as if it had been shown"] = function()
		local PICTURE = 9
		local looks = {}
		for _, fails in { false, true } do
			exactly()
			local one, backend = fight(5, 90), world()
			local sprites, later = frameOf(backend), LaidDown.new()
			later:watch(backend, LaidDown.SPRITES)
			for n = 1, 20 do
				one.step()
				local waits = 0
				later.wait = function(name: string?)
					waits += 1
					if fails and n == PICTURE and name == "the picture" then
						error("a fault")
					end
				end
				local ok = pcall(show, sprites, one.list, later)
				assert.equal(ok, not (fails and n == PICTURE))
				if not ok then
					-- Until the next one what was seen before goes on.
					assert.truthy(later.held)
					sprites:glide()
				else
					assert.equal(later.held, false)
				end
				if n > PICTURE then
					looks[n] = looks[n] or {}
					table.insert(looks[n], seen(backend, true))
				end
			end
			cleanup()
		end
		for n = PICTURE + 1, 20 do
			same(looks[n][2], looks[n][1], `picture {n}`)
		end
	end,

	["one of a large crowd is never further from where it is than it may be, whatever came between"] = function()
		local one, backend = fight(11, 200), world()
		local sprites, later = frameOf(backend), LaidDown.new()
		later:watch(backend, LaidDown.SPRITES)
		local far, checked = STILL / 4, 0
		-- Where each is on the screen: `left` are those that the last picture had.
		local function near(left: { [any]: boolean }?)
			local herd = sprites.herd
			for _, thing in one.things do
				if thing.kind ~= "crowd" or left ~= nil and not left[thing] then
					continue
				end
				for file, pens in { herd.pens, herd.shades } do
					local sprite = (next(pens) and pens[next(pens)] :: any).of[thing].sprite
					local x, y = if file == 1 then thing.x else thing.x - 6, if file == 1 then thing.y else thing.y - 7
					local most = if file == 1 then far else far * 3
					assert.truthy(math.abs(sprite.x - x) <= most + 1e-6 and math.abs(sprite.y - y) <= most + 1e-6)
					checked += 1
				end
			end
		end
		local had: { [any]: boolean } = {}
		for _ = 1, 60 do
			one.step()
			later.wait = function()
				one.go(0.02)
				sprites:glide()
				near(had)
			end
			show(sprites, one.list, later)
			one.go(0.02)
			sprites:glide()
			near()
			table.clear(had)
			for _, thing in one.things do
				had[thing] = true
			end
		end
		assert.truthy(checked > 10000, `{checked} looked at`)
		cleanup()
	end,

	["the first picture, and one after a jump, are shown at once"] = function()
		local one, backend = fight(3, 60), world()
		local sprites, later = frameOf(backend), LaidDown.new()
		later:watch(backend, LaidDown.SPRITES)
		local waits = 0
		later.wait = function()
			waits += 1
		end
		one.step()
		show(sprites, one.list, later)
		assert.equal(waits, 0)
		one.step()
		show(sprites, one.list, later)
		assert.truthy(waits > 0)
		cleanup()
	end,
}
