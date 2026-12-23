--!strict
-- Rodustry: original file (GPL-3.0).
-- For the specs of what buildings draw: runs a case of tools/extract/VectorsPayloads.java's Draws (that file says what a
-- case holds) in the port, with the same fields and no world, and compares its draw list with what Java's batch was
-- told (tests/drawn.luau). A building answers blends
-- from the case, as Java's subclass does.
local assert = require("./assert")
local Block: any = require("../src/core/world/Block")
local Building: any = require("../src/core/entities/Building")
local BuildingComp: any = require("../src/core/entities/comp/BuildingComp")
local BuildPayload = require("../src/core/world/blocks/payloads/BuildPayload")
local BuildPlan = require("../src/core/entities/units/BuildPlan")
local Color = require("../src/core/arc/graphics/Color")
local ContentType = require("../src/core/ctype/ContentType")
local Core = require("../src/core/arc/Core")
local Draw = require("../src/core/arc/graphics/g2d/Draw")
local drawn = require("./drawn")
local Items = require("../src/core/content/Items")
local LaunchPad = require("../src/core/world/blocks/campaign/LaunchPad")
local Layer = require("../src/core/graphics/Layer")
local Num = require("../src/core/java/Num")
local PosComp = require("../src/core/entities/comp/PosComp")
local RepairTurret = require("../src/core/world/blocks/units/RepairTurret")
local Seq = require("../src/core/arc/struct/Seq")
local Team = require("../src/core/game/Team")
local Texture = require("../src/core/arc/graphics/Texture")
local TextureAtlas = require("../src/core/arc/graphics/g2d/TextureAtlas")
local Tile = require("../src/core/world/Tile")
local Time = require("../src/core/arc/util/Time")
local UnitPayload = require("../src/core/world/blocks/payloads/UnitPayload")
local Vars = require("../src/core/Vars")
local Tiles = require("../src/core/world/Tiles")
local Rect = require("../src/core/arc/math/geom/Rect")
local Lines = require("../src/core/arc/graphics/g2d/Lines")
local TextureRegion = require("../src/core/arc/graphics/g2d/TextureRegion")
local Vec2 = require("../src/core/arc/math/geom/Vec2")
local payloadreplay = require("./payloadreplay")

local blockdraws = {}

local fromBits = Num.intBitsToFloat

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
				content.teamRegion = atlas:find("none")
				content.overRegion = atlas:find("none")
			end
			content[field] = atlas:find(r[1])
		end
	end
	return list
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

-- A payload of a unit type that only draws one region: its size is the unit's elevation, which the payload draws as 0,
-- and the scale.
local function blank(): any
	local unit: any = {
		x = 41.5,
		y = -3,
		elevation = 0.75,
		rotation = 0,
		type = {
			draw = function(_type: any, u: any)
				Draw.rect("warned", u.x, u.y, u.elevation * 10 + 1, Draw.xscl)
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
		local difference = drawn.difference(list, want)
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

-- What Java's Building draws, for these blocks (none has variants or a cached layer), until BuildingComp has it: each
-- stands in only while BuildingComp lists its name as a client's, so porting one takes it off.
local STANDINS: { [string]: (...any) -> () } = {
	draw = function(self: any)
		Draw.rect(self.block.region, self.x, self.y, self:drawrot())
		self:drawTeamTop()
	end,
	drawTeamTop = function(self: any)
		assert.truthy(not self.block.teamRegion:found(), "no block here has a team region")
	end,
	payloadDraw = function(self: any)
		-- Setting the layer it is on already puts it through a payload's shift.
		Draw.z(Draw.z())
		self:draw()
	end,
	drawSelect = function(self: any)
		self.block:drawOverlay(self.x, self.y, self.rotation)
	end,
	-- 24 is Vars.iconSmall.
	drawItemSelection = function(self: any, selection: any)
		if selection ~= nil then
			local half = self.block.size * Vars.tilesize / 2
			local dx, dy, h = self.x - half, self.y + half, 24 / 4
			local s = h * selection.fullIcon:ratio()
			Draw.mixcol(Color.darkGray, 1)
			Draw.rect(selection.fullIcon, dx, dy - 1, s, h)
			Draw.reset()
			Draw.rect(selection.fullIcon, dx, dy, s, h)
		end
	end,
}

-- Runs a test in the replay's game, which it leaves as it was.
local function scoped(test: (...any) -> ()): (...any) -> ()
	return function(...: any)
		local args = table.pack(...)
		local put: { [string]: any } = {}
		for _, name in BuildingComp.clientOnly do
			if STANDINS[name] ~= nil then
				put[name] = Building[name]
				Building[name] = STANDINS[name]
			end
		end
		-- The lasers from the power nodes in reach, which no case has.
		local drawPotentialLinks = Block.drawPotentialLinks
		Block.drawPotentialLinks = function() end
		local control = Vars.control
		local ok, err = pcall(payloadreplay.launchedFor, function()
			test(table.unpack(args, 1, args.n))
		end)
		Vars.control = control
		Block.drawPotentialLinks = drawPotentialLinks
		for name, method in put do
			Building[name] = method
		end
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
	if file.beam ~= nil then
		tests["a repair beam at a building draws as Java's does"] = function()
			blockdraws.beam(file)
		end
	end
	return tests
end

return blockdraws
