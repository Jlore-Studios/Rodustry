--!strict
-- Rodustry: original file (GPL-3.0).
-- Things that happen to a base, the same every time, for tools/bases to hold two versions of the code to one world: a base
-- that nobody touches says nothing about what is kept until something changes. Each tick hurts and heals buildings,
-- kills some, puts others down, gives and takes items and liquids, turns some off, sets others anew, and has units come.
return function(load: (path: string) -> any, seed: number): (tick: number) -> ()
	local Groups, Vars = load("src/core/gen/Groups"), load("src/core/Vars")
	local LAccess = load("src/core/logic/LAccess")
	local Rand = load("src/core/arc/math/Rand")
	local Team = load("src/core/game/Team")
	local rand = Rand.new(seed)

	local function pick(): any
		return Groups.build:index(rand:randomInt(Groups.build:size() - 1))
	end
	local function item(): any
		return Vars.content:item(rand:randomInt(Vars.content:items().size - 1))
	end

	local function around(build: any, act: (other: any) -> ())
		for dx = -4, 4 do
			for dy = -4, 4 do
				local other = Vars.world:build(build.tile.x + dx, build.tile.y + dy)
				if other ~= nil and not other.dead then
					act(other)
				end
			end
		end
	end

	local acts: { (build: any) -> () } = {
		function(build)
			around(build, function(other)
				other:damage(other.maxHealth * 0.1)
			end)
		end,
		function(build)
			build:damage(build.maxHealth * 0.4)
		end,
		function(build)
			build:heal()
		end,
		function(build)
			build:kill()
		end,
		function(build)
			if build.items ~= nil then
				build.items:clear()
			end
		end,
		function(build)
			local one = item()
			if build.items ~= nil and build:acceptItem(build, one) then
				build:handleItem(build, one)
			end
		end,
		function(build)
			around(build, function(other)
				local one = item()
				if other.items ~= nil and other:acceptItem(build, one) then
					other:handleItem(build, one)
				end
			end)
		end,
		function(build)
			if build.liquids ~= nil then
				local liquid = Vars.content:liquid(rand:randomInt(Vars.content:liquids().size - 1))
				if build:acceptLiquid(build, liquid) then
					build:handleLiquid(build, liquid, build.block.liquidCapacity * 0.3)
				end
			end
		end,
		function(build)
			build:control(LAccess.enabled, if build.enabled then 0 else 1, 0, 0, 0)
		end,
		function(build)
			-- Another of its kind next to it, or what was there replaced.
			local size = build.block.size
			local tile = Vars.world:tile(build.tile.x + size, build.tile.y)
			if tile ~= nil and not build.block.hasUpdate == false and size <= 3 then
				tile:setNet(build.block, build.team, rand:randomInt(3))
			end
		end,
		function(build)
			if build.block.name == "unloader" or build.block.name == "sorter" then
				build:configure(item())
			elseif build.block.lastConfig == nil then
				build:applySlowdown(0.5, 60)
			end
		end,
		function(build)
			build:applyBoost(2, 40)
		end,
		function(build)
			if build.power ~= nil and build.power.graph ~= nil then
				build.power.graph:useBatteries(100000)
			end
		end,
	}
	local UNITS = { "dagger", "flare", "horizon", "poly", "crawler", "fortress", "zenith" }

	return function(tick: number)
		for _ = 1, 6 do
			local build = pick()
			if build ~= nil and not build.dead then
				acts[rand:randomInt(#acts - 1) + 1](build)
			end
		end
		if tick % 10 == 0 then
			local build = pick()
			local unit = Vars.content:unit(UNITS[rand:randomInt(#UNITS - 1) + 1])
			unit:spawn(if tick % 20 == 0 then Team.sharded else build.team, build.x + 80, build.y + 40)
		end
	end
end
