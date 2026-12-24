--!strict
-- Rodustry: original file (GPL-3.0).
-- What a processor does once instead of anew in each tick: an instruction that is made ready (LRuns.luau) does what its `run` does, whatever its
-- variables hold, and a processor's links are what a look at each of them says, whatever becomes of the buildings.
local assert = require("../../assert")
local keep = require("../../keep")
local Api = require("../../../src/api")
local ConditionOp: any = require("../../../src/core/logic/ConditionOp")
local Groups: any = require("../../../src/core/gen/Groups")
local Idle: any = require("../../../src/core/entities/Idle")
local LAccess: any = require("../../../src/core/logic/LAccess")
local LAssembler: any = require("../../../src/core/logic/LAssembler")
local LExecutor: any = require("../../../src/core/logic/LExecutor")
local LogicOp: any = require("../../../src/core/logic/LogicOp")
local LVar = require("../../../src/core/logic/LVar")
local Mathf: any = require("../../../src/core/arc/math/Mathf")
local Seq = require("../../../src/core/arc/struct/Seq")
local Team: any = require("../../../src/core/game/Team")
local Time: any = require("../../../src/core/arc/util/Time")
local Vars: any = require("../../../src/core/Vars")

local function put(v: any, value: any)
	v.isobj = type(value) ~= "number"
	if v.isobj then
		v.objval = if value == Vars then nil else value
	else
		v.numval = value
	end
end

local function same(a: any, b: any): boolean
	return a == b or (a ~= a and b ~= b)
end

-- What both leave has to be the same: `make` gives an instruction of these variables, `values` what they hold in turn.
local function both(what: string, make: (vars: { any }) -> any, values: { { any } }, privileged: boolean?): number
	local made = 0
	for _, constant in { false, true } do
		local plain, ready = {}, {}
		for i = 1, 4 do
			plain[i], ready[i] = LVar.new(`v{i}`), LVar.new(`v{i}`)
		end
		plain[4].constant, ready[4].constant = constant, constant
		local function set(held: { any })
			for i = 1, 4 do
				put(plain[i], if held[i] == nil then 7 else held[i])
				put(ready[i], if held[i] == nil then 7 else held[i])
			end
		end
		set(values[1])
		-- what a program senses with is a constant
		plain[2].constant, ready[2].constant = true, true
		local one, other = make(plain), make(ready)
		local run = other:ready()
		if run == nil then
			continue
		end
		local execs: { any } = {}
		for i = 1, 2 do
			execs[i] = { counter = LVar.new("@counter"), privileged = privileged == true }
			execs[i].counter.numval = 3
		end
		for _, held in values do
			set(held)
			one:run(execs[1])
			run(other, execs[2])
			made += 1
			for i = 1, 4 do
				local a, b = plain[i], ready[i]
				if a.isobj ~= b.isobj or a.objval ~= b.objval or not same(a.numval, b.numval) then
					error(
						`{what} of {tostring(held[1])} and {tostring(held[2])}: {tostring(b)} {b.numval}, not {tostring(
							a
						)} {a.numval}`
					)
				end
			end
			assert.equal(execs[2].counter.numval, execs[1].counter.numval, what)
		end
	end
	return made
end

local NUMBERS = { 0, -0, 1, -1, 0.5, 2.5, 1e-7, 7, 63, 2 ^ 31, -2 ^ 40, 2 ^ 53, 1e300, 0 / 0, math.huge, -math.huge }

local function pairsOf(values: { any }): { { any } }
	local all = {}
	for _, a in values do
		for _, b in values do
			table.insert(all, { a, b })
		end
	end
	return all
end

local tests: { [string]: () -> () } = {}

tests["an instruction that is made ready does what it does, whatever its variables hold"] = function()
	local values: { any } = table.clone(NUMBERS)
	-- an object, a text, and null (Vars stands for it here)
	for _, object in { Team.sharded, Team.crux, "text", "tex" .. "t", Vars } :: { any } do
		table.insert(values, object)
	end
	local held = pairsOf(values)
	for _, op in LogicOp.all do
		if op ~= LogicOp.rand then
			local made = both(op.name, function(vars)
				return LExecutor.OpI.new(op, vars[1], vars[2], vars[4])
			end, held)
			assert.truthy(made > 0 or op == LogicOp.strictEqual, op.name)
		end
	end
	for _, op in ConditionOp.all do
		for _, address in { 0, 9, -1 } do
			both(`jump {op.name}`, function(vars)
				return LExecutor.JumpI.new(op, vars[1], vars[2], address)
			end, held)
		end
	end
	assert.truthy(both("set", function(vars)
		return LExecutor.SetI.new(vars[1], vars[4])
	end, held) > 0, "set is made ready")
	-- into itself
	both("op into its own", function(vars)
		return LExecutor.OpI.new(LogicOp.add, vars[1], vars[3], vars[1])
	end, held)
end

local function inWorld(blocks: { any }, act: (world: any, at: (number, number) -> any) -> ())
	local world = Api.createWorld({
		map = { width = 50, height = 50, blocks = blocks } :: any,
		mode = "survival",
		seed = 3,
	})
	local ok, err = pcall(act, world, function(x: number, y: number): any
		return Vars.world:build(x, y)
	end)
	world:close()
	assert.truthy(ok, err)
end

tests["a program that is loaded in place of another runs, and so does a jump to between two instructions"] = function()
	inWorld({ { block = "core-shard", x = 40, y = 40, team = "sharded" } }, function()
		local results = {}
		for _, ready in { false, true } do
			local exec = LExecutor.new()
			for _, code in
				{
					"set a 1\nset b 2\nset c 3",
					"set @counter 2.5\nset a 5\nop add b b 7\nset @counter -3",
					"op sub a a 1",
				}
			do
				exec:load(LAssembler.assemble(code, false))
				for _ = 1, 9 do
					if ready then
						assert.equal(exec:runWhile(1.5), 0.5)
					else
						exec:runOnce()
					end
					for _, var in { "a", "b", "@counter" } do
						local v = exec:optionalVar(var)
						table.insert(results, `{code}: {var} {if v ~= nil then v.numval else "none"}`)
					end
				end
			end
		end
		for i = 1, #results / 2 do
			local other = results[i + #results / 2]
			assert.equal(other, results[i])
		end
	end)
end

tests["a sensor that is made ready reads what it reads, of anything and with anything"] = function()
	local names = {
		"container",
		"duo",
		"silicon-smelter",
		"liquid-tank",
		"battery",
		"memory-cell",
		"ground-factory",
		"mechanical-drill",
		"wave",
		"micro-processor",
		"door",
		"force-projector",
	}
	local blocks: { any } = { { block = "core-shard", x = 40, y = 40, team = "sharded" } }
	for i, name in names do
		table.insert(blocks, { block = name, x = 4 + (i - 1) % 6 * 6, y = 6 + (i - 1) // 6 * 8, team = "sharded" })
	end
	inWorld(blocks, function(world, at)
		at(4, 6).items:add(Vars.content:item("copper"), 30)
		at(22, 6).liquids:add(Vars.content:liquid("water"), 90)
		local targets: { any } = {}
		for _, build in Groups.build do
			table.insert(targets, build)
		end
		local unit = Vars.content:unit("dagger"):spawn(Team.sharded, 200, 200)
		for _ = 1, 5 do
			world:step()
		end
		for _, other in { unit, Team.sharded, "text", Seq.new(), Vars.content:item("copper"), Vars, 12 } :: { any } do
			table.insert(targets, other)
		end
		local senses: { any } = table.clone(LAccess.all)
		for _, name in { "copper", "sand" } do
			table.insert(senses, Vars.content:item(name))
		end
		table.insert(senses, Vars.content:liquid("water"))
		table.insert(senses, Vars.content:unit("dagger"))
		table.insert(senses, Vars.content:block("duo"))
		local made = 0
		for _, sense in senses do
			local held = {}
			for _, target in targets do
				table.insert(held, { target, sense })
			end
			-- what it is made ready for isn't what the variable holds any more
			table.insert(held, { targets[1], Vars.content:item("lead") })
			for _, privileged in { false, true } do
				made += both(`sensor of {tostring(sense.name)}`, function(vars)
					return LExecutor.SenseI.new(vars[1], vars[4], vars[2])
				end, held, privileged)
			end
		end
		assert.equal(made, #senses * (#targets + 1) * 4, "all of them are made ready")
	end)
end

tests["a processor has the links that a look at each of them says, whatever becomes of the buildings"] = function()
	for _, name in { "micro-processor", "world-processor" } do
		local blocks: { any } = {
			{ block = "core-shard", x = 40, y = 40, team = "sharded" },
			{ block = name, x = 10, y = 10, team = "sharded" },
		}
		for x = 12, 17 do
			table.insert(blocks, { block = "memory-cell", x = x, y = 10, team = "sharded" })
		end
		table.insert(blocks, { block = "container", x = 12, y = 13, team = "sharded" })
		inWorld(blocks, function(world, at)
			local processor, sharded = at(10, 10), Team.sharded
			-- links as a world processor and one of a player's get them: any place, and what stands there or doesn't
			local places =
				{ { 12, 10 }, { 13, 10 }, { 14, 10 }, { 15, 10 }, { 16, 10 }, { 17, 10 }, { 13, 14 }, { 20, 10 } }
			local LogicLink = processor.block.LogicLink
				or (require :: any)("../../../src/core/world/blocks/logic/LogicBlock").LogicLink
			for i, place in places do
				processor.links:add(LogicLink.new(place[1], place[2], `link{i}`, false))
			end
			processor:updateCode("getlink a 0\nsensor b a @totalItems\nset n @links\n")
			local function build(block: string, x: number, y: number, team: any)
				Vars.world:tile(x, y):setNet(Vars.content:block(block), team, 0)
			end
			local rules = Vars.state.rules
			local looked, full = 0, processor.validLink
			processor.validLink = function(self: any, other: any): boolean
				looked += 1
				return full(self, other)
			end
			for tick = 1, 160 do
				if tick == 10 then
					at(12, 10):kill()
				elseif tick == 20 then
					at(13, 10):changeTeam(Team.crux)
				elseif tick == 30 then
					at(13, 10):changeTeam(sharded)
				elseif tick == 40 then
					build("container", 12, 10, sharded)
				elseif tick == 50 then
					at(14, 10).tile:remove()
					build("switch", 14, 10, sharded)
				elseif tick == 60 then
					build("memory-cell", 20, 10, sharded)
				elseif tick == 70 then
					at(15, 10).dead = true
				elseif tick == 75 then
					at(15, 10).dead = false
				elseif tick == 80 then
					rules.worldProcessorPlayerLink = false
				elseif tick == 90 then
					rules.worldProcessorPlayerLink = true
				elseif tick == 100 then
					processor:changeTeam(Team.crux)
				elseif tick == 110 then
					processor:changeTeam(sharded)
				elseif tick == 120 then
					Vars.world:tile(16, 10):setNet(Vars.content:block("build1"), sharded, 0)
				elseif tick == 130 then
					rules.worldProcessorPlayerLink = false
					rules.defaultTeam = Team.crux
				elseif tick == 135 then
					rules.defaultTeam = sharded
				elseif tick == 140 then
					rules.worldProcessorPlayerLink = true
				end
				looked = 0
				world:step()
				local valid = {}
				for _, link in processor.links do
					local build = at(link.x, link.y)
					assert.equal(link.valid, full(processor, build), `{name}, tick {tick}, {link.name}`)
					assert.truthy(link.lastBuild == build, `{name}, tick {tick}: {link.name} is another building`)
					if link.valid then
						table.insert(valid, build)
						assert.truthy(
							link.logicVar == nil or link.logicVar.objval == build,
							`{name}, {link.name}'s variable`
						)
					end
				end
				assert.equal(#processor.executor.links, #valid, `{name}, tick {tick}`)
				for i, build in valid do
					assert.truthy(processor.executor.links[i] == build, `{name}, tick {tick}, link {i}`)
				end
				if tick == 9 then
					assert.equal(looked, 0, "nothing has changed, so no link is looked at")
				end
			end
		end)
	end
end

return keep({ Idle, Mathf, Time, Vars }, tests)
