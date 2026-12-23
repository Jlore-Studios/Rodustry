--!strict
-- Rodustry: original file (GPL-3.0).
-- What the production lane's blocks draw, against Java: replays data/upstream/vectors/productiondraws.json, which
-- tools/extract/VectorsProduction.java's Draws writes (its comments say what each part holds). Every sprite must be the
-- same one, in the same order, on the same layer, in the same color to the bit, and in the same place within what
-- drawn.near allows.
--
-- STANDINS holds what still isn't ported, and does what the Java does for the blocks here: drawPlaceText (fonts) and
-- the power nodes' lasers. Take each off once it is ported. The rest of Block's and BuildingComp's drawing, and what
-- load finds, are the real ones.

local Block: any = require("../src/core/world/Block")
local BuildPlan: any = require("../src/core/entities/units/BuildPlan")
local Color = require("../src/core/arc/graphics/Color")
local ContentType = require("../src/core/ctype/ContentType")
local Core: any = require("../src/core/arc/Core")
local Draw = require("../src/core/arc/graphics/g2d/Draw")
local DrawList = require("../src/view/DrawList")
local Drill = require("../src/core/world/blocks/production/Drill")
local I18NBundle = require("../src/core/arc/util/I18NBundle")
local Layer = require("../src/core/graphics/Layer")
local LightRenderer = require("../src/core/graphics/LightRenderer")
local Liquid = require("../src/core/type/Liquid")
local Lod = require("../src/core/graphics/Lod")
local Mathf = require("../src/core/arc/math/Mathf")
local Num = require("../src/core/java/Num")
local Seq = require("../src/core/arc/struct/Seq")
local Sprites = require("../src/view/Sprites")
local Team = require("../src/core/game/Team")
local Texture = require("../src/core/arc/graphics/Texture")
local Tile: any = require("../src/core/world/Tile")
local Tiles: any = require("../src/core/world/Tiles")
local Time = require("../src/core/arc/util/Time")
local Vars: any = require("../src/core/Vars")
local World = require("../src/core/core/World")
local drawn = require("./drawn")
local json = require("../tools/json")
local replay = require("./productionreplay")
local fs = require("@lune/fs")

local f32 = Num.f32

local draws = {}

local NULL = "null"
local java: any = json.decode(fs.readFile("data/upstream/vectors/productiondraws.json"), { null = NULL } :: any)
draws.java = java

local scratch = buffer.create(4)
local function toFloat(bits: number): number
	buffer.writeu32(scratch, 0, bits)
	return buffer.readf32(scratch, 0)
end

function draws.block(name: string): any
	local found = Vars.content:block(name)
	if found == nil or found.name ~= name then
		error(`no block {name}`, 2)
	end
	return found
end

-- The port's region for what VectorsProduction.regions wrote.
local function toRegions(value: any): any
	if type(value) == "string" then
		return Core.atlas:find(value)
	end
	local out = {}
	for i, item in value do
		out[i] = toRegions(item)
	end
	return out
end

local texts: { any } = {}

local STANDINS: { [any]: { [string]: any } } = {
	[Block] = {
		drawPlaceText = function(_self: any, text: string, x: number, y: number, valid: boolean): number
			table.insert(texts, { text, x, y, valid } :: { any })
			return 24.5
		end,
		-- the power nodes a block would link to: the maps have none
		drawPotentialLinks = function() end,
	},
}

-- A draw list that also takes the floor renderer's vertices, which have no mix color (VectorsProduction's Recorder).
local function newList(): any
	local list = DrawList.new()
	local drawVertices = list.drawVertices
	list.drawVertices = function(self: any, texture: any, vertices: { number }, offset: number, count: number)
		if count == 20 then
			local full: { number } = {}
			for corner = 0, 3 do
				for i = 1, 5 do
					full[corner * 6 + i] = vertices[offset + corner * 5 + i]
				end
				full[corner * 6 + 6] = 0
			end
			vertices, offset, count = full, 0, 24
		end
		drawVertices(self, texture, vertices, offset, count)
	end
	return list
end

-- The blocks of the "crafters" cases.
local crafts: { [string]: boolean } = {}
for _, case in java.builds.crafters do
	crafts[case.block] = true
end

local atlas: any = nil

-- Every block of the vectors, loaded, with Vars and Core as Draws sets them. Undone afterwards.
function draws.with(fn: () -> ())
	replay.launch()
	if atlas == nil then
		atlas = Sprites.atlas()
		for _, r in java.extra do
			atlas:addRegion(r[1], Texture.new(r[1], r[2], r[3]), 0, 0, r[2], r[3])
		end
		atlas:setErrorRegion("error")
	end
	local saved: { { any } } = {}
	local function set(at: any, name: string, value: any)
		table.insert(saved, { at, name, rawget(at, name) })
		at[name] = value
	end
	set(Core, "atlas", atlas)
	set(Core, "batch", newList())
	set(Core, "bundle", I18NBundle.createEmptyBundle())
	for key, text in
		{
			["bar.drillspeed"] = "speed {0}",
			["bar.drilltierreq"] = "tier",
			["bar.efficiency"] = "efficiency {0}",
			["bar.yield"] = "yield {0}",
		}
	do
		Core.bundle:getProperties():put(key, text)
	end
	set(Draw, "sclField", 0.25)
	set(Vars, "headless", true)
	set(Vars, "world", World.new())
	set(Vars, "emptyTile", Vars.emptyTile or Tile.new(32767 - 20, 32767 - 20))
	set(Time, "time", 0)
	set(Time, "globalTime", 0)
	set(Time, "delta", 1)
	set(Lod, "l2", true)
	set(Lod, "alpha2", 1)
	for class, methods in STANDINS do
		for name, method in methods do
			set(class, name, method)
		end
	end
	table.clear(texts)
	replay.takeMade()
	-- The content is shared with the other specs, which run without a view: what loading adds to it goes again.
	local loaded: { [any]: any } = {}
	for _, block in Vars.content:blocks() do
		loaded[block] = table.clone(block)
	end
	for _, full in java.fulls do
		local content = Vars.content:getByName(ContentType[full[1]], full[2])
		loaded[content] = table.clone(content)
	end

	local ok, err = pcall(function()
		Vars.headless = false
		for _, block in Vars.content:blocks() do
			if java.regions[block.name] ~= nil or crafts[block.name] then
				block:load()
			end
		end
		Vars.headless = true
		for _, full in java.fulls do
			Vars.content:getByName(ContentType[full[1]], full[2]).fullIcon = toRegions(full[3])
		end
		fn()
	end)
	for content, before in loaded do
		for field in content do
			if before[field] == nil then
				content[field] = nil
			end
		end
		for field, value in before do
			content[field] = value
		end
	end
	for i = #saved, 1, -1 do
		local s = saved[i]
		s[1][s[2]] = s[3]
	end
	if not ok then
		error(err, 0)
	end
end

local function start()
	Draw.reset()
	Draw.blend()
	Draw.z(Layer.block)
	Core.batch:begin()
end

-- What the last draws left on the list, against Java's: its commands, and the color and the layer they leave.
local function matches(label: string, want: { any }, from: number)
	local difference = drawn.difference(Core.batch, want[from])
	if difference ~= nil then
		error(`{label}: {difference}`, 0)
	end
	local color, z = Num.floatToRawIntBits(Draw.getColorPacked()) % 4294967296, Draw.z()
	if color ~= want[from + 1] or z ~= f32(want[from + 2]) then
		error(`{label}: leaves the color {color} and the layer {z}, not {want[from + 1]} and {want[from + 2]}`, 0)
	end
end

local function describe(value: any): any
	if value == nil then
		return NULL
	elseif value.u == nil then
		local out: { any } = {}
		for i, item in value do
			out[i] = describe(item)
		end
		return out
	elseif value.name ~= nil then
		return value.name
	end
	return { value.texture.name, value.u, value.v, value.u2, value.v2, value.width, value.height, value.scale }
end

-- A list Java leaves full of nulls (sizedRegions has no squares of size 0) is an empty one in the port: both show as [].
local function show(value: any): string
	if type(value) == "table" then
		local out = {}
		local empty = true
		for i, item in value do
			out[i] = show(item)
			empty = empty and item == NULL
		end
		if empty then
			return "[]"
		end
		return `[{table.concat(out, ", ")}]`
	end
	return tostring(if type(value) == "number" then f32(value) else value)
end

local function same(label: string, got: any, want: any)
	local a, b = show(got), show(want)
	if a ~= b then
		error(`{label}: {a}, not {b}`, 0)
	end
end

function draws.regions()
	for name, fields in java.regions do
		local block = draws.block(name)
		for field, value in fields do
			same(`{name}.{field}`, describe(block[field]), value)
		end
	end
end

function draws.icons()
	for name, icons in java.icons do
		same(`{name}.icons()`, describe(draws.block(name):icons()), icons)
	end
end

local function setMap(w: number, h: number, map: { any })
	local world = Vars.world
	-- as Logic.reset does
	world.tiles = Tiles.new(0, 0)
	world:resize(w, h)
	world.tiles:fill()
	world.floorChanges, world.tileChanges = 1, 1
	for i, cell in map do
		local tile = world.tiles:geti(i - 1)
		tile.floorField, tile.overlayField, tile.blockField =
			draws.block(cell[1]), draws.block(cell[2]), draws.block(cell[3])
		tile.data, tile.extraData, tile.overlayData = cell[4], cell[5], cell[6]
	end
end

-- CacheLayer's class pulls in more than its two names need, so the caller hands them over.
function draws.map(map: any, layers: { [string]: any })
	setMap(map.w, map.h, map.map)
	Time.time = toFloat(map.time)
	for _, draw in map.draws do
		local what, tile = draw[1], Vars.world:tile(draw[2], draw[3])
		local names = `{tile:floor().name} {tile:overlay().name} {tile:block().name}`
		start()
		if what == "floor" then
			tile:floor():drawBase(tile)
		elseif what == "block" then
			tile:block():drawBase(tile)
		else
			tile:floor():drawNonLayer(tile, layers[what])
		end
		matches(`{what} at {tile.x}, {tile.y} ({names})`, draw, 4)
	end
end

-- The draws of the maps' tiles that have this block, as a test of their own. It must have some.
function draws.of(name: string)
	local count = 0
	draws.with(function()
		for _, map in java.maps do
			local some = {}
			for _, draw in map.draws do
				local cell = map.map[draw[3] * map.w + draw[2] + 1]
				if
					(draw[1] == "floor" and (cell[1] == name or cell[2] == name))
					or (draw[1] == "block" and cell[3] == name)
				then
					table.insert(some, draw)
				end
			end
			if #some > 0 then
				count += #some
				draws.map({ w = map.w, h = map.h, time = map.time, map = map.map, draws = some }, {})
			end
		end
	end)
	if count == 0 then
		error(`Java drew no {name}`, 2)
	end
end

function draws.vents(newState: (tile: any, floor: any) -> any)
	local map = table.create(64, { "stone-vent", "air", "air", 0, 0, 0 } :: any)
	map[3 * 8 + 2 + 1] = { "stone-vent", "air", "boulder", 0, 0, 0 }
	setMap(8, 8, map)
	local state: any = nil
	for i, want in java.vents do
		if (i - 1) % 5 == 0 then
			local tile = Vars.world:tile(want[1], want[2])
			state = newState(tile, tile:floor())
		end
		Time.delta = toFloat(want[3])
		state.floor:renderUpdate(state)
		same(
			`vent {want[1]}, {want[2]}, update {i}`,
			{ Num.floatToRawIntBits(state.data) % 4294967296, replay.takeMade() } :: { any },
			{ want[4], want[5] }
		)
	end
end

local function newPlan(x: number, y: number, rotation: number, block: any, config: any?): any
	return BuildPlan.new(x, y, rotation, block, config)
end

function draws.plans()
	setMap(8, 8, table.create(64, { "air", "air", "air", 0, 0, 0 } :: any))
	for _, want in java.plans do
		local block = draws.block(want[1])
		local config = want[5]
		if config == NULL then
			config = nil
		elseif config[1] ~= "String" then
			config = tonumber(config[2])
		else
			config = config[2]
		end
		local plan = newPlan(want[2], want[3], want[4], block, config)
		plan.animScale = toFloat(want[7])
		start()
		Draw.alpha(f32(0.6))
		if want[6] == "region" then
			block:drawPlanRegion(plan, Seq.new())
		else
			block:drawPlan(plan, Seq.new(), want[6] == "valid", f32(0.7))
		end
		matches(`{want[1]}'s plan with {show(want[5])} ({want[6]})`, want, 8)
	end
end

function draws.overlays()
	for _, want in java.overlays do
		start()
		draws.block(want[1]):drawOverlay(33.5, -7, want[2])
		matches(`{want[1]}'s overlay, rotation {want[2]}`, want, 3)
	end
end

-- The port's names for the fields Java's builds set.
local FIELDS: { [string]: string } = { warmup = "warmupField" }

local function halves(hex: string): (number, number)
	return tonumber(string.sub(hex, 1, 8), 16) :: number, tonumber(string.sub(hex, 9, 16), 16) :: number
end

local function randomState(): { string }
	local out = {}
	for half = 0, 1 do
		local hi, lo = Mathf.rand:getState(half)
		out[half + 1] = if hi == 0 then string.format("%x", lo) else string.format("%x%08x", hi, lo)
	end
	return out
end

function draws.builds()
	setMap(java.builds.side, java.builds.side, java.builds.map)
	for i, case in java.builds.cases do
		local block = draws.block(case.block)
		local tile = Vars.world:tile(case.x, case.y)
		tile:setBlock(block, Team.sharded, case.rotation)
		local build = tile.build
		build.id = case.id
		Time.time = toFloat(case.time)
		for name, bits in case.fields do
			local field = if build[FIELDS[name] or name] ~= nil and type(build[name]) ~= "number"
				then FIELDS[name] or name
				else name
			assert(type(build[field]) == "number", `{case.block} has no field {field}`)
			build[field] = toFloat(bits)
		end
		if case.liquid ~= NULL and case.liquid ~= 0 then
			build.liquids:set(Vars.content:getByName(ContentType.liquid, "slag"), toFloat(case.liquid))
		end
		if case.payload then
			build.tile = Vars.emptyTile
		end
		Lod.l2, Lod.alpha2 = case.l2, toFloat(case.alpha2)
		local spin, mine = block.drawSpinSprite, block.drawMineItem
		if Drill.instanceOf(block) then
			block.drawSpinSprite, block.drawMineItem = case.spin and spin, case.mine and mine
		end
		local hi1, lo1 = halves(case.rand[1])
		local hi2, lo2 = halves(case.rand[2])
		Mathf.rand:setState(hi1, lo1, hi2, lo2)
		start()
		build:draw()
		local label = `building {i} ({case.block}, rotation {case.rotation})`
		matches(label, case.drawn, 1)
		same(`{label}: the random state`, randomState(), case.after)
		block.drawSpinSprite, block.drawMineItem = spin, mine
		build.tile = tile
		tile:setBlock(draws.block("air"))
	end
end

local function bitsOf(value: number): number
	return Num.floatToRawIntBits(value) % 4294967296
end

-- Every crafter, separator and heat block of the game, drawn whole by its drawer, with its lights.
function draws.crafters()
	setMap(java.builds.side, java.builds.side, java.builds.map)
	local fluidFrames: { { any } } = {}
	for gas = 0, 1 do
		local frames: { any } = {}
		for i = 0, Liquid.animationFrames - 1 do
			frames[i + 1] = Core.atlas:find(`test-fluid-{gas}-{i % 5}`)
		end
		fluidFrames[gas + 1] = frames
	end
	local before = Vars.renderer
	local lights: any = LightRenderer.new()
	Vars.renderer = { fluidFrames = fluidFrames, lights = lights, drawLight = true }
	local rules = Vars.state.rules
	local lighting, ambient = rules.lighting, rules.ambientLight
	rules.lighting, rules.ambientLight = true, Color.new(0, 0, 0, 0.5)
	local ok, err = pcall(function()
		for i, case in java.builds.crafters do
			local tile = Vars.world:tile(case.x, case.y)
			tile:setBlock(draws.block(case.block), Team.sharded, case.rotation)
			local build = tile.build
			build.id = case.id
			Time.time, Time.delta = toFloat(case.time), toFloat(case.delta)
			for name, bits in case.fields do
				local field = if type(build[name .. "Field"]) == "number" then name .. "Field" else name
				assert(type(build[field]) == "number", `{case.block} has no field {name}`)
				build[field] = toFloat(bits)
			end
			for _, liquid in case.liquids do
				build.liquids:set(Vars.content:getByName(ContentType.liquid, liquid[1]), toFloat(liquid[2]))
			end
			if build.power ~= nil then
				build.power.status = toFloat(case.power)
			end
			local hi1, lo1 = halves(case.rand[1])
			local hi2, lo2 = halves(case.rand[2])
			Mathf.rand:setState(hi1, lo1, hi2, lo2)
			start()
			build:draw()
			local label = `crafter {i} ({case.block}, rotation {case.rotation})`
			matches(label, case.drawn, 1)
			same(`{label}: the random state`, randomState(), case.after)

			lights.lights:clear()
			lights.circleIndex = 0
			start()
			build:drawLight()
			local circles = {}
			for c = 1, lights.circleIndex do
				local light = lights.circles[c]
				circles[c] = { bitsOf(light.x), bitsOf(light.y), bitsOf(light.color), bitsOf(light.radius) }
			end
			same(`{label}: its circles of light`, circles, case.circles)
			for _, run in lights.lights do
				run()
			end
			matches(`{label}: its other lights`, case.lit, 1)
			tile:setBlock(draws.block("air"))
		end
	end)
	Vars.renderer = before
	rules.lighting, rules.ambientLight = lighting, ambient
	if not ok then
		error(err, 0)
	end
end

function draws.places()
	setMap(java.builds.side, java.builds.side, java.builds.map)
	for i, want in java.builds.places do
		local block = draws.block(want[1])
		local x, y, rotation, valid = want[2], want[3], want[4], want[5]
		local label = `{want[1]} placed at {x}, {y}, rotation {rotation}`
		table.clear(texts)
		local shown = { block.displayEfficiency, block.displayScaledOutput, block.boostScale, block.outputScale }
		if want[1] == "test-yield" then
			-- as Draws.places sets them
			local n = (i - 1) % 12
			block.displayEfficiency, block.displayScaledOutput = n % 2 == 0, n // 2 % 2 == 0
			block.boostScale = if n // 4 == 1 then 0 else f32(0.3)
			block.outputScale = if n // 4 == 2 then 0 else f32(0.45)
		end
		start()
		block:drawPlace(x, y, rotation, valid)
		block.displayEfficiency, block.displayScaledOutput = shown[1], shown[2]
		block.boostScale, block.outputScale = shown[3], shown[4]
		matches(label, want[7], 1)
		if Drill.instanceOf(block) then
			local plan = newPlan(x, y, rotation, block)
			plan.worldContext = (i - 1) % 12 ~= 6
			start()
			Draw.alpha(f32(0.6))
			block:drawPlanConfig(plan, Seq.new())
			matches(`{label}: its plan`, want[8], 1)
		end
		local got = {}
		for n, text in texts do
			got[n] = { (string.gsub(text[1], "\n", "\\n")), text[2], text[3], text[4] } :: { any }
		end
		local expected = {}
		for n, text in want[6] do
			expected[n] = { (string.gsub(text[1], "\n", "\\n")), text[2], text[3], text[4] } :: { any }
		end
		same(`{label}: the texts`, got, expected)
	end
end

return draws
