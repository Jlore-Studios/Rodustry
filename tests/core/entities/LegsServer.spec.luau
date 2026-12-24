--!strict
-- Rodustry: original file (GPL-3.0).
-- A dedicated server doesn't work out where legs bend (src/core/entities/comp/LegsComp.luau): all else of a legged unit is what it is
-- where they are worked out. Over land, over a lake and across its shore, with feet that strike what stands there.
local assert = require("../../assert")
local keep = require("../../keep")
local Blocks: any = require("../../../src/core/content/Blocks")
local Core: any = require("../../../src/core/arc/Core")
local Damage: any = require("../../../src/core/entities/Damage")
local Groups = require("../../../src/core/gen/Groups")
local LegsComp: any = require("../../../src/core/entities/comp/LegsComp")
local Mathf: any = require("../../../src/core/arc/math/Mathf")
local Rand = require("../../../src/core/arc/math/Rand")
local Rules = require("../../../src/core/game/Rules")
local Team: any = require("../../../src/core/game/Team")
local Time: any = require("../../../src/core/arc/util/Time")
local UnitTypes: any = require("../../../src/core/content/UnitTypes")
local Vars: any = require("../../../src/core/Vars")

local MAP, TICKS = 60, 400

local function prepare()
	Vars.headless = true
	-- a unit over its team's cap would be destroyed
	Core.app = { post = function() end }
	Vars.init()
	Vars.content:createBaseContent()
	Vars.content:init()
end

-- Land with walls, and a lake.
local function makeWorld()
	Groups.clear()
	Vars.netServer = nil
	Vars.initWorld()
	Vars.state.rules = Rules.new()
	Time.clear()
	Time.delta = 1
	Vars.world:loadGenerator(MAP, MAP, function(tiles: any)
		tiles:fill()
		for _, tile in tiles do
			tile:setFloor((if tile.x > 25 then Blocks.deepwater else Blocks.stone):asFloor())
		end
		for y = 4, MAP - 5, 6 do
			tiles:get(18, y):setBlock(Blocks.titaniumWall, Team.crux, 0)
		end
	end)
end

-- What a unit of the kind leaves tick by tick: `held` is all but its joints, `joints` those. Also how many ticks its feet were all deep.
local function walk(name: string, netServer: any): (string, string, number)
	makeWorld()
	Vars.netServer = netServer
	Mathf.rand:setSeed(5)

	local rand = Rand.new(11)
	local unit = UnitTypes[name]:spawn(Team.sharded, 120, 240)
	local held, joints = {}, {}
	local deep = 0
	local dx, dy = 1.5, 0
	for tick = 1, TICKS do
		if tick % 160 == 0 then
			dx, dy = if tick % 320 == 0 then 1.5 else -1.5, rand:range(1)
		end
		unit.deltaX, unit.deltaY = dx, dy
		unit.x += dx
		unit.y += dy
		unit.rotation = rand:random(360)
		LegsComp.update(unit)
		if unit.lastDeepFloor ~= nil then
			deep += 1
		end
		table.insert(held, `{unit.lastDeepFloor ~= nil} {unit.totalLength} {unit.moveSpace} {unit.baseRotation}`)
		for _, leg in unit.legs do
			table.insert(held, `{leg.base.x} {leg.base.y} {leg.group} {leg.moving} {leg.stage}`)
			table.insert(joints, `{leg.joint.x} {leg.joint.y}`)
		end
	end
	local health = 0
	Groups.build:each(function(build: any)
		health += build.health
	end)
	table.insert(held, `{health} {Mathf.rand:nextInt()}`)
	Vars.netServer = nil
	return table.concat(held, "\n"), table.concat(joints, "\n"), deep
end

return keep({ Core, Damage, Vars, Time }, {
	["a server's legs step, strike and sink as those whose joints are worked out"] = function()
		prepare()
		for _, name in { "atrax", "spiroct", "arkyid" } do
			local held, joints, deep = walk(name, nil)
			local server, still, sunk = walk(name, {})
			assert.truthy(held == server, `{name}: something but its joints differs on a server`)
			assert.truthy(joints ~= still, `{name}: a server worked its joints out`)
			assert.truthy(deep > 20 and deep < TICKS - 20, `{name} was over deep water in {deep} of {TICKS} ticks`)
			assert.equal(sunk, deep)
		end
	end,

	["a legged unit sinks from the tick its own feet break the wall it was over"] = function()
		prepare()
		makeWorld()
		-- A lake, and walls where the unit's body is, but not its feet. A blow's own damage waits for the frame's end, but what dies of a
		-- blow can take a wall away at once: so here every blow takes the walls away.
		local walls = {}
		for _, tile in Vars.world.tiles do
			tile:setFloor(Blocks.deepwater:asFloor())
			tile:setAir()
			if tile.y >= 29 and tile.y <= 31 then
				tile:setBlock(Blocks.copperWall, Team.crux, 0)
				table.insert(walls, tile)
			end
		end
		local blows = 0
		Damage.damage = function()
			blows += 1
			for _, tile in walls do
				tile:setAir()
			end
		end
		local unit = UnitTypes.arkyid:spawn(Team.sharded, 160, 240)
		local tick = 0
		repeat
			tick += 1
			unit.deltaX, unit.deltaY = 1.5, 0
			unit.x += 1.5
			assert.truthy(not unit:floorOn():isDeep())
			LegsComp.update(unit)
			assert.equal(unit.lastDeepFloor ~= nil, blows > 0, `tick {tick}`)
		until blows > 0 or tick > 100
		assert.truthy(blows > 0, "no foot came down")
	end,
})
