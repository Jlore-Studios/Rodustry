--!strict
-- Rodustry: original file (GPL-3.0).
-- What a conveyor draws is what Conveyor.java's draw() does, written out here step by step with a float for each of Java's: the same
-- sprites, on the same layers and in the same places, to the bit. Ours has the angle's sums ready by rotation, adds in vectors, and hands
-- an item's layer and sprite over in one call. The layer it leaves is Java's too. What a host draws itself of the items (Conveyor.rows) is left out,
-- and no more.
local Api = require("../../../../../src/api")
local assert = require("../../../../assert")
local Conveyor = require("../../../../../src/core/world/blocks/distribution/Conveyor")
local Core = require("../../../../../src/core/arc/Core")
local Draw = require("../../../../../src/core/arc/graphics/g2d/Draw")
local drawn = require("../../../../drawn")
local Geometry = require("../../../../../src/core/arc/math/geom/Geometry")
local keep = require("../../../../keep")
local Layer = require("../../../../../src/core/graphics/Layer")
local Mathf = require("../../../../../src/core/arc/math/Mathf")
local Num = require("../../../../../src/core/java/Num")
local Rand = require("../../../../../src/core/arc/math/Rand")
local Texture = require("../../../../../src/core/arc/graphics/Texture")
local TextureRegion = require("../../../../../src/core/arc/graphics/g2d/TextureRegion")
local Time = require("../../../../../src/core/arc/util/Time")
local Vars = require("../../../../../src/core/Vars") :: any

local f32, tilesize = Num.f32, Vars.tilesize
local SliceMode = require("../../../../../src/core/world/blocks/Autotiler").SliceMode

local function java(self: any)
	local block, x, y, rotation = self.block, self.x, self.y, self.rotation
	local frame = if self.enabled and self.clogHeat <= 0.5
		then Num.toInt(math.fmod(f32(f32(f32(f32(Time.time * block.speed) * 8) * self.timeScale) * self.efficiency), 4))
		else 0
	Draw.z(Layer.blockUnder)
	for i = 0, 3 do
		if bit32.band(self.blending, bit32.lshift(1, i)) ~= 0 then
			local dir = rotation - i
			Draw.rect(
				block:sliced(block.regions[1][frame + 1], if i ~= 0 then SliceMode.bottom else SliceMode.top),
				x + Geometry.d4x(dir) * tilesize * 0.75,
				y + Geometry.d4y(dir) * tilesize * 0.75,
				if i == 0 then rotation * 90 else dir * 90
			)
		end
	end
	Draw.z(Layer.block - 0.2)
	Draw.rect(
		block.regions[self.blendbits + 1][frame + 1],
		x,
		y,
		tilesize * self.blendsclx,
		tilesize * self.blendscly,
		rotation * 90
	)
	Draw.z(Layer.block - 0.1)
	local layer = f32(Layer.block - f32(0.1))
	local wwidth, wheight, scaling = Vars.world:unitWidth(), Vars.world:unitHeight(), f32(0.01)
	local radians = f32(rotation * 90 * Mathf.degreesToRadians)
	local cos, sin = Mathf.cos(radians), Mathf.sin(radians)
	for i = 1, self.len do
		local across = f32(f32(self.xs[i] * tilesize) / 2)
		local ix =
			f32(f32(x + f32(f32(tilesize * cos) * self.ys[i])) + f32(f32(-tilesize / 2 * cos) - f32(across * sin)))
		local iy =
			f32(f32(y + f32(f32(tilesize * sin) * self.ys[i])) + f32(f32(-tilesize / 2 * sin) + f32(across * cos)))
		Draw.z(f32(layer + f32(f32(f32(ix / wwidth) + f32(iy / wheight)) * scaling)))
		Draw.rect(self.ids[i].fullIcon, ix, iy, Vars.itemSize, Vars.itemSize)
	end
end

-- Every sprite with all that is said of it.
local function read(list: any): { string }
	local out = {}
	for i = 0, list.count - 1 do
		local parts: { any } = { list:source(i).name, list:kind(i), list:layer(i), list:color(i), list:mixColor(i) }
		for _, values in { { list:sprite(i) }, { list:uv(i) } } do
			for _, value in values do
				table.insert(parts, string.format("%.17g", value + 0))
			end
		end
		out[i + 1] = table.concat(parts, " ")
	end
	return out
end

local function frame(list: any, draw: () -> ()): { string }
	list:begin()
	Draw.reset()
	list:setSort(true)
	draw()
	-- on the layer that it leaves
	Draw.rect(Core.atlas:find("plain"), 0, 0)
	list:setSort(false)
	list:finish()
	return read(list)
end

return keep({ Core, Time, Conveyor }, {
	["a conveyor draws what Java's does"] = function()
		local rand = Rand.new(5)
		local blocks: { any } = {}
		for x = 3, 36 do
			for y = 3, 26 do
				if rand:randomInt(4) > 0 then
					local name = if rand:randomInt(3) == 0 then "armored-conveyor" else "titanium-conveyor"
					table.insert(blocks, { block = name, x = x, y = y, rotation = rand:randomInt(3), team = "sharded" })
				end
			end
		end
		local world = Api.createWorld({
			map = { width = 41, height = 30, blocks = blocks } :: any,
			mode = "sandbox",
			seed = 1,
		})
		local list = drawn.setup()
		local function region(name: string, width: number, height: number): any
			return TextureRegion.new(Texture.new(name, width, height), 0, 0, width, height)
		end
		local items = {}
		for _, item in Vars.content:items() do
			item.fullIcon = region(item.name, 32, 32)
			table.insert(items, item)
		end
		local slices, turned, left = 0, 0, 0
		for name in { ["armored-conveyor"] = true, ["titanium-conveyor"] = true } do
			local block = Vars.content:block(name)
			block.regions = {}
			for blend = 1, 5 do
				block.regions[blend] = {}
				for at = 1, 4 do
					block.regions[blend][at] = region(`{name}-{blend}-{at}`, 32, 32)
				end
			end
		end
		for _, given in blocks do
			local build = Vars.world:tile(given.x, given.y).build
			assert.truthy(Conveyor.instanceOf(build.block))
			build.len = rand:randomInt(3)
			for i = 1, build.len do
				build.ids[i] = items[1 + rand:randomInt(#items - 1)]
				build.xs[i] = if rand:randomInt(1) == 0 then 0 else f32(rand:randomInt(2000) / 1000 - 1)
				build.ys[i] = f32(rand:randomInt(100000) / 100000)
			end
			build.clogHeat = rand:randomInt(10) / 10
			build.timeScale = 1 + rand:randomInt(3) / 2
			build.enabled = rand:randomInt(9) > 0
			if rand:randomInt(2) == 0 then
				-- as beside a block whose sprite isn't square
				build.blending = rand:randomInt(15)
			end
			Time.time = f32(rand:randomInt(1000000) / 7)
			local ours = frame(list, function()
				build:draw()
			end)
			local theirs = frame(list, function()
				java(build)
			end)
			assert.equal(#ours, #theirs)
			for i, line in theirs do
				assert.equal(ours[i], line, `{given.block} at {given.x}, {given.y}`)
			end
			-- A host draws the first or the last two of its items, on a layer among theirs.
			local first, asked = 1 + rand:randomInt(1), 0
			local ids = build.ids
			-- Which of three are left has to be clear by their names.
			local two = build.len > first
				and (build.len < 3 or ids[4 - first] ~= ids[first] and ids[4 - first] ~= ids[2])
			local function named(line: string, name: string): boolean
				return string.sub(line, 1, #name + 1) == name .. " "
			end
			local plain = Core.atlas:find("plain")
			Conveyor.rows = function(own: any, layer: number): (number, number)
				assert.truthy(own == build and layer == f32(Layer.block - f32(0.1)))
				asked += 1
				if not two then
					return 0, 0
				end
				Draw.z(layer)
				return first, first + 1
			end
			local others = frame(list, function()
				build:draw()
			end)
			Conveyor.rows = nil
			assert.equal(asked, if build.len > 1 then 1 else 0)
			local want = {}
			for _, line in theirs do
				if two and (named(line, ids[first].name) or named(line, ids[first + 1].name)) then
					left += 1
				elseif not named(line, plain.texture.name) then
					table.insert(want, line)
				end
			end
			for at = #others, 1, -1 do
				if named(others[at], plain.texture.name) then
					table.remove(others, at)
				end
			end
			assert.equal(others, want, `{given.block} at {given.x}, {given.y}, without two`)
			slices += if build.blending ~= 0 then 1 else 0
			turned += if build.blendbits ~= 0 then 1 else 0
		end
		world:close()
		assert.truthy(slices > 20 and turned > 20, `{slices} with a slice, {turned} turned`)
		assert.truthy(left > 100, `{left} were left to the host`)
	end,
})
