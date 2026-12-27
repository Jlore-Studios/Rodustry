--!strict
-- Rodustry: original file (GPL-3.0).
-- The first ticks of a world, when every building of a base is awake at once: they come to rest within a few of them, and what goes by
-- a block alone is worked out once and not for each of its buildings.
local assert = require("../../assert")
local keep = require("../../keep")
local Api = require("../../../src/api")
local BuildingComp: any = require("../../../src/core/entities/comp/BuildingComp")
local Groups: any = require("../../../src/core/gen/Groups")
local Vars = require("../../../src/core/Vars")

local MANY = 64

-- Runs in a world with a core and so many turrets without ammo, with nobody to shoot at.
local function base(run: (world: any) -> ())
	local blocks: { any } = { { block = "core-shard", x = 40, y = 40, team = "sharded" } }
	for n = 0, MANY - 1 do
		table.insert(blocks, { block = "duo", x = 4 + n % 8 * 3, y = 4 + n // 8 * 3, team = "sharded" })
	end
	local world = Api.createWorld({
		map = { width = 50, height = 50, blocks = blocks } :: any,
		mode = "sandbox",
		seed = 5,
	})
	local ok, err = pcall(run, world)
	world:close()
	assert.truthy(ok, err)
end

local function duos(): { any }
	local found = {}
	for _, build in Groups.build do
		if build.block.name == "duo" then
			table.insert(found, build)
		end
	end
	assert.equal(#found, MANY, "duos")
	return found
end

-- Runs with a method of a class counted.
local function counted(class: any, name: string, run: (calls: () -> number) -> ())
	local own, method = rawget(class, name), class[name]
	local calls = 0
	class[name] = function(...: any): ...any
		calls += 1
		return method(...)
	end
	local ok, err = pcall(run, function()
		return calls
	end)
	class[name] = own
	assert.truthy(ok, err)
end

return keep({ Vars }, {
	["a new base comes to rest in its first ticks, and none is asked in the very first"] = function()
		base(function(world)
			local builds, idle = duos(), Groups.build.idle
			counted(getmetatable(builds[1]), "idleFor", function(calls)
				world:step()
				assert.equal(calls(), 0, "asked in the first tick")
				world:step(6)
				for _, build in builds do
					assert.truthy(
						idle.untils[build.index__build + 1] > idle.clock,
						`the duo at {build.tile.x}, {build.tile.y} is awake after 7 ticks`
					)
				end
				-- Each says it twice, and the net under a forgotten wake (Idle's tidy) asks one more in each tick.
				assert.truthy(calls() <= MANY * 2 + 7, `{calls()} questions for {MANY} duos`)
			end)
		end)
	end,

	["which items a block takes is worked out once for all of its buildings"] = function()
		base(function()
			local builds = duos()
			BuildingComp.forgetKept()
			counted(getmetatable(builds[1]), "itemsTaken", function(calls)
				for _, build in builds do
					local filter = BuildingComp.itemsWanted(build)
					assert.truthy(filter[Vars.content:item("graphite").id + 1], "a duo takes graphite")
					assert.equal(filter[Vars.content:item("sand").id + 1], false, "a duo takes no sand")
				end
				assert.equal(calls(), 1, "times worked out")
				-- a patch may have changed the block
				BuildingComp.forgetKept()
				BuildingComp.itemsWanted(builds[1])
				assert.equal(calls(), 2, "times worked out after a patch")
			end)
		end)
	end,
})
