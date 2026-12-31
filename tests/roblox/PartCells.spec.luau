--!strict
-- Rodustry: original file (GPL-3.0).
-- Which part shows which cell of a sheet (SpriteFrame.celled). To tell a decal of another part of its image is dear in Roblox, and to move a part is
-- not: an animation's next picture is a part that shows it already.

local assert = require("../assert")
local drawn = require("../drawn")
local newBackend = require("./backend")
local Core: any = require("../../src/core/arc/Core")
local Draw = require("../../src/core/arc/graphics/g2d/Draw")
local Rand = require("../../src/core/arc/math/Rand")
local SpriteFrame = require("../../roblox/client/render/SpriteFrame")
local Texture = require("../../src/core/arc/graphics/Texture")
local TextureRegion = require("../../src/core/arc/graphics/g2d/TextureRegion")

local STEPS = 8

local function setup(celled: boolean): (any, any, any, { any })
	local list, backend = drawn.setup(), newBackend()
	local sprites: any = SpriteFrame.new(backend)
	sprites.sized, sprites.celled = true, celled
	local sheet: any = Texture.new(256, 32, "steps")
	sheet.object = {}
	local regions = {}
	for i = 0, STEPS - 1 do
		table.insert(regions, TextureRegion.new(sheet, i * 32, 0, 32, 32))
	end
	return list, sprites, backend, regions
end

local function frame(list: any, sprites: any, draw: () -> ())
	list:begin()
	Draw.reset()
	draw()
	list:finish()
	sprites:show(list, -1000, -1000, 1000, 1000)
end

local function cleanup()
	Core.batch, Core.camera, Core.atlas = nil, nil, nil
end

-- What is seen, in an order that doesn't go by the parts.
local function picture(backend: any): { string }
	local out = {}
	for _, s in backend.visible() do
		table.insert(out, string.format("%.2f %.2f %.3f %.2f %.4f %.4f", s.x, s.y, s.level, s.width, s.u, s.v))
	end
	table.sort(out)
	return out
end

-- Forty that walk through the steps, each from the one that `from` says on.
local function walk(celled: boolean, pictures: number, from: (i: number) -> number): (number, number)
	local list, sprites, backend, regions = setup(celled)
	local told = 0
	for turn = 1, pictures do
		if turn == pictures - 40 then
			told = backend.calls.part or 0
		end
		frame(list, sprites, function()
			for i = 1, 40 do
				Draw.rect(regions[(turn // 3 + from(i)) % STEPS + 1], i * 20 - 400, 0, 16, 16)
			end
		end)
	end
	local parts = (backend.calls.part or 0) - told
	cleanup()
	return parts, #backend.sprites
end

return {
	["steps that come round again are parts that have them already"] = function()
		local function even(i: number): number
			return i
		end
		local before, few = walk(false, 200, even)
		local after, many = walk(true, 200, even)
		assert.truthy(before > 300, `{before} without`)
		assert.equal(few, 40)
		assert.equal(after, 0)
		assert.truthy(many <= 2 * 40 + 64, `{many} parts`)
	end,

	["where many want one step at once there are only so many parts"] = function()
		-- Half of them are at the same one.
		local function together(i: number): number
			return i * i
		end
		local before = walk(false, 200, together)
		local after, many = walk(true, 200, together)
		assert.truthy(after * 5 < before, `{after} of {before}`)
		-- Two for each that shows, and some.
		assert.truthy(many <= 2 * 40 + 64, `{many} parts`)
	end,

	["a late client's pools have no more parts than they show"] = function()
		local list, sprites, backend, regions = setup(true)
		sprites.adds = false
		for turn = 1, 60 do
			frame(list, sprites, function()
				for i = 1, 40 do
					Draw.rect(regions[(turn // 3 + i) % STEPS + 1], i * 20 - 400, 0, 16, 16)
				end
			end)
			if turn == 4 then
				backend.calls.part = 0
			end
		end
		assert.equal(#backend.sprites, 40)
		-- What one shows no longer another takes all the same.
		assert.equal(backend.calls.part, 0)
		cleanup()
	end,

	["the picture is the same, whoever shows it"] = function()
		local rand = Rand.new(5)
		local things: { any } = {}
		local frames: { { any } } = {}
		for turn = 1, 120 do
			for _ = 1, rand:randomInt(0, 6) do
				table.insert(things, {
					x = rand:random(-400, 400),
					y = rand:random(-400, 400),
					size = rand:random(4, 40),
					from = rand:randomInt(1, STEPS),
					born = turn,
				})
			end
			for _ = 1, rand:randomInt(0, math.min(6, #things)) do
				table.remove(things, rand:randomInt(1, #things))
			end
			table.insert(frames, table.clone(things))
		end
		local seen: { { { string } } } = {}
		for _, celled in { false, true } do
			local list, sprites, backend, regions = setup(celled)
			local all = {}
			for turn, now in frames do
				frame(list, sprites, function()
					for _, t in now do
						Draw.rect(regions[(t.from + turn - t.born) % STEPS + 1], t.x, t.y, t.size, t.size)
					end
				end)
				table.insert(all, picture(backend))
			end
			table.insert(seen, all)
			cleanup()
		end
		for turn, now in seen[2] do
			assert.equal(#now, #seen[1][turn])
			for i, line in now do
				assert.equal(line, seen[1][turn][i])
			end
		end
	end,

	["those that nobody wants any more go"] = function()
		local list, sprites, backend, regions = setup(true)
		sprites.keep = 20
		for turn = 1, 100 do
			frame(list, sprites, function()
				for i = 1, 30 do
					Draw.rect(regions[(turn + i) % STEPS + 1], i * 20, 0, 16, 16)
				end
			end)
		end
		for _ = 1, 60 do
			frame(list, sprites, function()
				Draw.rect(regions[1], 0, 0, 16, 16)
			end)
		end
		assert.equal(#backend.visible(), 1)
		assert.truthy(#backend.sprites - (backend.calls.destroy or 0) < 30)
		cleanup()
	end,
}
