--!strict
-- Rodustry: original file (GPL-3.0).
-- The draw list (src/view/DrawList) against upstream's SpriteBatch: scripts of draws on random layers, with runnables
-- among them, come out as the vertices upstream's sorting sent to its mesh (drawlist.json, from
-- tools/extract/VectorsView.java).
local assert = require("../assert")
local Blending = require("../../src/core/arc/graphics/Blending")
local Color = require("../../src/core/arc/graphics/Color")
local Core = require("../../src/core/arc/Core")
local Draw = require("../../src/core/arc/graphics/g2d/Draw")
local DrawList = require("../../src/view/DrawList")
local drawn = require("../drawn")
local keep = require("../keep")
local Fill = require("../../src/core/arc/graphics/g2d/Fill")
local json = require("../../tools/json")
local Lines = require("../../src/core/arc/graphics/g2d/Lines")
local Num = require("../../src/core/java/Num")
local Texture = require("../../src/core/arc/graphics/Texture")
local TextureRegion = require("../../src/core/arc/graphics/g2d/TextureRegion")

local f32 = Num.f32

local vectors = json.decode(require("@lune/fs").readFile("data/upstream/vectors/drawlist.json"))

local function color(v: { number }): Color.Color
	return Color.new():set(f32(v[1]), f32(v[2]), f32(v[3]), f32(v[4]))
end

local function run(script: { any })
	for _, step in script do
		local kind, a, b, c, d, e, f = table.unpack(step)
		if kind == "z" then
			Draw.z(a)
		elseif kind == "color" then
			Draw.color(color(a))
		elseif kind == "mixcol" then
			Draw.mixcol(color(a), f32(a[4]))
		elseif kind == "blend" then
			Draw.blend(drawn.blendings[a])
		elseif kind == "rect" then
			Draw.rect(Core.atlas:find(a), b, c, d, e, f)
		elseif kind == "line" then
			Lines.line(a, b, c, d)
		elseif kind == "flush" then
			Draw.flush()
		else
			assert.equal(kind, "draw")
			Draw.draw(a, function()
				run(b)
			end)
		end
	end
end

local function bits(packed: number): number
	return bit32.band(Num.floatToRawIntBits(packed), 0xffffffff)
end

-- The list's commands as vertices, sprites too.
local function vertices(list: any): { { any } }
	local out = {}
	for i = 0, list.count - 1 do
		local texture = list:source(i)
		local command: { any } = { "q", texture.name, 0, drawn.blendName(list:blend(i)), list:mixColor(i) }
		for n = 0, 3 do
			for _, value in { list:corner(i, n) } do
				table.insert(command, value)
			end
		end
		out[i + 1] = command
	end
	return out
end

return keep({ Core }, {
	["a sprite keeps the part of the texture it was drawn with"] = function()
		local list = drawn.setup()
		Draw.reset()
		local wide = Core.atlas:find("wide")
		local scratch = TextureRegion.new(wide)
		list:begin()
		Draw.sort(true)
		scratch:set(0.25, 0, 0.5, 1)
		Draw.rect(scratch, 0, 0, 8, 8)
		-- Upstream cuts its scratch regions again for the next draw.
		scratch:set(Core.atlas:find("plain"))
		scratch:set(0, 0.5, 1, 0.75)
		Draw.rect(scratch, 0, 0, 8, 8)
		Draw.sort(false)
		list:finish()
		assert.equal(list:source(0).name, "wide")
		assert.equal({ list:uv(0) }, { 0.25, 0, 0.5, 1 })
		local _, _, _, u, v = list:corner(0, 2)
		assert.equal({ u, v }, { 0.5, 0 })
		assert.equal(list:source(1).name, "plain")
		assert.equal({ list:uv(1) }, { 0, 0.5, 1, 0.75 })
	end,

	["a draw has the look of what drew it, however late it is drawn"] = function()
		local list = drawn.setup()
		local region = Core.atlas:find("plain")
		local one, two = { skin = "one" }, { nameStyle = "two" }
		local function draw(look: any, fn: () -> ())
			DrawList.who = look
			fn()
			DrawList.who = nil
		end
		local function at(x: number): () -> ()
			return function()
				Draw.rect(region, x, 0, 8, 8)
			end
		end
		list:begin()
		Draw.reset()
		Draw.sort(true)
		draw(one, function()
			Draw.z(30)
			at(1)()
			Fill.quad(2, 0, 2, 1, 3, 1, 3, 0)
			-- Runs once all is sorted.
			Draw.draw(20, at(3))
		end)
		Draw.draw(10, at(4))
		at(5)()
		draw(two, function()
			Draw.draw(5, at(6))
			at(7)()
			-- What waited isn't two's, also where two has it drawn.
			Draw.flush()
			assert.equal(DrawList.who, two)
			at(8)()
		end)
		Draw.sort(false)
		list:finish()
		local looks = {}
		for i = 0, list.count - 1 do
			local x = if list:kind(i) == list.SPRITE then list:rect(i) else 2
			looks[x] = list:look(i) or false
		end
		assert.equal(looks, { one, one, one, false, false, two, two, two } :: { any })
		list:begin()
		at(1)()
		list:finish()
		assert.equal(list:look(0), nil)
	end,

	["draws sort by layer as upstream's SpriteBatch sorts them"] = function()
		local list = drawn.setup()
		local failures = {}
		local sprites = 0
		for i, case in vectors do
			list:begin()
			Draw.z(0)
			Draw.reset()
			Draw.blend()
			Draw.sort(case.sort)
			run(case.script)
			Draw.flush()
			Draw.sort(false)
			local got = vertices(list)
			for k = 1, math.max(#got, #case.drawn) do
				local mine, java = got[k], case.drawn[k]
				if mine == nil or java == nil then
					table.insert(failures, `script {i}: {#got} draws, Java {#case.drawn}`)
					break
				end
				sprites += 1
				for n, value in java do
					local place = n >= 6 and (n - 6) % 5 ~= 2
					if if place then not drawn.near(mine[n], value) else mine[n] ~= value then
						table.insert(failures, `script {i}, draw {k}, entry {n}: {mine[n]}, Java {value}`)
						break
					end
				end
			end
			assert.equal(
				{ bits(Draw.getColorPacked()), bits(Draw.getMixColorPacked()), drawn.blendName(Draw.getBlend()) } :: any,
				case.after,
				`the state script {i} left`
			)
		end
		assert.none(failures, "differ from Java")
		assert.truthy(sprites > 200, "the scripts draw")
	end,

	["a layer and a sprite in one call are the same as in two"] = function()
		local list = drawn.setup()
		local function lines(
			draw: (z: number, region: any, x: number, y: number, w: number, h: number) -> ()
		): { string }
			list:begin()
			Draw.reset()
			Draw.sort(true)
			for i = 0, 60 do
				local region = Core.atlas:find(if i % 3 == 0 then "plain" else "wide")
				if i % 10 == 0 then
					Draw.color(color({ i / 60, 0.5, 1, 1 - i / 100 }))
				end
				Draw.mixcol(color({ 0.25, 0.5, 1, 1 }), if i % 7 == 3 then 0.5 else 0)
				draw((i * 37 % 61) / 7 - 20, region, i / 3, -i * 1.7, 5 + i % 4, 6)
				-- on the layer that it left
				Draw.rect(region, i, i)
				assert.equal(Draw.z(), f32((i * 37 % 61) / 7 - 20))
			end
			Draw.sort(false)
			Draw.reset()
			local out = {}
			for i = 0, list.count - 1 do
				local parts: { any } =
					{ list:source(i).name, list:kind(i), list:layer(i), list:color(i), list:mixColor(i) }
				for _, value in { list:sprite(i) } do
					table.insert(parts, value)
				end
				for _, value in { list:uv(i) } do
					table.insert(parts, value)
				end
				out[i + 1] = table.concat(parts, " ")
			end
			return out
		end
		local two = lines(function(z, region, x, y, w, h)
			Draw.z(z)
			Draw.rect(region, x, y, w, h)
		end)
		assert.equal(#two, 122)
		assert.equal(table.concat(lines(Draw.rectAt), "\n"), table.concat(two, "\n"))
		-- What raises all layers raises these.
		local function raised(z: number): number
			return z + 3
		end
		Draw.zTransform(raised)
		local high = lines(Draw.rectAt)
		Draw.zTransform(nil)
		assert.truthy(high[1] ~= two[1], "raised")
		assert.equal(#high, 122)
	end,

	["a sprite reads back as its center, size and turn"] = function()
		local list = drawn.setup()
		Draw.reset()
		Draw.z(30)
		Draw.color(1, 0.5, 0, 0.5)
		Draw.blend(Blending.additive)
		Draw.rect("wide", 10, 20, 90)
		-- Around its left end, a quarter turn: the center goes from the right of (10, 20) to above it.
		Draw.rect(Core.atlas:find("wide"), 10, 20, 64, 16, 0, 8, 90)
		assert.equal(list.count, 2)
		assert.equal(list:kind(0), DrawList.SPRITE)
		assert.equal(list:source(0).name, "wide")
		assert.equal({ list:uv(0) }, { 0, 0, 1, 1 })
		assert.equal(list:layer(0), 30)
		assert.truthy(list:blend(0) == Blending.additive)
		assert.equal({ list:rect(0) }, { 10, 20, 64, 16, 90 })
		local x, y, _, _, rotation = list:rect(1)
		assert.near(x, 10 - 32, 1e-4)
		assert.near(y, 20 + 32, 1e-4)
		assert.equal(rotation, 90)
		local r, g, b, a = DrawList.components(list:color(0))
		assert.equal({ r, g, b }, { 255, 127, 0 })
		assert.near(a, 127, 1)
		assert.equal({ DrawList.components(list:mixColor(0)) }, { 0, 0, 0, 0 })
		assert.equal({ DrawList.components(bits(Color.whiteFloatBits)) }, { 255, 255, 255, 255 })
	end,

	["rect gives the middle of the corners, whatever the origin"] = function()
		local list = drawn.setup()
		Draw.reset()
		for i, rotation in { 0, 37, -210, 90 } do
			Draw.rect(Core.atlas:find("plain"), 5, -8, 30, 12, i * 3, 7 - i, rotation)
			local x, y, width, height = list:rect(i - 1)
			local x1, y1 = list:corner(i - 1, 0)
			local x2, y2 = list:corner(i - 1, 2)
			assert.near(x, (x1 + x2) / 2, 1e-4)
			assert.near(y, (y1 + y2) / 2, 1e-4)
			assert.equal({ width, height }, { 30, 12 })
		end
	end,

	["shaders can't change while draws are sorted, except in a runnable"] = function()
		local list = drawn.setup()
		Draw.reset()
		Draw.sort(true)
		assert.errors(function()
			Draw.shader({})
		end, "Shaders cannot be set while sorting is enabled")
		local shader = { name = "s" }
		Draw.draw(1, function()
			Draw.shader(shader)
			Fill.rect(0, 0, 1, 1)
			Draw.shader()
		end)
		Draw.z(0)
		Fill.rect(0, 0, 1, 1)
		Draw.z(2)
		Fill.rect(0, 0, 1, 1)
		Draw.sort(false)
		assert.equal({ list:shader(0) or 0, list:shader(1), list:shader(2) or 0 }, { 0, shader, 0 } :: { any })
	end,

	["a frame that fails among sorted draws leaves the next one whole"] = function()
		local list = drawn.setup()
		Draw.reset()
		list:begin()
		Draw.sort(true)
		Draw.z(5)
		Fill.rect(0, 0, 1, 1)
		Draw.draw(6, function()
			error("a broken effect", 0)
		end)
		Draw.z(7)
		Fill.rect(0, 0, 1, 1)
		assert.errors(function()
			Draw.sort(false)
		end, "a broken effect")
		list:abandon()
		assert.equal(list.count, 0)
		-- This was an error, since the draws were still being sorted.
		list:setShader(nil)
		Draw.sort(true)
		for _, z in { 7, 6, 5 } do
			Draw.z(z)
			Fill.rect(z, 0, 1, 1)
		end
		Draw.sort(false)
		list:finish()
		assert.equal(list.count, 3)
		for i, x in { 5, 6, 7 } do
			assert.equal((list:rect(i - 1)), x)
		end
	end,

	["a list that is sealed says what it said, takes the room it needs, and can't be drawn into"] = function()
		local list = drawn.setup()
		local plain, wide = Core.atlas:find("plain"), Core.atlas:find("wide")
		local pixels = Texture.new("canvas", 8, 8)
		pixels.image = { "pixmap" }
		local painted = TextureRegion.new(pixels)
		local shader = { name = "shader" }
		local look = { skin = "one" }
		-- All that a renderer can read of it.
		local function said(from: any): { any }
			local out: { any } = { from.count, from.owned, from.looked }
			for i = 0, from.count - 1 do
				local kind = from:kind(i)
				local one: { any } = { kind, from:source(i) or false, from:layer(i), drawn.blendName(from:blend(i)) }
				table.insert(one, from:shader(i) or false)
				table.insert(one, from:look(i) or false)
				if from.owned > 0 then
					table.insert(one, from.owners[from.order[i + 1] + 1])
				end
				if kind == list.SPRITE or kind == list.QUAD then
					table.insert(one, from:image(i) or false)
					table.insert(one, from:mixColor(i))
					for n = 0, 3 do
						table.insert(one, { from:corner(i, n) })
					end
				end
				if kind == list.SPRITE then
					table.insert(one, { from:sprite(i) })
					table.insert(one, { from:uv(i) })
				end
				table.insert(out, one)
			end
			return out
		end
		local function rects(count: number)
			for i = 1, count do
				Draw.rect(if i % 3 == 0 then wide else plain, i, 2, 8, 8, i)
			end
		end
		local cases: { [string]: () -> () } = {
			none = function() end,
			alike = function()
				rects(900)
			end,
			sorted = function()
				Draw.sort(true)
				for i = 1, 40 do
					Draw.z(i * 7 % 11)
					Draw.rect(plain, i, 0, 8, 8)
				end
				Draw.sort(false)
			end,
			blended = function()
				rects(3)
				Draw.blend(Blending.additive)
				rects(3)
				Draw.blend()
				rects(3)
			end,
			additive = function()
				Draw.blend(Blending.additive)
				rects(300)
				Draw.blend()
			end,
			shaded = function()
				rects(2)
				Draw.shader(shader)
				rects(2)
				Draw.shader()
				rects(2)
			end,
			painted = function()
				rects(2)
				Draw.rect(painted, 0, 0, 8, 8)
				Fill.quad(2, 0, 2, 1, 3, 1, 3, 0)
				Draw.rect(TextureRegion.new(), 0, 0, 8, 8)
			end,
			owned = function()
				rects(2)
				Core.batch:own({ x = 1, y = 2 })
				DrawList.who = look
				rects(2)
				DrawList.who = nil
				Core.batch:own(nil)
				Core.batch:call({ name = "step" })
			end,
			unflushed = function()
				Draw.sort(true)
				Draw.z(5)
				rects(4)
				Draw.z(2)
				rects(4)
			end,
		}
		-- What is nothing but sprites, in their order, with one blending.
		local packs: { [string]: boolean } = { none = true, alike = true, additive = true }
		local stamps = list:newStamps()
		for name, draw in cases do
			local function fill(): any
				local kept = list:newList()
				Core.batch = kept
				Draw.reset()
				draw()
				Core.batch = list
				return kept
			end
			local open, sealed = fill(), fill():seal()
			open:flush()
			assert.equal(said(sealed), said(open), name)
			assert.equal(buffer.len(sealed.data), sealed.records * 92, name)
			assert.errors(function()
				sealed:draw(plain, 0, 0, 0, 0, 8, 8, 0)
			end)
			-- Nor does one say anything else that is packed, whether it can be or has to be sealed, and the next into the same list.
			local drawnInto = fill()
			local first = drawnInto:pack(stamps)
			assert.equal(drawnInto.count, 0, name)
			Core.batch = drawnInto
			Draw.reset()
			rects(5)
			Core.batch = list
			local second = drawnInto:pack(stamps)
			assert.equal(second.count, 5, name)
			assert.truthy(second.packed ~= nil, name)
			for _, one in { first, first:open() } do
				assert.equal(said(one), said(open), name)
				assert.equal(one.count, open.count, name)
			end
			assert.equal(first.packed ~= nil, packs[name] == true, name)
			assert.errors(function()
				first:draw(plain, 0, 0, 0, 0, 8, 8, 0)
			end)
			-- What another seals later doesn't change it.
			local before = said(sealed)
			local larger = list:newList()
			Core.batch = larger
			rects(3000)
			Core.batch = list
			larger = larger:seal()
			assert.equal(larger.count, 3000)
			assert.equal(said(sealed), before, name)
		end
	end,

	["a list starts empty each frame, grows, and holds a renderer's steps in order"] = function()
		local list = drawn.setup()
		Draw.reset()
		for frame = 1, 2 do
			list:begin()
			assert.equal(list.count, 0)
			for i = 1, 1000 do
				Fill.rect(i, frame, 1, 1)
			end
			list:call({ name = "bloom" })
			list:finish()
			assert.equal(list.count, 1001)
			assert.equal({ list:rect(999) }, { 1000, frame, 1, 1, 0 })
			assert.equal(list:kind(1000), DrawList.CALL)
			assert.equal(list:source(1000), { name = "bloom" })
		end
		-- A frame left unfinished leaves nothing behind.
		Draw.sort(true)
		Fill.rect(0, 0, 1, 1)
		list:begin()
		list:finish()
		Draw.sort(false)
		assert.equal(list.count, 0)
	end,
})
