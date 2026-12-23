--!strict
-- Rodustry: original file (GPL-3.0).
-- The map filters (src/core/maps/filters) against Java's, from data/upstream/vectors/filters.json
-- (tools/extract/VectorsMaps.java, over real content in a headless game): what each filter leaves of a patchy map, its
-- fields, flags and options, the noise helpers by float bits, and the three filters that draw from Mathf.rand.
--
-- The tiles here are the port's own, but for their writes: setFloor, setOverlay, setBlock and remove assign the field,
-- which is all that upstream's do to these tiles while a headless world generates.

local fs = require("@lune/fs")
local assert = require("../../../assert")
local json = require("../../../../tools/json")
local Blocks = require("../../../../src/core/content/Blocks")
local FilterOption = require("../../../../src/core/maps/filters/FilterOption")
local GenerateFilter = require("../../../../src/core/maps/filters/GenerateFilter")
local ItemModule = require("../../../../src/core/world/modules/ItemModule")
local ItemStack = require("../../../../src/core/type/ItemStack")
local Items = require("../../../../src/core/content/Items")
local Long = require("../../../../src/core/java/Long")
local Mathf = require("../../../../src/core/arc/math/Mathf")
local MirrorFilter = require("../../../../src/core/maps/filters/MirrorFilter")
local Num = require("../../../../src/core/java/Num")
local Team = require("../../../../src/core/game/Team")
local Tile = require("../../../../src/core/world/Tile")
local Tiles = require("../../../../src/core/world/Tiles")
local Vars = require("../../../../src/core/Vars")
local Vec2 = require("../../../../src/core/arc/math/geom/Vec2")

local classes: { [string]: any } = {
	BlendFilter = require("../../../../src/core/maps/filters/BlendFilter"),
	ClearFilter = require("../../../../src/core/maps/filters/ClearFilter"),
	CoreSpawnFilter = require("../../../../src/core/maps/filters/CoreSpawnFilter"),
	DistortFilter = require("../../../../src/core/maps/filters/DistortFilter"),
	EnemySpawnFilter = require("../../../../src/core/maps/filters/EnemySpawnFilter"),
	LogicFilter = require("../../../../src/core/maps/filters/LogicFilter"),
	MedianFilter = require("../../../../src/core/maps/filters/MedianFilter"),
	MirrorFilter = MirrorFilter,
	NoiseFilter = require("../../../../src/core/maps/filters/NoiseFilter"),
	OreFilter = require("../../../../src/core/maps/filters/OreFilter"),
	OreMedianFilter = require("../../../../src/core/maps/filters/OreMedianFilter"),
	RandomItemFilter = require("../../../../src/core/maps/filters/RandomItemFilter"),
	RiverNoiseFilter = require("../../../../src/core/maps/filters/RiverNoiseFilter"),
	ScatterFilter = require("../../../../src/core/maps/filters/ScatterFilter"),
	SpawnPathFilter = require("../../../../src/core/maps/filters/SpawnPathFilter"),
	TerrainFilter = require("../../../../src/core/maps/filters/TerrainFilter"),
}

local vectors = json.decode(fs.readFile("data/upstream/vectors/filters.json"))
local float, floatBits = Num.intBitsToFloat, Num.floatToRawIntBits

local built: any = nil
local function withContent()
	Vars.init()
	if built == nil then
		Vars.content:createBaseContent()
		Vars.content:init()
		built = Vars.content
	else
		Vars.content = built
	end
end

-- A tile whose writes assign, as a generating world's do.
local GenTile = setmetatable({}, Tile) :: any
GenTile.__index = GenTile

function GenTile.setFloor(self: any, floor: any)
	self.floorField = floor
end

function GenTile.setOverlay(self: any, overlay: any)
	self.overlayField = overlay
end

function GenTile.clearOverlay(self: any)
	self:setOverlay(Blocks.air)
end

function GenTile.setBlock(self: any, block: any)
	self.blockField = block
end

function GenTile.remove(self: any)
	self:setBlock(Blocks.air)
	self.build = nil
end

local function genTile(x: number, y: number): any
	return setmetatable(Tile.new(x, y) :: any, GenTile)
end

-- The palette's block for a layer's character: Java writes the 44th on past the backslash.
local function decodeLayer(layer: string, i: number): any
	local code = string.byte(layer, i + 1)
	if code > 92 then
		code -= 1
	end
	return Vars.content:block(vectors.palette[code - 48 + 1])
end

local function makeTiles(case: any): any
	local tiles = Tiles.new(case.w, case.h)
	for i = 0, case.w * case.h - 1 do
		local tile = genTile(i % case.w, i // case.w)
		tile.floorField = decodeLayer(case.floor, i)
		tile.overlayField = decodeLayer(case.overlay, i)
		tile.blockField = decodeLayer(case.block, i)
		if case.data ~= nil then
			tile:setPackedData(Long.fromHex(case.data[i + 1]))
		end
		tiles:seti(i, tile)
	end
	return tiles
end

local function setFields(filter: any, fields: { [string]: any })
	for name, value in fields do
		local kind = value[1]
		if kind == "F" then
			filter[name] = float(value[2])
		elseif kind == "V" then
			filter[name] = value[2]
		elseif kind == "B" then
			filter[name] = Vars.content:block(value[2])
		end
	end
end

-- Every field Java's filter has, against the port's.
local function checkFields(filter: any, fields: { [string]: any }, label: string, bad: { string })
	for name, value in fields do
		local kind, actual, ok = value[1], filter[name], false
		if kind == "F" then
			ok = type(actual) == "number" and floatBits(actual) % 4294967296 == value[2]
		elseif kind == "V" then
			ok = actual == value[2]
		elseif kind == "B" then
			ok = actual ~= nil and actual.name == value[2]
		elseif kind == "null" then
			ok = actual == nil
		elseif kind == "empty" then
			ok = actual ~= nil and actual.size == 0
		end
		if not ok then
			table.insert(bad, `{label}.{name}: {tostring(actual)}, Java has {tostring(value[2])}`)
		end
	end
end

local function sameBits(actual: number, bits: number): boolean
	return floatBits(actual) % 4294967296 == bits
end

local spec: { [string]: () -> () } = {}

spec["each filter leaves a map as Java's does"] = function()
	withContent()
	local bad: { string } = {}
	local changed: { [string]: boolean } = {}
	for n, case in vectors.cases do
		local tiles = makeTiles(case)
		local filter = classes[case.filter].new()
		setFields(filter, case.fields)
		local input = GenerateFilter.GenerateInput.new()
		input:begin(case.w, case.h, function(x: number, y: number): any
			return tiles:getn(x, y)
		end)
		filter:apply(tiles, input)

		local want = case.after
		if want.floor ~= case.floor or want.overlay ~= case.overlay or want.block ~= case.block then
			changed[case.filter] = true
		end
		local data = case.dataAfter or case.data
		local wrong = 0
		for i = 0, case.w * case.h - 1 do
			local tile = tiles:geti(i)
			local hi, lo = 0, 0
			if data ~= nil then
				hi, lo = Long.fromHex(data[i + 1])
			end
			local gotHi, gotLo = tile:getPackedData()
			if
				tile:floor() ~= decodeLayer(want.floor, i)
				or tile:overlay() ~= decodeLayer(want.overlay, i)
				or tile:block() ~= decodeLayer(want.block, i)
				or gotHi ~= hi
				or gotLo ~= lo
			then
				wrong += 1
			end
		end
		if wrong > 0 then
			table.insert(bad, `case {n} ({case.filter}, {case.w}x{case.h}): {wrong} tiles differ`)
		end
	end
	assert.none(bad, "filters")
	for _, name in
		{
			"BlendFilter",
			"ClearFilter",
			"DistortFilter",
			"MedianFilter",
			"MirrorFilter",
			"NoiseFilter",
			"OreFilter",
			"OreMedianFilter",
			"RiverNoiseFilter",
			"ScatterFilter",
			"TerrainFilter",
		}
	do
		assert.truthy(changed[name], `{name} changes a map`)
	end
end

spec["each filter has Java's fields, flags and options"] = function()
	withContent()
	local bad: { string } = {}
	local count = 0
	for _, case in vectors.classes do
		count += 1
		local filter = classes[case.filter].new()
		checkFields(filter, case.fields, case.filter, bad)
		assert.equal(filter:simpleName(), case.simpleName, case.filter)
		assert.equal(utf8.codepoint(filter:icon()), case.icon, `{case.filter}.icon`)
		assert.equal(filter:isBuffered(), case.buffered, `{case.filter}.isBuffered`)
		assert.equal(filter:isPost(), case.post, `{case.filter}.isPost`)

		local options = filter:options()
		assert.equal(#options, #case.options, `{case.filter}.options`)
		for i, want in case.options do
			local option = options[i]
			local label = `{case.filter}.options[{i}]`
			if want.kind == "" then
				assert.errors(function()
					option:build(nil)
				end, "not yet ported (UI)")
				continue
			end
			assert.equal(getmetatable(option), (FilterOption :: any)[want.kind], `{label} kind`)
			assert.equal(option.name, want.name, `{label}.name`)
			if want.kind == "SliderOption" then
				assert.truthy(sameBits(option.min, want.min), `{label}.min`)
				assert.truthy(sameBits(option.max, want.max), `{label}.max`)
				assert.truthy(sameBits(option.step, want.step), `{label}.step`)
				assert.truthy(sameBits(option.getter(), want.value), `{label}.getter`)
				option.setter(7.75)
			elseif want.kind == "BlockOption" then
				assert.equal(option.supplier().name, want.value, `{label}.supplier`)
				assert.equal(option.filter, (FilterOption :: any)[want.filter], `{label}.filter`)
				option.consumer(Vars.content:block("ice"))
			else
				assert.equal(option.getter(), want.value, `{label}.getter`)
				option.setter(true)
			end
			checkFields(filter, want.after, label, bad)
		end
	end
	assert.none(bad, "fields")
	assert.equal(count, 16)
end

spec["the block filters pick Java's blocks headless, and need the atlas on a client"] = function()
	withContent()
	local bad: { string } = {}
	Vars.headless = true
	for name, want in vectors.predicates do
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
	Vars.headless = false
	assert.none(bad, "predicates")

	local air, stone, wall = Blocks.air, Blocks.stone, Blocks.stoneWall
	assert.truthy(FilterOption.floorsOptional(air))
	assert.equal(FilterOption.floorsOnly(wall), false)
	assert.equal(FilterOption.wallsOnly(stone), false)
	assert.equal(FilterOption.oresOnly(stone), false)
	assert.equal(FilterOption.oresFloorsOptional(wall), false)
	for _, pair in { { "floorsOnly", stone }, { "wallsOnly", wall }, { "oresOnly", Blocks.oreCopper } } :: { any } do
		assert.errors(function()
			(FilterOption :: any)[pair[1]](pair[2])
		end, "not yet ported (the atlas)")
	end
end

spec["the noise helpers match Java's to the bit"] = function()
	local bad: { string } = {}
	for n, case in vectors.noise do
		local filter: any = setmetatable({ seed = case.seed }, GenerateFilter)
		local input = GenerateFilter.GenerateInput.new()
		input.x, input.y = case.ix, case.iy
		local x, y, scl, mag = float(case.x), float(case.y), float(case.scl), float(case.mag)
		local falloff, octaves = float(case.falloff), float(case.octaves)
		local function check(name: string, actual: number)
			if not sameBits(actual, case[name]) then
				table.insert(bad, `{n}.{name}: {actual}, Java has {float(case[name])}`)
			end
		end
		check("offsetNoise", filter:noise(case.offset, input, scl, mag))
		check("inputNoise", filter:noise(input, scl, mag))
		check("inputOctaves", filter:noise(input, scl, mag, octaves, falloff))
		check("noise", filter:noise(x, y, scl, mag, octaves, falloff))
		check("rnoise", filter:rnoise(x, y, scl, mag))
		check("rnoiseOctaves", filter:rnoise(x, y, case.whole, scl, falloff, mag))
		check("chance", filter:getChance(case.ix, case.iy))

		check("coord", MirrorFilter.coord(nil, float(case.axis), case.ix))
		local v = Vec2.new(x, y)
		MirrorFilter.clipHalfLine(nil, v, -scl, -mag, Num.f32(scl + 1), Num.f32(mag + 2))
		check("clipX", v.x)
		check("clipY", v.y)
	end
	assert.none(bad, "noise")
end

spec["the spawn and item filters draw as Java's do"] = function()
	withContent()
	for n, case in vectors.post do
		local label = `post case {n} ({case.filter})`
		local tiles = Tiles.new(20, 20)
		for i = 0, 399 do
			tiles:seti(i, genTile(i % 20, i // 20))
		end
		local placed: { any } = {}
		for _, at in case.placed do
			local x, y, team = at[1], at[2], Team.all[at[4] + 1]
			local block: any = Vars.content:block(at[3])
			local tile = tiles:getn(x, y)
			table.insert(placed, tile)
			if block:isOverlay() then
				tile:setOverlay(block)
				continue
			end
			-- A block's other tiles hold it and its building too, and aren't the building's own tile.
			local build = { team = team, tile = tile, items = ItemModule.new() }
			local offset = (block.size - 1) // 2
			for dx = 0, block.size - 1 do
				for dy = 0, block.size - 1 do
					local other = tiles:getn(x + dx - offset, y + dy - offset)
					other.blockField = block
					other.build = build
				end
			end
		end

		local filter = classes[case.filter].new()
		if case.filter == "RandomItemFilter" then
			filter.chance = float(case.chance)
			filter.drops:add(ItemStack.new(Items.copper, 500))
			filter.drops:add(ItemStack.new(Items.lead, 30))
			filter.drops:add(ItemStack.new(Items.titanium, 4000))
		else
			filter.amount = case.amount
		end
		Mathf.rand:setSeed(case.rand)
		filter:apply(tiles, GenerateFilter.GenerateInput.new())

		for i, tile in placed do
			local want = case.after[i]
			if case.filter == "RandomItemFilter" then
				local items = tile.build.items
				assert.equal(
					{ items:get(Items.copper), items:get(Items.lead), items:get(Items.titanium) },
					want,
					`{label} tile {i}`
				)
			elseif case.filter == "CoreSpawnFilter" then
				assert.equal(tile:block().name, want, `{label} tile {i}`)
			else
				assert.equal(tile:overlay().name, want, `{label} tile {i}`)
			end
		end
		assert.equal(Mathf.rand:nextInt(1000000), case.next, `{label} leaves rand`)
	end
end

spec["a filter copies, and draws a new seed"] = function()
	withContent()
	local filter = classes.NoiseFilter.new()
	filter.seed = 5
	local copy = filter:copy()
	copy.seed = 6
	copy.scl = 1
	assert.equal(filter.seed, 5)
	assert.equal(filter.scl, 40)
	assert.equal(getmetatable(copy), classes.NoiseFilter)

	Mathf.rand:setSeed(1)
	filter:randomize()
	Mathf.rand:setSeed(1)
	assert.equal(filter.seed, Mathf.rand:nextInt(1000000000))
end

spec["what the filters can't do yet says so"] = function()
	withContent()
	local function refuses(name: string, method: string, message: string)
		assert.errors(function()
			local filter = classes[name].new()
			filter[method](filter, nil, nil)
		end, message, `{name}.{method}`)
	end
	refuses("LogicFilter", "apply", "not yet ported (LExecutor)")
	refuses("SpawnPathFilter", "apply", "not yet ported (Astar)")
	refuses("MirrorFilter", "draw", "not yet ported (rendering)")
	refuses("OreFilter", "name", "not yet ported (the bundle)")
	assert.errors(function()
		MirrorFilter.getDrawRect(nil, nil)
	end, "not yet ported (Scaling)")
	assert.errors(function()
		FilterOption.SliderOption
			.new("scale", function(): number
				return 0
			end, function() end, 0, 1)
			:build(nil)
	end, "not yet ported (UI)")
end

spec["an input, a slider and LogicFilter's limit start as Java's"] = function()
	withContent()
	local input = GenerateFilter.GenerateInput.new() :: any
	for _, name in { "x", "y", "width", "height", "packedHi", "packedLo" } do
		assert.equal(input[name], 0, name)
	end
	local slider = FilterOption.SliderOption.new("scl", function(): number
		return 1
	end, function() end, 0, 1)
	assert.equal(slider.displayField, true)
	slider.displayField = false
	assert.equal(slider:display(), slider)
	assert.equal(slider.displayField, true)
	assert.equal(classes.LogicFilter.maxInstructionsExecution, 6250000)
end

return spec
