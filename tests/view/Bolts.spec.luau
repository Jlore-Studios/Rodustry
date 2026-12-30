--!strict
-- Rodustry: original file (GPL-3.0).
-- A bullet's two sprites as one (src/view/Bolts): that it looks as the two do, whatever the bullet's age, and that a type is drawn as ever until its
-- image is there, once its colors are others, and where there can be none.
local BasicBulletType: any = require("../../src/core/entities/bullet/BasicBulletType")
local Bolts: any = require("../../src/view/Bolts")
local Color: any = require("../../src/core/arc/graphics/Color")
local ContentLoader: any = require("../../src/core/core/ContentLoader")
local Core: any = require("../../src/core/arc/Core")
local Rand: any = require("../../src/core/arc/math/Rand")
local Vars: any = require("../../src/core/Vars")
local assert = require("../assert")
local drawn: any = require("../drawn")
local keep = require("../keep")

type Pixels = { data: buffer, width: number, height: number }

local function noise(rand: any, width: number, height: number): Pixels
	local data = buffer.create(width * height * 4)
	for at = 0, width * height * 4 - 1 do
		buffer.writeu8(
			data,
			at,
			if at % 4 == 3 and rand:chance(0.4) then rand:random(0, 1) // 1 * 255 else rand:random(0, 255) // 1
		)
	end
	return { data = data, width = width, height = height }
end

local function kindOf(): any
	local kind = BasicBulletType.new(3, 10)
	kind.width, kind.height = 8, 12
	kind.backColor, kind.frontColor = Color.valueOf("ff8800"), Color.valueOf("ffeecc")
	kind.backRegion, kind.frontRegion = Core.atlas:find("circle"), Core.atlas:find("white")
	return kind
end

local function bulletOf(kind: any, age: number): any
	return {
		id = 5,
		type = kind,
		x = 30,
		y = 40,
		time = age * 10,
		fin = function(): number
			return age
		end,
		fout = function(): number
			return 1 - age
		end,
		rotation = function(): number
			return 33
		end,
	}
end

-- How many sprites a bullet is, and the first of them.
local function draw(list: any, kind: any, age: number?): (number, { any })
	list:begin()
	kind:draw(bulletOf(kind, age or 0.3))
	list:finish()
	return list.count, if list.count > 0 then { list:rect(0) } else {}
end

local function setup(read: any?): (any, any)
	if Vars.content == nil then
		-- A bullet type is content too.
		Vars.content = ContentLoader.new()
	end
	local list, rand = drawn.setupRenderer(), Rand.new(4)
	local pixels: { [any]: Pixels } = {}
	local bolts = Bolts.new(read or function(region: any, ready: (Pixels?) -> ())
		pixels[region] = pixels[region] or noise(rand, 12, 12)
		ready(pixels[region])
	end, function(width: number, height: number, _pixels: buffer, ready: (any) -> ())
		ready({ Size = { X = width, Y = height } })
	end)
	BasicBulletType.joined = function(kind: any): any
		return bolts:of(kind)
	end
	return list, bolts
end

return keep({ Core, Vars, BasicBulletType }, {
	["the image is what the two are over anything, mixed as the screen mixes them"] = function()
		local rand = Rand.new(7)
		for round = 1, 6 do
			local back, front = noise(rand, 9, 7), noise(rand, 9, 7)
			local one = Color.new(rand:random(1), rand:random(1), rand:random(1), if round % 2 == 0 then 1 else 0.6)
			local two = Color.new(rand:random(1), rand:random(1), rand:random(1), if round % 3 == 0 then 0.5 else 1)
			local both = Bolts.paint(back, one, front, two)
			assert.equal(both.width, 9)
			assert.equal(both.height, 7)
			for ground = 0, 255, 255 do
				for at = 0, 9 * 7 * 4 - 4, 4 do
					local function over(value: number, from: Pixels, n: number, color: any): number
						local alpha = buffer.readu8(from.data, at + 3) / 255 * color.a
						local tint = if n == 0 then color.r elseif n == 1 then color.g else color.b
						return value * (1 - alpha) + buffer.readu8(from.data, at + n) * tint * alpha
					end
					for n = 0, 2 do
						local want = over(over(ground, back, n, one), front, n, two)
						assert.near(over(ground, both, n, Color.white), want, 2, `round {round}`)
					end
				end
			end
		end
	end,

	["a type whose sprites aren't of one size keeps both"] = function()
		local kind: any = nil
		local list = setup(function(region: any, ready: (Pixels?) -> ())
			ready(noise(Rand.new(1), 4, if region == kind.backRegion then 4 else 5))
		end)
		kind = kindOf()
		for _ = 1, 200 do
			assert.equal(draw(list, kind), 2)
		end
	end,

	["a bullet is one sprite as large and as turned as its two, once its type was seen some times"] = function()
		local list = setup()
		local kind = kindOf()
		local count, before = draw(list, kind)
		assert.equal(count, 2)
		local layer = list:layer(0)
		for _ = 1, 40 do
			draw(list, kind)
		end
		for _, age in { 0, 0.3, 0.9 } do
			count = draw(list, kind, age)
			assert.equal(count, 1)
			local now = { list:rect(0) }
			assert.truthy(list:source(0).object ~= nil)
			assert.equal(list:color(0), 0xfeffffff)
			assert.equal(list:layer(0), layer)
			local own = BasicBulletType.joined
			BasicBulletType.joined = nil
			count, before = draw(list, kind, age)
			BasicBulletType.joined = own
			assert.equal(count, 2)
			assert.equal(now, before)
		end
	end,

	["other colors or sprites are painted anew, and a type without a back is one sprite as ever"] = function()
		local list = setup()
		local kind = kindOf()
		local function warm()
			for _ = 1, 41 do
				draw(list, kind)
			end
			assert.equal(draw(list, kind), 1)
		end
		warm()
		kind.frontColor = Color.valueOf("ff0000")
		assert.equal(draw(list, kind), 2)
		warm()
		kind.frontRegion = kind.backRegion
		assert.equal(draw(list, kind), 2)
		warm()
		Bolts.on = false
		assert.equal(draw(list, kind), 2)
		Bolts.on = true
		local asked = 0
		BasicBulletType.joined = function(): any
			asked += 1
			return nil
		end
		kind.backRegion = Core.atlas:find("nothing-of-that-name")
		assert.equal(draw(list, kind), 1)
		assert.equal(asked, 0)
	end,

	["sprites that can't be read are asked for again, much later, and until then it is as ever"] = function()
		local asked, there = 0, false
		local list = setup(function(_region: any, ready: (Pixels?) -> ())
			asked += 1
			ready(if there then noise(Rand.new(1), 4, 4) else nil)
		end)
		local kind = kindOf()
		for _ = 1, 1000 do
			assert.equal(draw(list, kind), 2)
		end
		assert.equal(asked, 2)
		there = true
		for _ = 1, 5000 do
			draw(list, kind)
		end
		assert.equal(asked, 4)
		assert.equal(draw(list, kind), 1)
	end,
})
