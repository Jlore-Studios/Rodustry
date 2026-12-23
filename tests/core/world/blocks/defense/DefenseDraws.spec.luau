--!strict
-- Rodustry: original file (GPL-3.0).
-- What the defense blocks (src/core/world/blocks/defense) draw, against Java: every sprite and quad, in order, of
-- data/upstream/vectors/defensedraws.json (tools/extract/VectorsDefenseDraws.java, which says what each setting is).
-- What a turret's own drawer draws is the view lane's DrawerDraws.spec.

local assert = require("../../../../assert")
local keep = require("../../../../keep")
local blockdraws = require("../../../../blockdraws")
local drawn = require("../../../../drawn")
local fs = require("@lune/fs")
local json = require("../../../../../tools/json")
local replay: any = require("../../../../defensereplay")
local Blocks: any = require("../../../../../src/core/content/Blocks")
local BuildPlan: any = require("../../../../../src/core/entities/units/BuildPlan")
local Core: any = require("../../../../../src/core/arc/Core")
local Draw: any = require("../../../../../src/core/arc/graphics/g2d/Draw")
local Drawf: any = require("../../../../../src/core/graphics/Drawf")
local I18NBundle: any = require("../../../../../src/core/arc/util/I18NBundle")
local Layer: any = require("../../../../../src/core/graphics/Layer")
local Lod: any = require("../../../../../src/core/graphics/Lod")
local Num = require("../../../../../src/core/java/Num")
local Team: any = require("../../../../../src/core/game/Team")
local Time: any = require("../../../../../src/core/arc/util/Time")
local TileBitmask: any = require("../../../../../src/core/world/blocks/TileBitmask")
local UnitTypes: any = require("../../../../../src/core/content/UnitTypes")
local Vars: any = require("../../../../../src/core/Vars")
local Wall: any = require("../../../../../src/core/world/blocks/defense/Wall")

local f32 = Num.f32
local fromBits = Num.intBitsToFloat

local file: any = json.decode(fs.readFile("data/upstream/vectors/defensedraws.json"))

-- Writes a light where it would be drawn later.
local lights = {
	add = function(_self: any, x: number, y: number, radius: number, color: any, opacity: number)
		Draw.color(color)
		Draw.rect("probe", x, y, radius, opacity)
		Draw.color()
	end,
	-- LightRenderer's keeps none while the rules have no lighting.
	line = function() end,
}

-- Finds the case's buildings, in the order the world has them.
local function each(found: (any) -> ())
	Vars.world.tiles:eachTile(function(tile: any)
		if tile.build ~= nil then
			found(tile.build)
		end
	end)
end

-- eachBlock's overloads: of a building or a team, in a circle or a rectangle.
local near = {
	eachBlock = function(_self: any, from: any, ...: any)
		local args = { ... }
		local x, y, range, pred, cons
		if type(args[1]) == "table" then
			local rect: any
			rect, pred, cons = args[1], args[2], args[3]
			each(function(build: any)
				if rect:contains(build.x, build.y) and pred(build) then
					cons(build)
				end
			end)
			return
		elseif #args == 3 then
			x, y, range, pred, cons = from.x, from.y, args[1], args[2], args[3]
		else
			x, y, range, pred, cons = args[1], args[2], args[3], args[4], args[5]
		end
		each(function(build: any)
			if build:within(x, y, range + build:hitSize() / 2) and pred(build) then
				cons(build)
			end
		end)
	end,
}

-- A unit that a turret makes itself. It draws what it builds, which no case has it do.
local maker = {
	create = function(_self: any, team: any): any
		return {
			team = team,
			rotation = 0,
			isPlayer = function(): boolean
				return false
			end,
		}
	end,
}

-- Runs body with what VectorsDefenseDraws.draws sets.
local function scoped(body: () -> ()): () -> ()
	return function()
		local player, renderer, unitType = Vars.player, Vars.renderer, UnitTypes.block
		local l2, alpha2 = Lod.l2, Lod.alpha2
		local ok, err = pcall(body)
		Vars.player, Vars.renderer, UnitTypes.block = player, renderer, unitType
		Lod.l2, Lod.alpha2 = l2, alpha2
		if not ok then
			error(err, 0)
		end
	end
end

local function prepare(animated: boolean, l2: boolean, alpha2: number)
	Vars.indexer = near
	Vars.player = {
		team = function(): any
			return Team.crux
		end,
	}
	Vars.renderer = { animateShields = animated, lights = lights }
	Lod.l2, Lod.alpha2 = l2, alpha2
	UnitTypes.block = maker
end

local tests: { [string]: () -> () } = {}

for setting, how in
	{
		still = { false, true, 1 },
		animated = { true, true, 1 },
		faded = { false, true, f32(0.4) },
		hidden = { false, false, f32(0.4) },
	} :: { [string]: { any } }
do
	-- What a case changes on its block, to put back.
	local undo: { () -> () } = {}
	local function set(object: any, field: string, value: any)
		local old = object[field]
		object[field] = value
		table.insert(undo, function()
			object[field] = old
		end)
	end
	local function before(case: any)
		prepare(how[1], how[2], how[3])
		if case.block == "build-tower" then
			set(Blocks.buildTower, "unitType", maker)
		elseif case.block == "shield-projector" and case.fields.health ~= nil then
			-- The case of a shield in its team's color.
			set(Blocks.shieldProjector, "shieldColor", nil)
		elseif case.block == "duo" and case.x >= 33 then
			-- Seen from less far than it reaches in fog, from as far in fog, and without fog.
			set(Blocks.duo, "fogRadiusMultiplier", if case.x == 34 then 1 else f32(0.4))
			set(Vars.state.rules, "fog", case.x ~= 35)
		end
	end
	for name, test in blockdraws.tests(file[setting], before) do
		tests[`{setting}: {name}`] = scoped(function()
			local ok, err = pcall(test)
			for _, back in undo do
				back()
			end
			table.clear(undo)
			if not ok then
				error(err, 0)
			end
		end)
	end
end

-- Runs body with an atlas of these regions and the port's content.
local function withContent(regions: { string }, body: (list: any) -> ())
	replay.content()
	drawn.withAtlas(regions, body)
end

tests["a target dummy draws as Java's does, up to its text"] = scoped(function()
	replay.content()
	local dummy = file.dummy
	local case = dummy.plan.cases[1]
	local texts = {}
	local text, tether, bundle = Drawf.text, nil, Core.bundle
	-- The regions, by drawing the plan first.
	prepare(false, true, 1)
	blockdraws.run(dummy.plan, case)
	local kind = Blocks.targetDummy
	tether = kind.tether

	Core.bundle = I18NBundle.createEmptyBundle()
	local words = Core.bundle:getProperties()
	words:put("bar.dps", "{0} a second")
	words:put("bar.damagetimetotal", "{0} in {1}")
	words:put("bar.hits", "{0} hits")
	-- There are no fonts: Java's stops there, with nothing drawn.
	Drawf.text = function(...: any)
		table.insert(texts, { ... })
	end
	local ok, err = pcall(drawn.withAtlas, {}, function(list: any)
		kind.teamRegion = Core.atlas:find("none")
		for i, want in dummy.builds do
			local at, state = `build {i}`, want[4]
			local elevation = fromBits(want[3])
			local team = if elevation == 0 then Team.crux else Team.sharded
			local build = kind:newBuilding():create(kind, team)
			build:set(fromBits(want[1]), fromBits(want[2]))
			build.time, build.dps, build.total = fromBits(state[1]), fromBits(state[2]), fromBits(state[3])
			build.totalDisplay, build.timeDisplay = fromBits(state[4]), fromBits(state[5])
			build.hitsDisplay, build.dummySize = fromBits(state[6]), fromBits(state[7])
			build.unit = if elevation < 0
				then nil
				else { elevation = elevation, type = UnitTypes.flare, x = 130, y = 71.5 }
			kind.tether = if elevation == 2 then Core.atlas:find("none") else tether
			Draw.reset()
			Draw.scl()
			Draw.z(Layer.block)
			list:begin()
			build:draw()
			assert.equal(drawn.difference(list, want[5]), nil, `{at}: draw`)
			assert.equal(Draw.z(), fromBits(want[6]), `{at}: the text's layer`)
			local shown = `{want[8]}\n({want[10]})\n{want[11]}`
			assert.equal(
				texts[i],
				{ shown, build.x, build.y + kind.size / 5, team.color, kind.size / 2.5 },
				`{at}: the text`
			)
			Draw.reset()
			list:begin()
			build:drawSelect()
			assert.equal(drawn.difference(list, want[7]), nil, `{at}: drawSelect`)
			assert.equal(build:displayDPS(false), want[9], `{at}: displayDPS`)
		end
	end)
	Drawf.text, Core.bundle, kind.tether = text, bundle, tether
	if not ok then
		error(err, 0)
	end
	assert.equal(#texts, 20)
end)

tests["a wall's flash dies down as Java's does, unless the game is paused"] = scoped(function()
	withContent({ "phase-wall" }, function(list: any)
		local delta, state = Time.delta, Vars.state
		local paused = false
		Vars.state = {
			isPaused = function(): boolean
				return paused
			end,
		}
		local build = Blocks.phaseWall:newBuilding():create(Blocks.phaseWall, Team.sharded)
		local ok, err = pcall(function()
			for i, case in file.flashes do
				build.hit = fromBits(case[1])
				Time.delta = fromBits(case[2])
				build:draw()
				assert.equal(build.hit, fromBits(case[3]), `flash {i}`)
			end
			paused = true
			build.hit = 0.5
			list:begin()
			build:draw()
			assert.equal(build.hit, 0.5, "paused")
		end)
		Time.delta, Vars.state = delta, state
		if not ok then
			error(err, 0)
		end
	end)
end)

-- Wall.load and WallBuild.drawCached, by the bits updateAutotileBits sets. No block of upstream's has it on.
tests["an autotiled wall draws the region for its neighbours"] = scoped(function()
	local regions = { "autotiled" }
	for i = 0, 46 do
		table.insert(regions, `autotiled-{i}`)
	end
	withContent(regions, function(list: any)
		local wall = Wall.new("autotiled")
		wall.autotile = true
		wall:load()
		assert.equal(#wall.autotileRegions, 47)
		local build = wall:newBuilding():create(wall, Team.sharded)
		build.x, build.y = 12, 20
		for bits = 0, 255 do
			build.autotileBits = bits
			list:begin()
			build:drawCached()
			local command = drawn.command(list, 0)
			assert.equal(command[2], `autotiled-{TileBitmask.values[bits + 1]}`, `bits {bits}`)
		end
	end)
end)

tests["what each block's icon is made of"] = scoped(function()
	withContent({ "copper-wall", "scrap-wall1" }, function()
		assert.equal(drawn.regionNames(Blocks.copperWall:icons()), { "copper-wall" })
		assert.equal(
			drawn.regionNames(Blocks.scrapWall:icons()),
			{ "scrap-wall1" },
			"one with variants has no plain one"
		)
	end)
	for _, case in
		{
			{ Blocks.thruster, "region", "topRegion" },
			{ Blocks.radar, "baseRegion", "region" },
			{ Blocks.buildTower, "baseRegion", "region" },
			{ Blocks.segment, "baseRegion", "region" },
			{ Blocks.parallax, "baseRegion", "region" },
		} :: { { any } }
	do
		local block, first, second = case[1], case[2], case[3]
		local before = { block[first], block[second] }
		block[first], block[second] = { name = first }, { name = second }
		local names = drawn.regionNames(block:icons())
		block[first], block[second] = before[1], before[2]
		assert.equal(names, { first, second }, block.name)
	end
end)

tests["a door's plan is drawn open where it will be"] = scoped(function()
	replay.content()
	local door = Blocks.door
	local shut, open = door.region, door.openRegion
	door.region, door.openRegion = "shut", "open"
	local seen = {}
	for _, config in { true, false } do
		table.insert(seen, door:getPlanRegion(BuildPlan.new(0, 0, 0, door, config), nil))
	end
	table.insert(seen, door:getPlanRegion(BuildPlan.new(0, 0, 0, door), nil))
	door.region, door.openRegion = shut, open
	assert.equal(seen, { "open", "shut", "shut" })
end)

tests["a build tower draws what its unit builds, while it has power"] = scoped(function()
	withContent({ "build-tower", "circle-shadow" }, function(list: any)
		local tower, before = Blocks.buildTower, Blocks.buildTower.unitType
		tower.unitType = maker
		local build = tower:newBuilding():create(tower, Team.sharded)
		tower.unitType = before
		local layers = {}
		build.unitField.drawBuilding = function()
			table.insert(layers, Draw.z())
		end
		local regions = { tower.baseRegion, tower.region, tower.glowRegion }
		tower.baseRegion = Core.atlas:find("build-tower")
		tower.region, tower.glowRegion = tower.baseRegion, Core.atlas:find("none")
		for _, efficiency in { 0, 0.5, 1 } do
			build.efficiency = efficiency
			list:begin()
			build:draw()
		end
		tower.baseRegion, tower.region, tower.glowRegion = regions[1], regions[2], regions[3]
		assert.equal(#layers, 2)
	end)
end)

return keep({ Vars }, tests)
