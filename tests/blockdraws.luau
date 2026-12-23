--!strict
-- Rodustry: original file (GPL-3.0).
-- For the specs of what buildings draw: runs a case of tools/extract/VectorsPayloads.java's Draws (that file says what a
-- case holds) in the port, with the same fields and no world, and compares its draw list with what Java's batch was
-- told (tests/drawn.luau). A building answers blends
-- from the case, as Java's subclass does.
local assert = require("./assert")
local BuildPayload = require("../src/core/world/blocks/payloads/BuildPayload")
local BuildPlan = require("../src/core/entities/units/BuildPlan")
local ContentType = require("../src/core/ctype/ContentType")
local Core = require("../src/core/arc/Core")
local Draw = require("../src/core/arc/graphics/g2d/Draw")
local drawn = require("./drawn")
local Layer = require("../src/core/graphics/Layer")
local Num = require("../src/core/java/Num")
local Seq = require("../src/core/arc/struct/Seq")
local Team = require("../src/core/game/Team")
local Texture = require("../src/core/arc/graphics/Texture")
local TextureAtlas = require("../src/core/arc/graphics/g2d/TextureAtlas")
local Tile = require("../src/core/world/Tile")
local Time = require("../src/core/arc/util/Time")
local UnitPayload = require("../src/core/world/blocks/payloads/UnitPayload")
local Vars = require("../src/core/Vars")
local worldreplay = require("./worldreplay")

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
			local content: any = block(owner) or Vars.content:getByName(ContentType.unit, owner)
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

local function value(v: any): any
	if v.f ~= nil then
		return fromBits(v.f)
	elseif v.i ~= nil then
		return v.i
	elseif v.b ~= nil then
		return v.b
	elseif v.payload ~= nil then
		return BuildPayload.new(block(v.payload), Team.sharded)
	elseif v.content ~= nil then
		return Vars.content:getByName((ContentType :: any)[v.content[1]], v.content[2])
	end
	error("a field's value of no known kind", 0)
end

-- Runs a file's cases, and errors at the first draw that differs from Java's.
function blockdraws.run(file: any, case: any)
	worldreplay.launch()
	local list = setup(file.regions)
	local kind = block(case.block)
	local tile = Tile.new(case.x, case.y)
	tile.blockField = kind
	Time.time = fromBits(case.time)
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
			if v.v ~= nil then
				build[name]:set(fromBits(v.v[1]), fromBits(v.v[2]))
			else
				build[worldreplay.RENAMED[name] or name] = value(v)
			end
		end
		Draw.reset()
		Draw.z(Layer.block)
		list:begin()
		if call == "plan" then
			kind:drawPlanRegion(BuildPlan.new(case.x, case.y, case.rot, kind), Seq.new())
		else
			build[call](build)
		end
		local difference = drawn.difference(list, want)
		if difference ~= nil then
			error(`{case.block}, rotation {case.rot}, {call}: {difference}`, 0)
		end
	end
end

-- A unit payload's warning, over a unit type that only draws one region: its size is the unit's elevation, which the
-- payload draws as 0, and the scale.
function blockdraws.warnings(file: any)
	worldreplay.launch()
	local list = setup(file.regions)
	local delta = Time.delta
	local unit = {
		x = 41.5,
		y = -3,
		elevation = 0.75,
		type = {
			draw = function(_type: any, unit: any)
				Draw.rect("warned", unit.x, unit.y, unit.elevation * 10 + 1, Draw.xscl)
			end,
		},
	}
	local payload = UnitPayload.new(unit)
	payload.overlayRegion = Core.atlas:find("warned")
	for i, case in file.warnings do
		payload.overlayTime = fromBits(case[1])
		Time.delta = fromBits(case[2])
		Draw.reset()
		Draw.scl(0.5)
		Draw.z(Layer.blockOver)
		list:begin()
		payload:draw()
		assert.equal(drawn.difference(list, case[3]), nil, `warning {i}`)
		assert.equal(payload.overlayTime, fromBits(case[4]), `warning {i} fades`)
		assert.equal(unit.elevation, fromBits(case[5]), "the unit's elevation is back")
		assert.equal(Draw.z(), fromBits(case[6]), "the layer is back")
	end
	Time.delta = delta
	Draw.scl()
end

-- A spec's tests: one for each case, by its block and its place among that block's.
function blockdraws.tests(file: any): { [string]: () -> () }
	local tests: { [string]: () -> () } = {}
	local counts: { [string]: number } = {}
	for _, case in file.cases do
		local n = (counts[case.block] or 0) + 1
		counts[case.block] = n
		tests[`{case.block} draws as Java's does, {n}`] = function()
			blockdraws.run(file, case)
		end
	end
	if file.warnings ~= nil then
		tests["a unit payload warns as Java's does"] = function()
			blockdraws.warnings(file)
		end
	end
	return tests
end

return blockdraws
