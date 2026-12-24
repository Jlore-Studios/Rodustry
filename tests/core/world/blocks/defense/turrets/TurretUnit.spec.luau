--!strict
-- Rodustry: original file (GPL-3.0).
-- A turret's unit is made when it is first wanted, not with the turret as Java's is. Nobody can tell: not by its ids and random
-- numbers, which the turret takes at the same moment, nor by what the unit says when it is there.
local assert = require("../../../../../assert")
local keep = require("../../../../../keep")
local Api = require("../../../../../../src/api")
local Blocks: any = require("../../../../../../src/core/content/Blocks")
local EntityGroup = require("../../../../../../src/core/entities/EntityGroup")
local LAccess: any = require("../../../../../../src/core/logic/LAccess")
local Mathf = require("../../../../../../src/core/arc/math/Mathf")
local Team: any = require("../../../../../../src/core/game/Team")
local UnitTypes: any = require("../../../../../../src/core/content/UnitTypes")
local Vars: any = require("../../../../../../src/core/Vars")

local MADE = 12

local function with(run: (duo: any, world: any) -> ()): ()
	local world = Api.createWorld({
		map = {
			width = 40,
			height = 40,
			blocks = {
				{ block = "core-shard", x = 30, y = 30, team = "sharded" },
				{ block = "duo", x = 10, y = 12, team = "sharded" },
			},
		} :: any,
		mode = "survival",
		seed = 5,
	})
	local ok, err = pcall(function()
		local duo = Vars.world:build(10, 12)
		for _ = 1, 3 do
			duo:handleItem(nil, Vars.content:item("graphite"))
		end
		run(duo, world)
	end)
	world:close()
	if not ok then
		error(err, 0)
	end
end

local function source(): { number }
	local a, b = Mathf.rand:getState(0)
	local c, d = Mathf.rand:getState(1)
	return { a, b, c, d, EntityGroup.lastId }
end

local function told(unit: any): { any }
	return {
		unit.id,
		unit.team.name,
		unit.x,
		unit.y,
		unit.rotation,
		unit.aimX,
		unit.aimY,
		unit.health,
		unit.maxHealth,
		unit.hitSize,
		unit.ammo,
		unit.isShooting,
		unit.elevation,
		getmetatable(unit.controller) ~= nil and unit:isAI(),
	}
end

-- What the unit of a duo says when it is asked for at a tick: made then, or at the start. A dagger comes near and is shot at from tick
-- 12 on, and the duo is hurt and moved.
local function at(asked: number, early: boolean): ({ any }, { number }, string)
	local says, from, hash
	with(function(duo, world)
		if early then
			duo:ownUnit()
		end
		for tick = 1, asked do
			if tick == MADE then
				UnitTypes.dagger:spawn(Team.crux, duo.x + 50, duo.y + 30)
			elseif tick == 5 then
				duo.health -= 7
			elseif tick == 8 then
				duo.x += 3
			end
			world:step()
		end
		if asked == 10 then
			-- as on a client, which a server tells where it points, between two updates
			duo.rotationField = 33
		end
		says, from, hash = told(duo:unit()), source(), world:hash()
	end)
	return says, from, hash
end

return keep({ Vars }, {
	["a new turret takes the id and the random numbers that its unit's making takes"] = function()
		with(function()
			local start = source()
			local built = Blocks.duo:newBuilding()
			local after = source()
			Mathf.rand:setState(start[1], start[2], start[3], start[4])
			EntityGroup.lastId = start[5]
			EntityGroup.nextId()
			local unit = UnitTypes.block:create(Team.derelict)
			assert.equal(source(), after)
			assert.equal(built.unitId, unit.id)
			assert.truthy(after[1] ~= start[1] or after[2] ~= start[2], "it draws some")
		end)
	end,

	["the rules of the derelict team are there once a turret is, as its unit's making has them there"] = function()
		with(function(duo)
			local rules = Vars.state.rules
			local teams, id = rules.teams.values, Team.derelict.id + 1
			for _, waves in { true, false } do
				rules.waves, teams[id] = waves, nil
				UnitTypes.block:create(Team.derelict)
				assert.equal(teams[id] ~= nil, waves)
				teams[id] = nil
				Blocks.duo:newBuilding()
				assert.equal(teams[id] ~= nil, waves)
				-- One that comes late, when the rules are others, doesn't change them.
				rules.waves = true
				duo.unitField = nil
				duo:ownUnit()
				assert.equal(teams[id] ~= nil, waves)
			end
		end)
	end,

	["a turret's unit that comes late is the one that was there all along"] = function()
		for _, tick in { 0, 1, 7, 10, MADE, MADE + 9, MADE + 30, MADE + 60 } do
			local late, source1, hash1 = at(tick, false)
			local early, source2, hash2 = at(tick, true)
			assert.equal(late, early, `at tick {tick}`)
			assert.equal(source1, source2, `ids and random numbers at tick {tick}`)
			assert.equal(hash1, hash2, `the world at tick {tick}`)
		end
	end,

	["a turret has a unit from its first target on, or once somebody asks for it"] = function()
		with(function(duo, world)
			world:step(30)
			assert.equal(duo:sense(LAccess.controlled), 0)
			assert.equal(duo:isControlled(), false)
			assert.equal(duo:controlled(), false)
			assert.equal(duo.unitField, nil)
			UnitTypes.dagger:spawn(Team.crux, duo.x + 50, duo.y + 30)
			world:step(40)
			assert.truthy(duo.target ~= nil and duo.unitField ~= nil, "it aims")
			assert.equal(duo.unitField.aimX, duo.targetPos.x)
			assert.equal(duo:unit(), duo.unitField)
		end)
		with(function(duo)
			local unit = duo:unit()
			assert.equal(duo:unit(), unit)
			assert.equal(unit.tile, duo)
			assert.equal(unit.team, Team.sharded)
		end)
	end,
})
