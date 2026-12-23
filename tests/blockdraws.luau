--!strict
-- Rodustry: original file (GPL-3.0).
-- For the specs of what buildings draw: runs a case of tools/extract/VectorsPayloads.java's Draws (that file says what a
-- case holds) in the port, with the same fields and no world, and compares its draw list with what Java's batch was
-- told (tests/drawn.luau). A building answers blends
-- from the case, as Java's subclass does.
local assert = require("./assert")
local AssemblerAI = require("../src/core/ai/types/AssemblerAI")
local Block: any = require("../src/core/world/Block")
local blockmenus = require("./blockmenus")
local BuildPayload = require("../src/core/world/blocks/payloads/BuildPayload")
local BuildPlan = require("../src/core/entities/units/BuildPlan")
local Color = require("../src/core/arc/graphics/Color")
local ContentType = require("../src/core/ctype/ContentType")
local Core = require("../src/core/arc/Core")
local Draw = require("../src/core/arc/graphics/g2d/Draw")
local drawn = require("./drawn")
local DrawList: any = require("../src/view/DrawList")
local Fonts = require("../src/core/ui/Fonts")
local I18NBundle = require("../src/core/arc/util/I18NBundle")
local Icon = require("../src/core/gen/Icon")
local Items = require("../src/core/content/Items")
local LaunchPad = require("../src/core/world/blocks/campaign/LaunchPad")
local Layer = require("../src/core/graphics/Layer")
local Mathf = require("../src/core/arc/math/Mathf")
local Num = require("../src/core/java/Num")
local PosComp = require("../src/core/entities/comp/PosComp")
local RepairTurret = require("../src/core/world/blocks/units/RepairTurret")
local Shaders = require("../src/core/graphics/Shaders")
local Seq = require("../src/core/arc/struct/Seq")
local Team = require("../src/core/game/Team")
local Texture = require("../src/core/arc/graphics/Texture")
local TextureAtlas = require("../src/core/arc/graphics/g2d/TextureAtlas")
local Tile = require("../src/core/world/Tile")
local Time = require("../src/core/arc/util/Time")
local UnitPayload = require("../src/core/world/blocks/payloads/UnitPayload")
local UnitTypes: any = require("../src/core/content/UnitTypes")
local Vars = require("../src/core/Vars")
local Tiles = require("../src/core/world/Tiles")
local Rect = require("../src/core/arc/math/geom/Rect")
local Lines = require("../src/core/arc/graphics/g2d/Lines")
local TextureRegionDrawable = require("../src/core/arc/scene/style/TextureRegionDrawable")
local TextureRegion = require("../src/core/arc/graphics/g2d/TextureRegion")
local Vec2 = require("../src/core/arc/math/geom/Vec2")
local payloadreplay = require("./payloadreplay")

local blockdraws = {}

local fromBits = Num.intBitsToFloat

local function bitsOf(value: number): number
	return Num.floatToIntBits(value) % 4294967296
end

local function block(name: string): any
	return Vars.content:getByName(ContentType.block, name)
end

-- An empty draw list as the batch, and an atlas of the file's regions. A region named "<block>.<field>" goes into that
-- field of the block's, under its name in the port. Returns the list.
local function setup(regions: { any }): any
	local list = drawn.setup()
	local atlas = TextureAtlas.new()
	for _, r in regions do
		atlas:addRegion(r[1], Texture.new(r[1], r[2], r[3]), 0, 0, r[2], r[3])
	end
	atlas:setErrorRegion("error")
	Core.atlas = atlas
	local put = {}
	for _, r in regions do
		local owner, field = string.match(r[1], "^(.+)%.(%w+)$")
		if owner ~= nil and field ~= nil then
			local content: any = block(owner)
				or Vars.content:getByName(ContentType.unit, owner)
				or Vars.content:getByName(ContentType.item, owner)
			if not put[content] then
				put[content] = true
				content.generatedIcons = nil
				content.teamRegion = atlas:find("none")
				content.overRegion = atlas:find("none")
			end
			content[field] = atlas:find(r[1])
		end
	end
	return list
end

-- The renderer draws all of Layer.blockBuilding with Shaders.blockbuild, which a block only gives its parameters. So
-- the shader that each draw of a list has, as the Java Recorder's shade() writes it: [index, name, parameters...].
local function watchShaders(list: any): () -> { any }
	Shaders.build.color = Color.new()
	local blockbuild = Shaders.blockbuild
	blockbuild.region = Core.atlas:find("probe")
	blockbuild.progress, blockbuild.time, blockbuild.alpha = 0, 0, 1
	local shaded: { any } = {}
	local seen = 0
	local function shade()
		for i = seen, list.count - 1 do
			local shader = list:shader(i)
			if shader ~= nil and shader.name == "unitbuild" then
				local c = shader.color
				local row: { any } =
					{ i, "build", shader.region.name, shader.progress, shader.time, c.r, c.g, c.b, c.a }
				table.insert(shaded, row)
			elseif list:layer(i) == Num.f32(Layer.blockBuilding) then
				local b = blockbuild
				table.insert(shaded, { i, "blockbuild", b.region.name, b.progress, b.time, b.alpha } :: { any })
			end
		end
		seen = list.count
	end
	for _, name in { "draw", "drawVertices" } do
		list[name] = function(self: any, ...: any)
			DrawList[name](self, ...)
			shade()
		end
	end
	return function(): { any }
		list.draw, list.drawVertices = nil, nil
		if #shaded > 0 then
			table.insert(shaded, { -1, "after", "alpha", blockbuild.alpha } :: { any })
		end
		return shaded
	end
end

local function sameShaders(got: { any }, want: { any }): string?
	if #got ~= #want then
		return `{#got} draws under construction's shaders, Java {#want}`
	end
	for i, expected in want do
		for k = 1, #expected do
			local value = got[i][k]
			if not (if k > 3 then drawn.near(value, expected[k]) else value == expected[k]) then
				return `shaded draw {i}, entry {k}: got {value}, Java {expected[k]}`
			end
		end
	end
	return nil
end

-- After each call: a sprite and a line, which show the color, layer, scale and stroke that the call left.
local function probe()
	Draw.rect("probe", 1, 2)
	Lines.line(3, 4, 5, 6)
end

local function building(name: string, x: number, y: number, id: number): any
	local kind = block(name)
	local tile = Tile.new(x, y)
	tile.blockField = kind
	local build = kind:newBuilding():create(kind, Team.sharded)
	build.tile = tile
	build:set(tile:drawx(), tile:drawy())
	build.id = id
	return build
end

-- A payload of a unit type that only draws one region, turned as the unit is: its size is the unit's elevation, which the payload draws as 0,
-- and the scale.
local function blank(): any
	local unit: any = {
		x = 41.5,
		y = -3,
		elevation = 0.75,
		rotation = 0,
		type = {
			draw = function(_type: any, u: any)
				Draw.rect("warned", u.x, u.y, u.elevation * 10 + 1, Draw.xscl, u.rotation)
			end,
		},
	}
	function unit.set(_self: any, x: number, y: number)
		unit.x, unit.y = x, y
	end
	return UnitPayload.new(unit)
end

local function value(v: any): any
	if v.f ~= nil then
		return fromBits(v.f)
	elseif v.i ~= nil then
		return v.i
	elseif v.b ~= nil then
		return v.b
	elseif v.payload ~= nil then
		return BuildPayload.new(block(v.payload), Team.sharded)
	elseif v.building ~= nil then
		return building(v.building[1], v.building[2], v.building[3], v.building[4])
	elseif v.blank then
		return blank()
	elseif v.carried ~= nil then
		local unit = Vars.content:getByName(ContentType.unit, v.carried[1]):create(Team.sharded)
		unit.rotation = fromBits(v.carried[2])
		return UnitPayload.new(unit)
	elseif v.drones ~= nil then
		-- An assembler's drones, each at a place and sent to another.
		local drones = {}
		for i, at in v.drones do
			local unit = UnitTypes.assemblyDrone:create(Team.sharded)
			unit:set(fromBits(at[1]), fromBits(at[2]))
			unit.rotation = fromBits(at[3])
			local ai = AssemblerAI.new()
			unit:setController(ai)
			ai.targetPos:set(fromBits(at[4]), fromBits(at[5]))
			ai.targetAngle = fromBits(at[6])
			drones[i] = unit
		end
		return drones
	elseif v.unit ~= nil then
		-- All that drawing asks of a unit: its place, its size and that it is a Rotc.
		local unit = {}
		for i, name in { "x", "y", "rotation", "hitSize" } do
			unit[name] = fromBits(v.unit[i])
		end
		unit.id = v.unit[5]
		unit.components = { RotComp = true }
		unit.getX, unit.getY = PosComp.getX, PosComp.getY
		return unit
	elseif v.content ~= nil then
		return Vars.content:getByName((ContentType :: any)[v.content[1]], v.content[2])
	end
	error("a field's value of no known kind", 0)
end

-- Runs a file's cases, and errors at the first draw that differs from Java's. before sets up what else a case needs, once
-- the game is there.
local function run(file: any, case: any, before: ((case: any) -> ())?)
	local list = setup(file.regions)
	local kind = block(case.block)
	local tile = Tile.new(case.x, case.y)
	tile.blockField = kind
	for _, name in case.clear do
		kind[name] = if string.match(name, "Region$") then Core.atlas:find("none") else nil
	end
	-- Its other buildings, on a map of 60 by 60, and the one a player has tapped.
	Vars.world.tiles = Tiles.new(60, 60)
	Vars.world.tiles:fill()
	for _, other in case.near do
		local otherTile = Vars.world:tile(other[2], other[3])
		local build = building(other[1], other[2], other[3], 0)
		build.rotation = other[4]
		otherTile.blockField, otherTile.build = build.block, build
		build.tile = otherTile
	end
	local selected = if case.selected ~= nil then value(case.selected) else nil
	local config = {}
	function config.isShown(_self: any): boolean
		return selected ~= nil
	end
	function config.getSelected(_self: any): any
		return selected
	end
	Vars.control = { input = { config = config } }
	if case.animated ~= nil then
		Vars.renderer = { animateShields = case.animated }
	end
	Time.time = fromBits(case.time)
	if before ~= nil then
		before(case)
	end
	local build = kind:newBuilding():create(kind, Team.sharded)
	build.blends = function(_self: any, side: number): boolean
		return case.blends[side + 1]
	end

	for _, draws in case.draws do
		local call, want = draws[1], draws[2]
		build.tile = tile
		build.rotation = case.rot
		build:set(tile:drawx(), tile:drawy())
		for name, v in case.fields do
			if name == "copper" then
				build.items:set(Items.copper, v.i)
			elseif name == "tile" then
				-- A payload's building is on Vars.emptyTile, which the first payload makes.
				BuildPayload.new(kind, Team.sharded)
				build.tile = Vars.emptyTile
			elseif name == "rotation" then
				-- A repair turret's own rotation, which hides Building's.
				build.rotationField = value(v)
			elseif name == "units" then
				build.units:clear()
				for _, unit in value(v) do
					build.units:add(unit)
				end
			elseif name == "waitingShooters" or name == "modules" or name == "targets" then
				build[name]:clear()
				build[name]:add(value(v))
			elseif v.v ~= nil then
				build[name]:set(fromBits(v.v[1]), fromBits(v.v[2]))
			else
				build[payloadreplay.RENAMED[name] or name] = value(v)
			end
		end
		Draw.reset()
		Draw.scl()
		Draw.z(Layer.block)
		list:begin()
		local shaders = watchShaders(list)
		if call == "placeNear" then
			kind:drawPlace(case.x, case.y, case.rot, true)
		elseif call == "place" or call == "placeInvalid" then
			kind:drawPlace(case.x + 1000, case.y, case.rot, call == "place")
		elseif call == "plan" then
			kind:drawPlanRegion(BuildPlan.new(case.x, case.y, case.rot, kind), Seq.new())
		else
			build[call](build)
		end
		probe()
		local difference = drawn.difference(list, want) or sameShaders(shaders(), draws[3] or {})
		if difference ~= nil then
			error(`{case.block}, rotation {case.rot}, {call}: {difference}`, 0)
		end
	end
end

-- A unit payload's warning, over a unit type that only draws one region.
local function warnings(file: any)
	local list = setup(file.regions)
	local delta = Time.delta
	local payload = blank()
	local unit = payload.unit
	payload.overlayRegion = Core.atlas:find("warned")
	for i, case in file.warnings do
		payload.overlayTime = fromBits(case[1])
		Time.delta = fromBits(case[2])
		Draw.reset()
		Draw.scl(0.5)
		Draw.z(Layer.blockOver)
		list:begin()
		payload:draw()
		local layer = Draw.z()
		probe()
		assert.equal(drawn.difference(list, case[3]), nil, `warning {i}`)
		assert.equal(payload.overlayTime, fromBits(case[4]), `warning {i} fades`)
		assert.equal(unit.elevation, fromBits(case[5]), "the unit's elevation is back")
		assert.equal(layer, fromBits(case[6]), "the layer is back")
	end
	-- With no region of its own, it warns with the icon. So does a deconstructor.
	payload.overlayRegion = nil
	Icon.warning = TextureRegionDrawable.new(Core.atlas:find("warning-icon"))
	local taker = block("deconstructor")
	local build = taker:newBuilding():create(taker, Team.sharded)
	build:set(21.5, 64)
	build.blends = function(): boolean
		return false
	end
	for i, case in file.icons do
		payload.overlayTime, build.overlayTime = fromBits(case[1]), fromBits(case[1])
		Time.delta = fromBits(case[2])
		for k, warned in { payload, build } do
			Draw.reset()
			Draw.scl()
			Draw.z(Layer.blockOver)
			list:begin()
			warned:draw()
			local layer, at = Draw.z(), 3 * k
			probe()
			assert.equal(drawn.difference(list, case[at + 1]), nil, `icon {i}, {k}`)
			assert.equal(warned.overlayTime, fromBits(case[at + 2]), `icon {i}, {k} fades`)
			assert.equal(layer, fromBits(case[at]), `icon {i}, {k}: the layer after`)
		end
	end
	Icon.warning = nil
	Time.delta = delta
	Draw.scl()
end

-- The part of a sprite that a belt shows.
local function clips(file: any)
	local belt = block("payload-conveyor")
	local build = belt:newBuilding()
	for i, case in file.clips do
		local v = {}
		for j = 1, 18 do
			v[j] = fromBits(case[j])
		end
		local region = TextureRegion.new(Texture.new("clip", 256, 200))
		region:set(v[9], v[10], v[11], v[12])
		region.scale = v[13]
		local got = build:clipRegion(Rect.new(v[1], v[2], v[3], v[4]), Rect.new(v[5], v[6], v[7], v[8]), region)
		assert.equal({ got.u, got.v, got.u2, got.v2, got.scale }, { v[14], v[15], v[16], v[17], v[18] }, `clip {i}`)
		assert.equal({ got.width, got.height }, { case[19], case[20] }, `clip {i}'s size`)
	end
end

-- Launch pads' pods, off the world.
local function pods(file: any)
	local list = setup(file.regions)
	for i, case in file.pods do
		local pod = LaunchPad.LaunchPayload.create()
		pod:set(fromBits(case[1]), fromBits(case[2]))
		pod.id = case[3]
		pod.time = fromBits(case[4])
		pod.lifetime = fromBits(case[5])
		Draw.reset()
		Draw.z(Layer.block)
		list:begin()
		pod:draw()
		assert.equal(drawn.difference(list, case[6]), nil, `pod {i}`)
	end
end

-- drawBeam at a building, as a unit's repair beam draws it: a building has no rotation, so the beam's end sways as it is.
local function beam(file: any)
	local list = setup(file.regions)
	local case, point = file.beam, block("repair-point")
	local last, offset = Vec2.new(), Vec2.new()
	Time.time = fromBits(case.time)
	Draw.reset()
	Draw.z(Layer.block)
	RepairTurret.drawBeam(
		100,
		90,
		33,
		5,
		7,
		value(case.target),
		Team.sharded,
		Num.f32(0.9),
		2,
		6,
		1,
		last,
		offset,
		point.laserColor,
		point.laserTopColor,
		point.laser,
		point.laserEnd,
		point.laserTop,
		point.laserTopEnd
	)
	assert.equal(drawn.difference(list, case.draws), nil)
	assert.equal(last.x, fromBits(case["end"].v[1]))
	assert.equal(last.y, fromBits(case["end"].v[2]))
end

-- What an accelerator draws of its launch, beside it and over everything (Draws.launches).
local function launches(file: any)
	local list = setup(file.regions)
	local kind = block("interplanetary-accelerator")
	local core = kind.launchBlock
	local build = kind:newBuilding():create(kind, Team.sharded)
	build:set(113.5, 87.25)
	local teamRegions, assets, cloudColor = core.teamRegions, Core.assets, (Vars.state.rules :: any).cloudColor
	local launching, time, display = false, 0, 1
	-- The Renderer's own.
	Vars.renderer = {
		isLaunching = function(_self: any): boolean
			return launching
		end,
		getDisplayScale = function(_self: any): number
			return display
		end,
		getLandTime = function(_self: any): number
			return time
		end,
		getLandTimeIn = function(_self: any): number
			local fin = Num.f32(time / build:launchDuration())
			return if launching then fin else Num.f32(1 - fin)
		end,
	} :: any
	Core.assets = {
		get = function(_self: any, name: string): any
			return Texture.new(name, 256, 256)
		end,
	}
	Core.camera.width, Core.camera.height = 480, 270
	local difference: string? = nil
	local charge, scale = kind.chargeDuration, core.region.scale
	core.region.scale = 0.5
	for i, show in file.launches do
		kind.chargeDuration = fromBits(show[10])
		Mathf.rand:setSeed(i - 1)
		launching, time, display = show[1], fromBits(show[2]), fromBits(show[3])
		build.cloudSeed = fromBits(show[4])
		cloudColor:set(Color.new():rgba8888(show[5]))
		core.teamRegions = table.create(256, core.teamRegion)
		if show[6] then
			core.teamRegions[Team.sharded.id + 1] = Core.atlas:find("own-team")
		end
		Time.time = fromBits(show[7])
		Core.camera.position:set(100, 80)
		for half, method in { "drawLaunch", "drawLaunchGlobalZ" } do
			Draw.reset()
			Draw.scl()
			Draw.z(Layer.block)
			list:begin()
			build[method](build)
			if half == 1 then
				assert.equal(bitsOf(Draw.xscl), show[11], `launch {i}: the scale it leaves`)
			end
			probe()
			local different = drawn.difference(list, show[7 + half])
			if different ~= nil and difference == nil then
				difference = `launch {i}, {method}: {different}`
			end
		end
		assert.equal(bitsOf(Mathf.random()), show[12], `launch {i}: the next random number`)
	end
	kind.chargeDuration, core.region.scale = charge, scale
	cloudColor:set(0, 0, 0, 0)
	core.teamRegions, Core.assets = teamRegions, assets
	assert.equal(difference, nil)
end

-- What drawing gives with a font and the bundle's own texts, on an empty map of 60 by 60 (Draws.written).
local function written(list: any, drawing: () -> ())
	local bundle, outline = Core.bundle, Fonts.outline
	Core.bundle = I18NBundle.createEmptyBundle()
	Core.bundle:getProperties():put("bar.cargounitcap", "Too many Units")
	Core.bundle:getProperties():put("bar.nobatterypower", "no Power, 0")
	Fonts.outline = blockmenus.font()
	Vars.renderer = { pixelate = false } :: any
	Vars.world.tiles = Tiles.new(60, 60)
	Vars.world.tiles:fill()
	Draw.reset()
	Draw.scl()
	Draw.z(Layer.block)
	list:begin()
	local ok, err = pcall(drawing)
	probe()
	Core.bundle, Fonts.outline = bundle, outline
	if not ok then
		error(err, 0)
	end
end

-- A cargo loader being placed, where there may be no more units and where there may be one.
local function full(file: any)
	local list = setup(file.regions)
	local loader, rules = block("unit-cargo-loader"), Vars.state.rules
	local variable, cap, player = rules.unitCapVariable, rules.unitCap, Vars.player
	rules.unitCapVariable = false
	Vars.player = { team = Team.sharded } :: any
	local difference: string? = nil
	for _, case in file.full do
		rules.unitCap = case[1]
		written(list, function()
			loader:drawPlace(1004, 7, 0, case[2])
		end)
		difference = difference or drawn.difference(list, case[3])
	end
	rules.unitCapVariable, rules.unitCap, Vars.player = variable, cap, player
	assert.equal(difference, nil)
end

-- An accelerator that is looked at, short of power or not, launching or not.
local function lacking(file: any)
	local list = setup(file.regions)
	local kind = block("interplanetary-accelerator")
	local need = kind.powerBufferRequirement
	local difference: string? = nil
	for _, case in file.lacking do
		kind.powerBufferRequirement = fromBits(case[1])
		local build = building(kind.name, 14, 15, 903)
		build.launching = case[2]
		written(list, function()
			build:drawSelect()
		end)
		difference = difference or drawn.difference(list, case[3])
	end
	kind.powerBufferRequirement = need
	assert.equal(difference, nil)
end

-- Runs a test in the replay's game, which it leaves as it was.
local function scoped(test: (...any) -> ()): (...any) -> ()
	return function(...: any)
		local args = table.pack(...)
		-- The lasers from the power nodes in reach, which no case has.
		local drawPotentialLinks = Block.drawPotentialLinks
		Block.drawPotentialLinks = function() end
		local control, renderer = Vars.control, Vars.renderer
		local ok, err = pcall(payloadreplay.launchedFor, function()
			test(table.unpack(args, 1, args.n))
		end)
		Vars.control, Vars.renderer = control, renderer
		Block.drawPotentialLinks = drawPotentialLinks
		if not ok then
			error(err, 0)
		end
	end
end

blockdraws.run = scoped(run)
blockdraws.warnings = scoped(warnings)
blockdraws.clips = scoped(clips)
blockdraws.pods = scoped(pods)
blockdraws.beam = scoped(beam)
blockdraws.launches = scoped(launches)
blockdraws.full = scoped(full)
blockdraws.lacking = scoped(lacking)

-- A spec's tests: one for each case, by its block and its place among that block's.
function blockdraws.tests(file: any, before: ((case: any) -> ())?): { [string]: () -> () }
	local tests: { [string]: () -> () } = {}
	local counts: { [string]: number } = {}
	for _, case in file.cases do
		local n = (counts[case.block] or 0) + 1
		counts[case.block] = n
		tests[`{case.block} draws as Java's does, {n}`] = function()
			blockdraws.run(file, case, before)
		end
	end
	if file.warnings ~= nil then
		tests["a unit payload warns as Java's does"] = function()
			blockdraws.warnings(file)
		end
	end
	if file.clips ~= nil then
		tests["a belt clips its sprites as Java's does"] = function()
			blockdraws.clips(file)
		end
	end
	if file.pods ~= nil then
		tests["a launch pad's pod draws as Java's does"] = function()
			blockdraws.pods(file)
		end
	end
	if file.full ~= nil then
		tests["a cargo loader placed at the cap says so, as Java's does"] = function()
			blockdraws.full(file)
		end
	end
	if file.lacking ~= nil then
		tests["an accelerator short of power says so, as Java's does"] = function()
			blockdraws.lacking(file)
		end
	end
	if file.launches ~= nil then
		tests["an accelerator's launch draws as Java's does"] = function()
			blockdraws.launches(file)
		end
	end
	if file.beam ~= nil then
		tests["a repair beam at a building draws as Java's does"] = function()
			blockdraws.beam(file)
		end
	end
	return tests
end

return blockdraws
