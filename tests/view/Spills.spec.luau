--!strict
-- Rodustry: original file (GPL-3.0).
-- A puddle as one sprite (src/view/Spills): that it looks as the four circles that upstream draws, that each that can't be one draws itself,
-- and that puddles that stand there are told nothing while others come and go.
local Color: any = require("../../src/core/arc/graphics/Color")
local ContentLoader: any = require("../../src/core/core/ContentLoader")
local Core: any = require("../../src/core/arc/Core")
local DrawList: any = require("../../src/view/DrawList")
local Liquid: any = require("../../src/core/type/Liquid")
local Spills: any = require("../../src/view/Spills")
local SpriteFrame = require("../../roblox/client/render/SpriteFrame")
local Vars: any = require("../../src/core/Vars")
local assert = require("../assert")
local drawn: any = require("../drawn")
local keep = require("../keep")
local rasters = require("./rasters")
local recording = require("../roblox/backend")

type Image = { width: number, height: number, pixels: { buffer } }

local DRY, WET = { isLiquid = false }, { isLiquid = true }

-- The game's list, and puddles whose image is here at once.
local function setup(none: boolean?): (any, any, Image)
	if Vars.content == nil or Vars.content:units().size == 0 then
		Vars.content = ContentLoader.new()
		Vars.content:createBaseContent()
	end
	local list = drawn.setupRenderer()
	Vars.state.rules.lighting = false
	list.filed = true
	local image: Image = { width = 0, height = 0, pixels = {} }
	local spills = Spills.new(function(width: number, height: number, pixels: buffer, ready: (any) -> ())
		image.width, image.height = width, height
		table.insert(image.pixels, pixels)
		if not none then
			ready({ Size = { X = width, Y = height } })
		end
	end)
	list.spills = spills
	return list, spills, image
end

local function puddleOf(liquid: any, amount: number, x: number?, y: number?, floor: any?): any
	return {
		liquid = if type(liquid) == "string" then Vars.content:liquid(liquid) else liquid,
		amount = amount,
		id = 7,
		x = x or 0,
		y = y or 0,
		components = { PuddleComp = true },
		tile = {
			block = function(): any
				return Vars.content:block("air")
			end,
			floor = function(): any
				return floor or DRY
			end,
		},
	}
end

-- A picture of puddles. How many of them drew themselves.
local function draw(list: any, puddles: { any }): number
	list:begin()
	list:setSort(true)
	local own = 0
	for _, puddle in puddles do
		if list:own(puddle) then
			own += 1
			puddle.liquid:drawPuddle(puddle)
		end
	end
	list:own(nil)
	list:setSort(false)
	list:finish()
	return own
end

local function warm(list: any, liquid: string): boolean
	for _ = 1, 100 do
		if draw(list, { puddleOf(liquid, 70) }) == 0 then
			return true
		end
	end
	return false
end

-- A list of one entry for each that a list's files hold.
local function filed(list: any): { any }
	local out = {}
	for i = 0, list.count - 1 do
		if list:kind(i) == list.CELLS then
			local file = list:source(i)
			for n = 1, file.count do
				table.insert(out, { file = file, n = n })
			end
		end
	end
	return out
end

return keep({ Core, Vars }, {
	["one sprite looks as upstream's four circles"] = function()
		local list, _, image = setup()
		local plain = DrawList.new()
		for n, name in { "water", "oil", "slag", "cryofluid", "arkycite" } do
			assert.truthy(warm(list, name), name)
			assert.equal(#image.pixels, n)
			for _, step in { 32, 20, 9 } do
				local label = `{name}, {step}`
				local puddle = puddleOf(name, step / 32 * Spills.FULL)
				Core.batch = plain
				plain:begin()
				puddle.liquid:drawPuddle(puddle)
				plain:finish()
				Core.batch = list
				assert.equal(plain.count, 4, label)
				assert.equal(draw(list, { puddle }), 0, label)
				local all = filed(list)
				assert.equal(#all, 1, label)
				local file, i = all[1].file, all[1].n
				local reach = file.widths[1] / 2
				local want = rasters.of(plain, -reach, reach, image.width, image.height, image.width / file.widths[1])
				local got = rasters.cut(image.pixels[n], image.width, 0, 0, image.width, image.height)
				local tint = { list.components(file.colors[i]) }
				local off, sum, hue = 0, 0, 0
				for at = 0, image.width * image.height * 4 - 4, 4 do
					off += math.abs((got :: any)[at + 4] - (want :: any)[at + 4])
					sum += (want :: any)[at + 4]
					for k = 1, 3 do
						hue += math.abs((got :: any)[at + k] * tint[k] / 255 - (want :: any)[at + k]) / 255 / 3
					end
				end
				assert.truthy(sum > 1000, label)
				assert.truthy(off <= sum * 0.02, `{label}: {off} of {sum} pixels are others`)
				assert.truthy(hue <= sum * 0.02, `{label}: {hue} of {sum} pixels have another color`)
			end
		end
	end,

	["it is never smaller than its puddle, nor a step too large"] = function()
		local list = setup()
		warm(list, "water")
		for amount = 1, 70 do
			draw(list, { puddleOf("water", amount, 30, 40) })
			local one = filed(list)[1]
			local full = math.min(amount / Spills.FULL, 1)
			local size = one.file.widths[1] / 2 / Spills.REACH
			assert.truthy(size >= full - 1e-9 and size < full + 1 / Spills.SIZES + 1e-9, tostring(amount))
			assert.equal(one.file.xs[one.n], 30)
			assert.equal(one.file.ys[one.n], 40)
		end
		assert.equal(draw(list, { puddleOf("water", 0) }), 0)
		assert.equal(#filed(list), 0)
	end,

	["one that can't be one sprite draws itself"] = function()
		local list = setup()
		warm(list, "water")
		assert.equal(draw(list, { puddleOf("water", 50, 0, 0, WET) }), 1)
		assert.equal(draw(list, { puddleOf("water", 50) }), 0)
		Spills.on = false
		assert.equal(draw(list, { puddleOf("water", 50) }), 1)
		Spills.on = true
		-- One with a drawing of its own never gets an image, nor does one that is seen through.
		local own = setmetatable({
			drawPuddle = function(self: any, puddle: any)
				Liquid.drawPuddle(self, puddle)
			end,
		}, { __index = Vars.content:liquid("water") })
		local clear = setmetatable({ color = Color.new(1, 0, 0, 0.5) }, { __index = Vars.content:liquid("water") })
		for _ = 1, 100 do
			assert.equal(draw(list, { puddleOf(own, 50), puddleOf(clear, 50), puddleOf("neoplasm", 50) }), 3)
		end
		list = setup(true)
		assert.equal(warm(list, "water"), false)
	end,

	["it shines as ever"] = function()
		local list = setup()
		warm(list, "slag")
		local lights, was = {}, Vars.renderer.lights
		Vars.state.rules.lighting = true
		Vars.renderer.lights = {
			enabled = function(): boolean
				return true
			end,
			add = function(_self: any, ...: any)
				table.insert(lights, { ... })
			end,
		}
		local puddle = puddleOf("slag", 33, 5, 6)
		local mine = draw(list, { puddle })
		Spills.on = false
		local its = draw(list, { puddle })
		Spills.on = true
		Vars.renderer.lights, Vars.state.rules.lighting = was, false
		assert.equal(mine, 0)
		assert.equal(its, 1)
		assert.equal(#lights, 2)
		assert.equal(#lights[1], #lights[2])
		for i, value in lights[2] do
			assert.equal(lights[1][i], value)
		end
	end,

	["puddles are a sprite each, and those that stay are told nothing"] = function()
		local list = setup()
		local backend = recording()
		local frame = SpriteFrame.new(backend)
		local puddles = {}
		for i = 1, 60 do
			table.insert(
				puddles,
				puddleOf(if i % 2 == 0 then "water" else "oil", 30 + i % 7 * 5, i * 7 - 210, i % 9 * 7)
			)
		end
		local function show()
			assert.equal(draw(list, puddles), 0)
			backend.calls = {}
			frame:show(list, -400, -400, 400, 400, 4)
		end
		for _ = 1, 100 do
			draw(list, puddles)
		end
		show()
		assert.equal(#backend.visible(), 60)
		show()
		assert.equal(next(backend.calls), nil)
		-- One that dries up in their midst takes its own sprite with it, and nobody else is told.
		table.remove(puddles, 20)
		show()
		assert.equal(#backend.visible(), 59)
		assert.equal(backend.calls.hide, 1)
		backend.calls.hide = nil
		assert.equal(next(backend.calls), nil)
		-- And a new one is only its own.
		table.insert(puddles, 5, puddleOf("water", 70, 300, 0))
		show()
		assert.equal(#backend.visible(), 60)
		assert.equal(backend.calls.moved, 1)
		-- Of two liquids the one with the higher number is on top.
		local levels: { [number]: number } = {}
		for _, sprite in backend.visible() do
			for _, puddle in puddles do
				if puddle.x == sprite.x and puddle.y == sprite.y then
					local id = puddle.liquid.id
					assert.equal(levels[id] or sprite.level, sprite.level)
					levels[id] = sprite.level
				end
			end
		end
		local water, oil = Vars.content:liquid("water").id, Vars.content:liquid("oil").id
		assert.truthy(water < oil and levels[water] < levels[oil])
	end,
})
