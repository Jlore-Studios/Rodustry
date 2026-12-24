--!strict
-- Rodustry: original file (GPL-3.0).
-- A turret's update asks once for what upstream asks several times: whether its target is still one, and what ammo it has. Here something
-- in the same update changes the answer, so an old one would show. And its unit is told only what is new to it.
local assert = require("../../assert")
local keep = require("../../keep")
local Api = require("../../../src/api")
local LAccess: any = require("../../../src/core/logic/LAccess")
local Team: any = require("../../../src/core/game/Team")
local Turret: any = require("../../../src/core/world/blocks/defense/turrets/Turret")
local Vars: any = require("../../../src/core/Vars")

local function item(name: string): any
	return Vars.content:item(name)
end

-- A duo with graphite in a world of its own.
local function with(run: (duo: any, world: any) -> ())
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
		-- enough for all of its shots
		for _ = 1, 5 do
			duo:handleItem(nil, item("graphite"))
		end
		world:step()
		run(duo, world)
	end)
	world:close()
	if not ok then
		error(err, 0)
	end
end

return keep({ Vars }, {
	["in the tick that logic lets go of a turret it has nothing to shoot at"] = function()
		with(function(duo, world)
			-- straight up, where it points
			duo:control(LAccess.shoot, 10, 24, 1, 0)
			world:step()
			assert.truthy(duo.wasShooting, "logic has it shoot")
			local ticks = 1
			while duo.logicControlTime > 0 do
				assert.truthy(duo.wasShooting, "until logic lets go")
				world:step()
				ticks += 1
			end
			assert.equal(ticks, Turret.logicControlCooldown)
			assert.equal(duo.wasShooting, false)
			assert.equal(duo.target, nil)
		end)
	end,

	["a turret that heals asks for its target again, whose side goes by its ammo"] = function()
		with(function(duo)
			local asked = 0
			function duo.validateTarget(self: any): boolean
				asked += 1
				return Turret.TurretBuild.validateTarget(self)
			end
			-- none looks for a target now, which has it asked again as well
			function duo.timer(): boolean
				return false
			end
			for _, heals in { false, true } do
				duo.block = setmetatable({ targetHealing = heals }, { __index = duo.block })
				asked = 0
				duo:updateTile()
				assert.equal(asked, if heals then 2 else 1)
			end
		end)
	end,

	["a turret whose cooling took its ammo has none, whether that says so or not"] = function()
		for _, says in { true, false } do
			with(function(duo)
				local looked = 0
				function duo.findTarget()
					looked += 1
				end
				function duo.timer(): boolean
					return true
				end
				duo.reloadCounter = 0
				duo:updateTile()
				assert.equal(looked, 1, "one with ammo looks for a target")
				function duo.updateCooling(self: any): boolean?
					self.ammo:clear()
					self.totalAmmo = 0
					return if says then true else nil
				end
				duo.reloadCounter = 0
				duo:updateTile()
				assert.equal(looked, 1, "one without doesn't")
			end)
		end
	end,

	["a turret's unit is where the turret is, as healthy, and of its team"] = function()
		with(function(duo)
			local unit = duo:ownUnit()
			for _, by in { { 8, 0 }, { 0, 8 }, { -16, -16 } } do
				-- as one that is carried
				duo.x += by[1]
				duo.y += by[2]
				duo.health -= 1
				duo:updateTile()
				assert.equal(unit.x, duo.x)
				assert.equal(unit.y, duo.y)
				assert.equal(unit.health, duo.health)
			end
			duo.team = Team.crux
			duo:updateTile()
			assert.equal(unit.team, Team.crux)
			assert.equal(duo.team, Team.crux)
		end)
	end,
})
