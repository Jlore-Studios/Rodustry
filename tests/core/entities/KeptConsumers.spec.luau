--!strict
-- Rodustry: original file (GPL-3.0).
-- What a block keeps of its consumers for updateConsumption (BuildingComp's planOf) is never out of date, and says what the consumers
-- would: a world of buildings that use power, items and liquids, some of them if there are any, goes as one does whose buildings ask
-- each consumer in each update, as upstream's do. Its teams cheat for a while, and patches change what the blocks consume.
local assert = require("../../assert")
local keep = require("../../keep")
local Api = require("../../../src/api")
local Building: any = require("../../../src/core/entities/Building")
local DataPatcher: any = require("../../../src/core/mod/DataPatcher")
local Groups: any = require("../../../src/core/gen/Groups")
local Num = require("../../../src/core/java/Num")
local PatchAsset: any = require("../../../src/core/mod/data/PatchAsset")
local Seq: any = require("../../../src/core/arc/struct/Seq")
local Vars = require("../../../src/core/Vars")

-- updateConsumption, step by step as upstream has it.
local function askAll(self: any)
	local block = self.block
	if not block.hasConsumers or self:cheating() then
		self.potentialEfficiency = if self.enabled and self:productionValid() then 1 else 0
		self.optionalEfficiency = if self:shouldConsume() then self.potentialEfficiency else 0
		self.efficiency = self.optionalEfficiency
		self.shouldConsumePower = true
		self:updateEfficiencyMultiplier()
		return
	end
	if not self.enabled then
		self.potentialEfficiency, self.efficiency, self.optionalEfficiency = 0, 0, 0
		self.shouldConsumePower = false
		return
	end
	local update = self:shouldConsume() and self:productionValid()
	local minEfficiency = 1
	self.efficiency, self.optionalEfficiency = 1, 1
	self.shouldConsumePower = true
	for _, cons in block.nonOptionalConsumers do
		local result = cons:efficiency(self)
		if cons ~= block.consPower and result <= Num.f32(0.0000001) then
			self.shouldConsumePower = false
		end
		minEfficiency = Num.min(minEfficiency, result)
	end
	for _, cons in block.optionalConsumers do
		self.optionalEfficiency = Num.min(self.optionalEfficiency, cons:efficiency(self))
	end
	self.efficiency = minEfficiency
	self.optionalEfficiency = Num.min(self.optionalEfficiency, minEfficiency)
	self.potentialEfficiency = self.efficiency
	if not update then
		self.efficiency, self.optionalEfficiency = 0, 0
	end
	self:updateEfficiencyMultiplier()
	if update and self.efficiency > 0 then
		for _, cons in block.updateConsumers do
			cons:updateBuilding(self)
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

-- What each of them gets now and then, less than it needs at first, by the block's name.
local FEEDS: { [string]: { { any } } } = {
	["silicon-smelter"] = { { "coal", 1 }, { "sand", 2 } },
	["cryofluid-mixer"] = { { "titanium", 1 }, { "water", 9 } },
	["graphite-press"] = { { "coal", 2 } },
	["kiln"] = { { "lead", 1 }, { "sand", 1 } },
	["mender"] = { { "silicon", 1 } },
	["mend-projector"] = { { "phase-fabric", 1 } },
	["laser-drill"] = { { "water", 3 } },
	["force-projector"] = { { "phase-fabric", 1 }, { "water", 4 } },
	["duo"] = { { "graphite", 5 }, { "water", 5 } },
	["steam-generator"] = { { "coal", 1 }, { "water", 4 } },
	["ground-factory"] = { { "silicon", 5 }, { "lead", 5 } },
	["cultivator"] = { { "water", 12 } },
	["melter"] = { { "scrap", 1 } },
}

local function play(keeps: boolean): { string }
	local blocks: { any } = { { block = "core-shard", x = 60, y = 60, team = "sharded" } }
	local names = {}
	for name in FEEDS do
		table.insert(names, name)
	end
	table.sort(names)
	local places: { { number } } = {}
	for i, name in names do
		local x, y = 8 + (i - 1) % 5 * 8, 8 + (i - 1) // 5 * 8
		places[i] = { x, y }
		table.insert(blocks, { block = name, x = x, y = y, team = "sharded" })
	end
	table.insert(blocks, { block = "power-node-large", x = 25, y = 30, team = "sharded" })
	table.insert(blocks, { block = "solar-panel-large", x = 30, y = 34, team = "sharded" })
	table.insert(blocks, { block = "combustion-generator", x = 21, y = 34, team = "sharded" })
	local world = Api.createWorld({
		map = { width = 70, height = 70, floor = "sand-floor", blocks = blocks } :: any,
		mode = "survival",
		seed = 5,
	})
	local lines = {}
	local plain, back = Building.updateConsumption, nil :: any
	-- Each class may have a copy of its own.
	local own: { [any]: any } = {}
	local ok, err = pcall(function()
		local function at(x: number, y: number): any
			local build = Vars.world:build(x, y)
			assert.truthy(build, `nothing stands at {x}, {y}`)
			return build
		end
		if not keeps then
			for _, build in Groups.build do
				local class = getmetatable(build)
				if own[class] == nil and class.updateConsumption == plain then
					own[class] = rawget(class, "updateConsumption") or false
					class.updateConsumption = askAll
				end
			end
		end
		local coal = Vars.content:item("coal")
		at(25, 30):configured(nil, at(30, 34):pos())
		at(25, 30):configured(nil, at(21, 34):pos())
		local worked = {}
		for tick = 1, 900 do
			for i, name in names do
				local build = at(places[i][1], places[i][2])
				if build.block.consumesPower and build.power and not at(25, 30).power.links:contains(build:pos()) then
					at(25, 30).power.links:add(build:pos())
					build.power.links:add(at(25, 30):pos())
					at(25, 30):updatePowerGraph()
				end
				if (tick + i * 7) % 45 == 0 then
					for _, feed in FEEDS[name] do
						local item, liquid = Vars.content:item(feed[1]), Vars.content:liquid(feed[1])
						if item ~= nil then
							if name == "duo" then
								if build:acceptItem(build, item) then
									build:handleItem(build, item)
								end
							else
								build.items:add(item, feed[2])
							end
						else
							build.liquids:add(liquid, feed[2])
						end
					end
				end
			end
			if tick % 200 == 20 then
				at(21, 34).items:add(coal, 1)
			end
			if tick == 200 then
				Vars.state.rules.teams:get(at(25, 30).team).cheat = true
			elseif tick == 230 then
				Vars.state.rules.teams:get(at(25, 30).team).cheat = false
			elseif tick == 300 then
				at(places[1][1], places[1][2]).enabled = false
			elseif tick == 340 then
				at(places[1][1], places[1][2]).enabled = true
			elseif tick == 400 then
				-- others, more and less of them, and none
				back = patch([[{"block": {
					"silicon-smelter": {"consumes": {"items": ["coal/1", "sand/1"], "power": 0.2}},
					"cryofluid-mixer": {"consumes": {"remove": "all", "power": 0.4, "liquid": "water/0.4"}},
					"kiln": {"consumes": {"remove": "all", "power": 0.1}},
					"graphite-press": {"consumes": {"items": ["coal/3"]}},
					"laser-drill": {"consumes": {"power": 0.7}}
				}}]])
			elseif tick == 650 then
				back()
				back = nil
			elseif tick == 800 then
				at(places[3][1], places[3][2]):applyBoost(2.5, 60)
			end
			world:step(1 + tick // 100 % 3, 1 + tick // 100 % 3)
			local line = { if tick % 25 == 0 then world:hash() else "" }
			for i, name in names do
				local build = at(places[i][1], places[i][2])
				if build.efficiency > 0 then
					worked[name] = true
				end
				table.insert(
					line,
					`{name}: {build.efficiency} {build.optionalEfficiency} {build.potentialEfficiency} {build.shouldConsumePower}`
				)
			end
			lines[tick] = table.concat(line, "\n")
		end
		for _, name in names do
			assert.truthy(worked[name], `{name} never worked`)
		end
	end)
	for class, method in own do
		class.updateConsumption = method or nil
	end
	if back ~= nil then
		back()
	end
	world:close()
	assert.truthy(ok, err)
	return lines
end

return keep({ Vars }, {
	["buildings consume as they would if they asked each consumer in each update"] = function()
		local asked, kept = play(false), play(true)
		for tick, line in asked do
			assert.equal(kept[tick], line, `after {tick} ticks`)
		end
	end,
})
