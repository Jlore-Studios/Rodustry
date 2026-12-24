--!strict
-- Rodustry: original file (GPL-3.0).
-- A titan needs hydrogen to shoot, besides the water that cools it. One that rests without any (Turret.idleFor) hears of the
-- hydrogen that comes, or it would stand still with an enemy before it.
local Api = require("../../../../../../src/api")
local Idle: any = require("../../../../../../src/core/entities/Idle")
local StatusEffects: any = require("../../../../../../src/core/content/StatusEffects")
local Team: any = require("../../../../../../src/core/game/Team")
local Time = require("../../../../../../src/core/arc/util/Time")
local Vars: any = require("../../../../../../src/core/Vars")
local assert = require("../../../../../assert")
local keep = require("../../../../../keep")

-- What a titan does that was saved with a shot loaded and no hydrogen left.
local function play(resting: boolean): { [string]: any }
	Idle.on = resting
	local world = Api.createWorld({
		map = {
			width = 80,
			height = 60,
			blocks = {
				{ block = "core-shard", x = 10, y = 50, team = "sharded" },
				{ block = "titan", x = 20, y = 10, team = "sharded" },
			},
		} :: any,
		mode = "survival",
		seed = 1,
	})
	local out: { [string]: any } = {}
	local ok, err = pcall(function()
		local titan, hydrogen = Vars.world:build(20, 10), Vars.content:liquid("hydrogen")
		for _ = 1, 60 do
			titan:handleItem(titan, Vars.content:item("thorium"))
		end
		while titan.reloadCounter < titan.block.reload do
			titan.liquids:set(hydrogen, 5)
			world:step(20)
		end
		titan.liquids:set(hydrogen, 0)
		local save = world:save()
		world:close()

		world = Api.loadWorld(save)
		titan, hydrogen = Vars.world:build(20, 10), Vars.content:liquid("hydrogen")
		world:step(300)
		out.rests = Idle.rests(titan)
		out.without = titan:estimateDps()
		titan.liquids:add(hydrogen, 20)
		world:step(60)
		-- What the enemy's RtsAI takes it for.
		out.with = titan:estimateDps()

		local enemy = Vars.content:unit("dagger"):spawn(Team.crux, titan.x + 250, titan.y)
		enemy.health = 1e6
		enemy:apply(StatusEffects.unmoving, 1e9)
		local before = titan.totalAmmo
		world:step(300)
		out.shot = before - titan.totalAmmo
		out.hurt = 1e6 - enemy.health
	end)
	world:close()
	assert.truthy(ok, err)
	return out
end

return keep({ Idle, Time, Vars }, {
	["a titan that rested without hydrogen shoots once it has some"] = function()
		local plain, rested = play(false), play(true)
		assert.truthy(rested.rests, "it rests while it has no hydrogen")
		assert.equal(plain.without, 0)
		assert.truthy(plain.with > 0 and plain.shot > 0 and plain.hurt > 0)
		for _, what in { "without", "with", "shot", "hurt" } do
			assert.equal(rested[what], plain[what], what)
		end
	end,
})
