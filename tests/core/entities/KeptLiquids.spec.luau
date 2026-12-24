--!strict
-- Rodustry: original file (GPL-3.0).
-- What a building keeps of its neighbors for dumpLiquid (BuildingComp's drainsOf) is never out of date: a world whose neighbors
-- come, go, are replaced, change their team and are loaded from a save goes as one does whose buildings ask everybody each time.
local assert = require("../../assert")
local keep = require("../../keep")
local Api = require("../../../src/api")
local Building: any = require("../../../src/core/entities/Building")
local DataPatcher: any = require("../../../src/core/mod/DataPatcher")
local Groups: any = require("../../../src/core/gen/Groups")
local Num = require("../../../src/core/java/Num")
local PatchAsset: any = require("../../../src/core/mod/data/PatchAsset")
local Seq: any = require("../../../src/core/arc/struct/Seq")
local Team: any = require("../../../src/core/game/Team")
local Vars = require("../../../src/core/Vars")

local f32 = Num.f32

-- dumpLiquid as upstream has it: asks every neighbor, in turn.
local function askAll(self: any, liquid: any, scaling: number?, outputDir: number?)
	local scl, dir = scaling or 2, outputDir or -1
	local dump = self.cdump
	if self.liquids:get(liquid) <= f32(0.0001) then
		return
	end
	for i = 0, self.proximity.size - 1 do
		self:incrementDump(self.proximity.size)
		local other = self.proximity:get((i + dump) % self.proximity.size)
		if dir ~= -1 and (dir + self.rotation) % 4 ~= self:relativeTo(other) then
			continue
		end
		other = other:getLiquidDestination(self, liquid)
		if other ~= nil and other.block.hasLiquids and self:canDumpLiquid(other, liquid) and other.liquids ~= nil then
			local ofract = f32(other.liquids:get(liquid) / other.block.liquidCapacity)
			local fract = f32(self.liquids:get(liquid) / self.block.liquidCapacity)
			if ofract < fract then
				self:transferLiquid(other, f32(f32(f32(fract - ofract) * self.block.liquidCapacity) / scl), liquid)
			end
		end
	end
end

-- A patch as a world has it while it runs. It gives what takes it back.
local function patch(text: string): () -> ()
	local patcher, asset = DataPatcher.new(), PatchAsset.new(text)
	patcher:apply(Seq.with(asset), Seq.new(), false)
	assert.equal(asset.warnings.size, 0, asset.warnings:toString())
	return function()
		patcher:unapply(false)
	end
end

local function play(keeps: boolean): { string }
	local blocks: { any } = { { block = "core-shard", x = 40, y = 40, team = "sharded" } }
	local function place(block: string, x: number, y: number, rotation: number?)
		table.insert(blocks, { block = block, x = x, y = y, team = "sharded", rotation = rotation })
	end
	-- A router with a container, a turret, a wall and a junction around it, and a tank behind that.
	place("liquid-router", 10, 10)
	place("liquid-container", 12, 10)
	place("copper-wall", 10, 11)
	place("wave", 10, 8)
	place("liquid-junction", 9, 10)
	place("liquid-router", 8, 10)
	-- One whose crafter gives in each direction what goes there, and one with a source.
	place("liquid-router", 20, 20)
	place("silicon-smelter", 22, 20)
	place("cryofluid-mixer", 20, 22)
	place("cryofluid-mixer", 18, 20)
	place("liquid-source", 30, 10)
	place("liquid-router", 31, 10)
	place("bridge-conduit", 32, 10)
	place("bridge-conduit", 35, 10)
	place("liquid-tank", 37, 10)
	local world = Api.createWorld({
		map = { width = 50, height = 50, blocks = blocks } :: any,
		mode = "sandbox",
		seed = 5,
	})
	local lines = {}
	local back: any = nil
	local plain = Building.dumpLiquid
	-- Each class may have a copy of its own.
	local own: { [any]: any } = {}
	local function without()
		for _, build in Groups.build do
			local class = getmetatable(build)
			if own[class] == nil and class.dumpLiquid == plain then
				own[class] = rawget(class, "dumpLiquid") or false
				class.dumpLiquid = askAll
			end
		end
	end
	local ok, err = pcall(function()
		local function at(x: number, y: number): any
			local build = Vars.world:build(x, y)
			assert.truthy(build, `nothing stands at {x}, {y}`)
			return build
		end
		local function set(name: string, x: number, y: number, rotation: number?)
			Vars.world:tile(x, y):setNet(Vars.content:block(name), Team.sharded, rotation or 0)
		end
		local water, oil = Vars.content:liquid("water"), Vars.content:liquid("oil")
		at(30, 10):configured(nil, water)
		at(32, 10):configured(nil, at(35, 10):pos())
		for tick = 1, 260 do
			if tick % 20 == 1 then
				-- always something to give
				local router = Vars.world:build(10, 10)
				if router ~= nil and router.liquids ~= nil then
					router.liquids:reset(if tick >= 200 then oil else water, 18)
				end
				at(20, 20).liquids:reset(water, 18)
			end
			if tick == 20 then
				at(12, 10).tile:remove()
			elseif tick == 40 then
				set("liquid-router", 11, 10)
			elseif tick == 60 then
				-- in place of one that takes water, one that doesn't, and the other way round
				set("copper-wall", 11, 10)
				set("liquid-router", 10, 11)
			elseif tick == 80 then
				at(10, 11):changeTeam(Team.crux)
			elseif tick == 100 then
				at(10, 11):changeTeam(Team.sharded)
			elseif tick == 110 then
				at(8, 10).tile:remove()
			elseif tick == 120 then
				set("conduit", 8, 10, 2)
			elseif tick == 130 then
				at(20, 22).tile:remove()
			elseif tick == 135 then
				set("wave", 20, 22)
			elseif tick == 140 then
				-- the one that keeps goes, and comes back
				at(10, 10).tile:remove()
				set("liquid-container", 11, 9)
			elseif tick == 150 then
				at(11, 9).tile:remove()
				set("liquid-router", 10, 10)
			elseif tick == 180 then
				local saved = world:save()
				world:close()
				world = Api.loadWorld(saved, { seed = 5 })
				water, oil = Vars.content:liquid("water"), Vars.content:liquid("oil")
			elseif tick == 220 then
				-- a mixer that has room takes no water any more
				at(18, 20).liquids:reset(water, 0)
				back = patch('{"block": {"cryofluid-mixer": {"consumes": {"remove": "all", "power": 1}}}}')
			end
			if not keeps then
				without()
			end
			world:step()
			local line = { world:hash() }
			for _, build in Groups.build do
				if build.liquids ~= nil then
					local held = build.liquids:current()
					table.insert(
						line,
						`{build.block.name} {build.tile.x} {build.tile.y} {held.name} {build.liquids:get(held)} {build.cdump}`
					)
				end
			end
			lines[tick] = table.concat(line, "\n")
		end
	end)
	for class, method in own do
		class.dumpLiquid = method or nil
	end
	if back ~= nil then
		back()
	end
	world:close()
	assert.truthy(ok, err)
	return lines
end

return keep({ Vars }, {
	["liquids go where they would if every neighbor was asked"] = function()
		local asked, kept = play(false), play(true)
		for tick, line in asked do
			assert.equal(kept[tick], line, `after {tick} ticks`)
		end
	end,

	["what a building keeps of its neighbors is forgotten as one comes or goes"] = function()
		local world = Api.createWorld({
			map = {
				width = 20,
				height = 20,
				blocks = {
					{ block = "liquid-router", x = 5, y = 5, team = "sharded" },
					{ block = "liquid-router", x = 6, y = 5, team = "sharded" },
				},
			} :: any,
			mode = "sandbox",
			seed = 1,
		})
		local ok, err = pcall(function()
			local router = Vars.world:build(5, 5)
			local water = Vars.content:liquid("water")
			local slot = water.id + 1
			local function others(): number
				router.liquids:reset(water, 10)
				router:dumpLiquid(water)
				return if router.near then (#router.near[slot] - 1) / 5 else 0
			end
			assert.equal(others(), 1)
			local kept = router.near
			assert.equal(others(), 1)
			assert.equal(router.near, kept, "nothing changed, so it is kept")
			Vars.world:build(6, 5).tile:remove()
			assert.equal(router.near, false)
			assert.equal(others(), 0)
			Vars.world:tile(5, 6):setNet(Vars.content:block("liquid-tank"), Team.sharded, 0)
			assert.equal(router.near, false)
		end)
		world:close()
		assert.truthy(ok, err)
	end,
})
