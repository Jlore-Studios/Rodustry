--!strict
-- Rodustry: original file (GPL-3.0).
-- What the map filters do beyond their tiles, against data/upstream/vectors/filterdraws.json
-- (tools/extract/VectorsMapsFilters.java): the scripts a LogicFilter runs over a world, the line a MirrorFilter draws
-- over the editor's preview, and the blocks that the options offer on a client. GenerateFilter.spec has the rest.

local fs = require("@lune/fs")
local assert = require("../../../assert")
local drawn = require("../../../drawn")
local json = require("../../../../tools/json")
local maptiles = require("../../../maptiles")
local Blocks = require("../../../../src/core/content/Blocks")
local Core = require("../../../../src/core/arc/Core")
local Draw = require("../../../../src/core/arc/graphics/g2d/Draw")
local FilterOption = require("../../../../src/core/maps/filters/FilterOption")
local GenerateFilter = require("../../../../src/core/maps/filters/GenerateFilter")
local LogicFilter = require("../../../../src/core/maps/filters/LogicFilter")
local MirrorFilter = require("../../../../src/core/maps/filters/MirrorFilter")
local Num = require("../../../../src/core/java/Num")
local Rect = require("../../../../src/core/arc/math/geom/Rect")
local Scl = require("../../../../src/core/arc/scene/ui/layout/Scl")
local Tile = require("../../../../src/core/world/Tile")
local Vars = require("../../../../src/core/Vars")
local World = require("../../../../src/core/core/World")

local vectors = json.decode(fs.readFile("data/upstream/vectors/filterdraws.json"))
local float = Num.intBitsToFloat

local function bits(value: number): number
	return Num.floatToRawIntBits(value) % 4294967296
end

local spec: { [string]: () -> () } = {}

spec["a LogicFilter's script leaves the world as Java's does"] = function()
	maptiles.withContent()
	local limit = LogicFilter.maxInstructionsExecution
	assert.equal(limit, 6250000)
	local bad: { string } = {}
	local ok, why = pcall(function()
		for n, case in vectors.logic do
			local world: any = World.new()
			Vars.world = world
			world:setGenerating(true)
			local tiles = world:resize(case.w, case.h)
			for i = 0, case.w * case.h - 1 do
				tiles:seti(i, Tile.new(i % case.w, i // case.w, Blocks.stone, Blocks.air, Blocks.air))
			end
			local filter = LogicFilter.new()
			filter.code = if case.code == json.null then nil else string.gsub(case.code, "|", "\n")
			filter.loop = case.loop
			LogicFilter.maxInstructionsExecution = case.limit
			filter:apply(tiles, GenerateFilter.GenerateInput.new())
			for i = 0, case.w * case.h - 1 do
				local tile = tiles:geti(i)
				if
					tile:floor() ~= maptiles.block(case.palette, case.floor, i)
					or tile:overlay() ~= maptiles.block(case.palette, case.overlay, i)
					or tile:block() ~= maptiles.block(case.palette, case.block, i)
				then
					table.insert(bad, `case {n}, tile {i}`)
				end
			end
		end
	end)
	LogicFilter.maxInstructionsExecution = limit
	if not ok then
		error(why, 0)
	end
	assert.none(bad, "logic")
	assert.equal(#vectors.logic, 10)
end

-- Arc's Image, for what the filter asks of it.
local function imageOf(case: any): any
	local x, y, width, height = float(case.image[1]), float(case.image[2]), float(case.image[3]), float(case.image[4])
	local drawable = {
		getMinWidth = function(): number
			return case.w
		end,
		getMinHeight = function(): number
			return case.h
		end,
	}
	return {
		x = x,
		y = y,
		getDrawable = function(): any
			return if case.none then nil else drawable
		end,
		getWidth = function(): number
			return width
		end,
		getHeight = function(): number
			return height
		end,
	}
end

spec["a MirrorFilter draws Java's line over the preview"] = function()
	local list = drawn.setup()
	local ok, why = pcall(function()
		for n, case in vectors.mirror do
			local filter = MirrorFilter.new()
			if n == 1 then
				assert.equal(
					{ filter.angle, bits(filter.axisX), bits(filter.axisY) },
					{ case.angle, case.axisX, case.axisY }
				)
			end
			filter.angle, filter.axisX, filter.axisY = case.angle, float(case.axisX), float(case.axisY)
			Scl.setProduct(float(case.scl))
			local image = imageOf(case)
			local rect = Rect.new(1, 2, 3, 4)
			MirrorFilter.getDrawRect(image, rect)
			assert.equal(
				{ bits(rect.x), bits(rect.y), bits(rect.width), bits(rect.height) },
				case.rect,
				`case {n}'s rect`
			)

			list:begin()
			Draw.color(1, 0.5, 0.25, 0.5)
			filter:draw(image)
			assert.equal(drawn.difference(list, case.drawn), nil, `case {n}`)
		end

		-- without an image there is nothing to draw on, and without a rect nothing to write
		local rect = Rect.new(1, 2, 3, 4)
		MirrorFilter.getDrawRect(nil, rect)
		assert.equal({ rect.x, rect.y, rect.width, rect.height }, { 0, 0, 0, 0 })
		MirrorFilter.getDrawRect(nil, nil)
		MirrorFilter.getDrawRect(imageOf(vectors.mirror[1]), nil)
	end)
	Scl.setProduct(1)
	Draw.reset()
	drawn.teardownRenderer()
	if not ok then
		error(why, 0)
	end
	assert.equal(#vectors.mirror, 40)
end

spec["on a client the options offer Java's blocks, which have an icon"] = function()
	maptiles.withContent()
	drawn.setup()
	local bad: { string } = {}
	local count = 0
	local icons: { [any]: any } = {}
	for _, block in Vars.content:blocks() do
		icons[block] = block.fullIcon
		block.fullIcon = Core.atlas:find(if block.id % 3 == 0 then "nothing-has-this-name" else "white")
	end
	local headless = Vars.headless
	Vars.headless = false
	local ok, why = pcall(function()
		for name, want in vectors.predicates do
			count += 1
			assert.truthy(#want > 0, name)
			local picked: { [string]: boolean } = {}
			for _, block in want do
				picked[block] = true
			end
			for _, block in Vars.content:blocks() do
				if (FilterOption :: any)[name](block) ~= (picked[block.name] or false) then
					table.insert(bad, `{name}({block.name})`)
				end
			end
		end
	end)
	Vars.headless = headless
	for _, block in Vars.content:blocks() do
		block.fullIcon = icons[block]
	end
	drawn.teardownRenderer()
	if not ok then
		error(why, 0)
	end
	assert.none(bad, "predicates")
	assert.equal(count, 8)
end

spec["a filter's name is the bundle's"] = function()
	local bundle = Core.bundle
	Core.bundle = {
		get = function(_self: any, key: string): string
			return `<{key}>`
		end,
	} :: any
	local names = { LogicFilter.new():name(), MirrorFilter.new():name() }
	Core.bundle = bundle
	assert.equal(names, { "<filter.logic>", "<filter.mirror>" })
end

return maptiles.spec(spec)
