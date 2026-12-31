--!strict
-- Rodustry: original file (GPL-3.0).
-- Effects as one sprite each (src/view/Bursts): that each kind that has a sheet draws by nothing but what the sheet goes by, that its cells
-- look as what upstream draws at that age, and that an effect gets the right one, or draws itself where it has to.
local Bursts: any = require("../../src/view/Bursts")
local Color: any = require("../../src/core/arc/graphics/Color")
local ContentLoader: any = require("../../src/core/core/ContentLoader")
local Core: any = require("../../src/core/arc/Core")
local DrawList: any = require("../../src/view/DrawList")
local Fx: any = require("../../src/core/content/Fx")
local Num = require("../../src/core/java/Num")
local Threads: any = require("../../src/core/arc/util/Threads")
local Time: any = require("../../src/core/arc/util/Time")
local SpriteFrame = require("../../roblox/client/render/SpriteFrame")
local Vars: any = require("../../src/core/Vars")
local assert = require("../assert")
local drawn: any = require("../drawn")
local keep = require("../keep")
local rasters = require("./rasters")
local recording = require("../roblox/backend")

type Image = { width: number, height: number, pixels: buffer, count: number }

local ORANGE, BLUE = Color.valueOf("ffaa55"), Color.valueOf("3355ff")

local names: { string } = {}
for name in Bursts.KINDS do
	table.insert(names, name)
end
table.sort(names)

-- A list as the game's, and sheets whose images are here at once.
local function setup(): (any, any, Image)
	if Vars.content == nil or Vars.content:units().size == 0 then
		-- Some have a liquid's color.
		Vars.content = ContentLoader.new()
		Vars.content:createBaseContent()
	end
	local list = drawn.setupRenderer()
	Vars.state.rules.lighting = false
	local image: Image = { width = 0, height = 0, pixels = buffer.create(0), count = 0 }
	local bursts = Bursts.new(function(width: number, height: number, pixels: buffer, ready: (any) -> ())
		image.width, image.height, image.pixels = width, height, pixels
		image.count += 1
		ready({ Size = { X = width, Y = height } })
	end)
	list.bursts = bursts
	return list, bursts, image
end

local function strengthOf(name: string): number
	return if Bursts.KINDS[name] == Bursts.STRENGTH then 1 else 0
end

local function entityOf(name: string, id: number, age: number, color: any?): any
	local effect = Fx[name]
	return {
		effect = effect,
		id = id,
		time = age,
		lifetime = effect.lifetime,
		rotation = strengthOf(name),
		color = color or ORANGE,
		x = 0,
		y = 0,
	}
end

-- What the game's list has of an entity, as EntityGroup.draw and EffectStateComp.draw have it. True if it drew itself.
local function draw(list: any, entity: any): boolean
	list:begin()
	list:setSort(true)
	local own = list:own(entity)
	if own then
		entity.effect:render(
			entity.id,
			entity.color,
			entity.time,
			entity.lifetime,
			entity.rotation,
			entity.x,
			entity.y,
			entity.data
		)
	end
	list:own(nil)
	list:setSort(false)
	list:finish()
	return own
end

-- Draws an entity until there is a sheet of its kind.
local function warm(list: any, entity: any): boolean
	for _ = 1, 200 do
		if not draw(list, entity) then
			return true
		end
	end
	return false
end

-- What a list has, as numbers: kind, color, and each corner, turned around the middle of the world.
local function shapes(list: any, turn: number): { { number } }
	local cos, sin = math.cos(math.rad(turn)), math.sin(math.rad(turn))
	local out = {}
	for i = 0, list.count - 1 do
		local one = { list:kind(i), list:layer(i) }
		local function add(x: number, y: number)
			table.insert(one, cos * x - sin * y)
			table.insert(one, sin * x + cos * y)
		end
		if list:kind(i) == list.QUAD then
			for n = 0, 3 do
				local x, y = list:corner(i, n)
				add(x, y)
			end
		else
			local x, y, width, height, rotation = list:rect(i)
			add(x, y)
			if list:source(i) ~= Core.atlas:find("circle").texture then
				local angle = math.rad(rotation)
				add(x + math.cos(angle) * width, y + math.sin(angle) * width)
				add(x - math.sin(angle) * height, y + math.cos(angle) * height)
			else
				table.insert(one, width)
			end
		end
		out[i + 1] = one
	end
	return out
end

local function same(got: { { number } }, want: { { number } }, label: string)
	assert.equal(#got, #want, label)
	for n, one in got do
		assert.equal(#one, #want[n], label)
		for i, value in one do
			assert.near(value, want[n][i], 0.05, label)
		end
	end
end

return keep({ Core, Vars }, {
	["a kind goes by its age, its id, its color, and its rotation as its sheet has it"] = function()
		local list = setup()
		list.bursts = nil
		local odd = setmetatable({}, {
			__index = function(_: any, key: any): any
				error(`it reads its data: {tostring(key)}`)
			end,
		})
		for _, name in names do
			local effect, turn = Fx[name], Bursts.KINDS[name]
			for _, part in { 0.05, 0.4, 0.8 } do
				local label = `{name} at {part}`
				local entity = entityOf(name, 7, effect.lifetime * part)
				draw(list, entity)
				local want, turned = shapes(list, 0), shapes(list, 37)
				if turn ~= Bursts.STRENGTH then
					entity.rotation = 37
					draw(list, entity)
					same(shapes(list, 0), if turn == Bursts.TURNS then turned else want, `{label}, its rotation`)
					entity.rotation = 0
				end
				local at = Time.time
				Time.time = at + 33.3
				entity.color, entity.data = BLUE, odd
				draw(list, entity)
				Time.time = at
				same(shapes(list, 0), want, `{label}, its color, its data and the time`)
				entity.x, entity.y, entity.color, entity.data = 0, 0, ORANGE, nil
				local life =
					effect:render(7, ORANGE, entity.time, effect.lifetime, entity.rotation, entity.x, entity.y, nil)
				assert.equal(life, effect.lifetime, label)
			end
		end
	end,

	["a cell looks as what upstream draws"] = function()
		local list, bursts, image = setup()
		local plain = DrawList.new()
		for i, name in names do
			bursts.pixels = 0
			local effect = Fx[name]
			assert.truthy(warm(list, entityOf(name, 0, 0)), `{name} has a sheet`)
			local sheet = bursts.sheets[effect][strengthOf(name)]
			for try = 1, 4 do
				local age = math.floor((try - 0.5 + i % 5 / 10 - 0.2) / 4 * sheet.ages)
				local id = (i + try) % sheet.looks
				local entity = entityOf(name, id, (age + 0.5) / sheet.ages * effect.lifetime)
				local label = `{name}, look {id} at {entity.time}`
				Core.batch = plain
				draw(plain, entity)
				Core.batch = list
				assert.equal(draw(list, entity), false, label)
				if plain.count == 0 then
					assert.equal(list.count, 0, label)
					continue
				end
				assert.equal(list.count, 1, label)
				assert.equal(list:layer(0), plain:layer(0), label)
				local x, y, width, height = list:rect(0)
				local u, v, u2, v2 = list:uv(0)
				local left, top = math.round(u * image.width), math.round(v * image.height)
				local wide, high = math.round(u2 * image.width) - left, math.round(v2 * image.height) - top
				local want = rasters.of(plain, x - width / 2, y + height / 2, wide, high, wide / width)
				local got = rasters.cut(image.pixels, image.width, left, top, wide, high)
				local tint = { list.components(list:color(0)) }
				-- How far off its pixels are together, and how many there are.
				local off, all, gotAll, hue = 0, 0, 0, 0
				for at = 0, wide * high * 4 - 4, 4 do
					local has, wants = (got :: any)[at + 4], (want :: any)[at + 4]
					off += math.abs(has - wants)
					all += wants
					gotAll += has
					for n = 1, 3 do
						hue += math.abs((got :: any)[at + n] * tint[n] / 255 - (want :: any)[at + n]) / 255 / 3
					end
				end
				assert.near(gotAll, all, all * 0.06 + 1.5, `{label}: how much there is`)
				assert.truthy(off <= all * 0.2 + 2, `{label}: {off} of {all} pixels are others`)
				assert.truthy(hue <= all * 0.2 + 2, `{label}: {hue} of {all} pixels have another color`)
			end
		end
	end,

	["most pictures of a burst are as large as the one before"] = function()
		local list, bursts = setup()
		local others, all = 0, 0
		for _, name in
			{ "hitBulletSmall", "shootSmallSmoke", "hitLiquid", "blastExplosion", "burning", "shootSmallFlame" }
		do
			local entity = entityOf(name, 0, 0)
			assert.truthy(warm(list, entity), name)
			local sheet = bursts.sheets[Fx[name]][0]
			for age = 2, sheet.ages do
				if sheet.regions[age] and sheet.regions[age - 1] then
					all += 1
					if sheet.widths[age] ~= sheet.widths[age - 1] or sheet.heights[age] ~= sheet.heights[age - 1] then
						others += 1
					end
				end
			end
		end
		assert.truthy(all > 60 and others * 2 < all, `{others} of {all} are another size`)
	end,

	["an effect has its cell at its place, turned and in its color, and owns it"] = function()
		local list, bursts = setup()
		local entity = entityOf("shootSmall", 5, 2)
		entity.x, entity.y, entity.rotation = 100, 200, 30
		warm(list, entity)
		assert.equal(list.count, 1)
		assert.equal(list.owners[list.order[1] + 1], 1)
		local x, y, width, height, rotation = list:rect(0)
		assert.near(rotation, 30, 1e-3)
		-- A flash that goes forward from the muzzle.
		local cos, sin = math.cos(math.rad(30)), math.sin(math.rad(30))
		local along, across = (x - 100) * cos + (y - 200) * sin, (y - 200) * cos - (x - 100) * sin
		assert.truthy(along > 2, along)
		assert.near(across, 0, 0.3)
		assert.truthy(width > height)
		-- One that doesn't turn is turned by its id, in quarters.
		local seen = {}
		local other = entityOf("hitBulletColor", 0, 4)
		warm(list, other)
		local looks = bursts.sheets[Fx.hitBulletColor][0].looks
		for id = 0, looks * 4 - 1 do
			other.id, other.rotation = id, id * 11
			draw(list, other)
			local _, _, _, _, turned = list:rect(0)
			local u, v = list:uv(0)
			seen[`{u} {v} {turned % 360}`] = true
			assert.equal(turned % 90, 0)
		end
		local count = 0
		for _ in seen do
			count += 1
		end
		assert.equal(count, looks * 4)
		-- Each color its own, as upstream has it at that age.
		for _, color in { ORANGE, BLUE, ORANGE } do
			other.color = color
			draw(list, other)
			local got = bit32.band(list:color(0), 0xffffff)
			list.bursts = nil
			other.time = 4 // 1 + 0.5
			draw(list, other)
			local want = if list:kind(0) == list.QUAD then select(3, list:corner(0, 0)) else list:color(0)
			assert.equal(got, bit32.band(want :: number, 0xffffff))
			list.bursts, other.time = bursts, 4
		end
	end,

	["what has a strength has a sheet for each, up to some"] = function()
		local list, bursts = setup()
		for strength = 1, 12 do
			local entity = entityOf("unitLandSmall", 0, 3)
			entity.rotation = strength / 4
			assert.equal(warm(list, entity), strength <= 8, strength)
		end
		local wide = {}
		for _, strength in { 0.5, 1, 2 } do
			table.insert(wide, bursts.sheets[Fx.unitLandSmall][strength].widths[20])
		end
		assert.truthy(wide[1] < wide[2] and wide[2] < wide[3])
	end,

	["its light is as upstream adds it"] = function()
		local list, bursts = setup()
		local rules, lights = Vars.state.rules, Vars.renderer.lights
		rules.lighting, rules.ambientLight = true, Color.new(0, 0, 0, 0.5)
		-- What was added since, as numbers.
		local function added(): { number }
			local out = {}
			for n = 1, lights.circleIndex do
				local light = lights.circles[n]
				for _, value in { light.x, light.y, light.radius } do
					table.insert(out, value)
				end
				local r, g, b, a = list.components(bit32.band(Num.floatToRawIntBits(light.color), 0xffffffff))
				for _, value in { r / 255, g / 255, b / 255, a / 255 } do
					table.insert(out, value)
				end
			end
			lights.circleIndex = 0
			assert.equal(lights.lights.size, 0)
			return out
		end
		local lit = 0
		for _, name in names do
			bursts.pixels = 0
			assert.truthy(warm(list, entityOf(name, 0, 0)), `{name} has a sheet`)
			-- None is left of when it was made.
			added()
			local sheet = bursts.sheets[Fx[name]][strengthOf(name)]
			for age = 0, sheet.ages - 1, 5 do
				local entity = entityOf(name, age, (age + 0.5) / sheet.ages * sheet.lifetime, BLUE)
				entity.x, entity.y, entity.rotation = 40, -20, if strengthOf(name) == 1 then 1 else 77
				list.bursts = nil
				draw(list, entity)
				local want = added()
				list.bursts = bursts
				assert.equal(draw(list, entity), false)
				local got = added()
				assert.equal(#got, #want, name)
				for n, value in got do
					assert.near(value, want[n], 0.01, `{name} at {age}`)
				end
				lit += if #want > 0 then 1 else 0
			end
		end
		assert.truthy(lit > 30, lit)
	end,

	["an effect draws itself without a sheet, and once it is another than when that was made"] = function()
		local list, bursts, image = setup()
		local entity = entityOf("hitLancer", 0, 3)
		assert.equal(draw(list, entity), true)
		assert.equal(warm(list, entity), true)
		assert.equal(image.count, 1)
		-- One that has another time to live.
		entity.lifetime += 5
		assert.equal(draw(list, entity), true)
		entity.lifetime -= 5
		local effect = Fx.hitLancer
		local renderer, lifetime, layer = effect.renderer, effect.lifetime, effect.layer
		local ok, why = pcall(function()
			effect.renderer = Fx.hitMeltdown.renderer
			assert.equal(draw(list, entity), true, "its renderer")
			assert.equal(warm(list, entity), true)
			assert.equal(image.count, 2)
			effect.renderer = renderer
			assert.equal(draw(list, entity), true, "its renderer again")
			warm(list, entity)
			effect.layer = layer - 20
			assert.equal(draw(list, entity), true, "its layer")
			warm(list, entity)
			assert.near(list:layer(0), layer - 20, 1e-3)
			effect.layer, effect.lifetime = layer, 30
			entity.lifetime = 30
			assert.equal(draw(list, entity), true, "its lifetime")
		end)
		effect.renderer, effect.lifetime, effect.layer = renderer, lifetime, layer
		if not ok then
			error(why, 0)
		end
		-- And one that has none of Fx's.
		local own = entityOf("casing1", 0, 3)
		for _ = 1, 200 do
			assert.equal(draw(list, own), true)
		end
		assert.equal(bursts.sheets[Fx.casing1], nil)
	end,

	["it is made beside the frames, once, and without memory for it an effect goes on drawing itself"] = function()
		local list = setup()
		local works: { () -> () } = {}
		Threads.setBeside(function(run: () -> ())
			table.insert(works, run)
		end)
		local ok, why = pcall(function()
			local entity = entityOf("hitLancer", 0, 3)
			assert.equal(warm(list, entity), false)
			assert.equal(#works, 1)
			-- What the game draws into, and with, is as it was.
			local batch, color = Core.batch, list.colorPacked
			works[1]()
			assert.equal(Core.batch, batch)
			assert.equal(list.colorPacked, color)
			assert.equal(draw(list, entity), false)

			table.clear(works)
			list.bursts = Bursts.new(function() end)
			assert.equal(warm(list, entity), false)
			works[1]()
			assert.equal(warm(list, entity), false)
			assert.equal(#works, 1)
		end)
		Threads.setBeside(nil)
		if not ok then
			error(why, 0)
		end
	end,

	["all sheets together stay under what they may have"] = function()
		local list, bursts = setup()
		for _, name in names do
			warm(list, entityOf(name, 0, 0))
		end
		assert.truthy(bursts.pixels <= 8000000)
		assert.truthy(bursts.pixels > 4000000)
	end,

	["a sprite shows one cell after the other"] = function()
		local list, bursts, image = setup()
		local backend = recording()
		local sprites = SpriteFrame.new(backend, {})
		local entity = entityOf("hitLancer", 0, 0)
		warm(list, entity)
		local seen = {}
		for age = 0, 11 do
			entity.time = age
			draw(list, entity)
			sprites:show(list, -50, -50, 50, 50, 4)
			local visible = backend.visible()
			assert.equal(#visible, 1)
			local one = visible[1]
			local u, v, u2, v2 = list:uv(0)
			assert.equal({ one.u, one.v, one.u2, one.v2 }, { u, v, u2, v2 })
			local x, y, width, height = list:rect(0)
			assert.near(one.x, x, 0.2)
			assert.near(one.y, y, 0.2)
			assert.near(one.width, width, 0.2)
			assert.near(one.height, height, 0.2)
			seen[one] = true
		end
		local count = 0
		for _ in seen do
			count += 1
		end
		assert.equal(count, 1)
		assert.equal(image.count, 1)
		assert.equal(backend.calls.create, 1)
		-- Turned, as in a frame that is drawn askew, it is the same cell.
		sprites:draw(list, -50, -50, 50, 50, 4, 0, { 1, 0, 0, 0, 1, 0, 3, 0, 1 })
		local moved = backend.visible()
		assert.equal(#moved, 1)
		local u, v = list:uv(0)
		assert.equal({ moved[1].u, moved[1].v }, { u, v })
		assert.near(moved[1].x, (list:rect(0)) + 3, 1e-3)
		assert.equal(bursts.pixels, image.width * image.height)
	end,
})
