--!strict
-- Rodustry: original file (GPL-3.0).
-- The logic package against upstream's own answers (tools/extract/VectorsSystems.java, logic.json): every operation and
-- condition on every kind of value, whole programs run a step at a time, the text every statement reads and writes, the
-- global variables, and what each content answers to a sensor.
local Fonts: any = require("../../../src/core/ui/Fonts")
local gamefonts = require("../../gamefonts")
local assert = require("../../assert")
local keep = require("../../keep")
local json = require("../../../tools/json")
local Groups = require("../../../src/core/gen/Groups")
local Mathf = require("../../../src/core/arc/math/Mathf")
local Pools = require("../../../src/core/arc/util/pooling/Pools") :: any
local Rand = require("../../../src/core/arc/math/Rand")
local ConditionOp = require("../../../src/core/logic/ConditionOp")
local ContentType = require("../../../src/core/ctype/ContentType")
local DisplayCmd = require("../../../src/core/logic/DisplayCmd")
local fs = require("@lune/fs")
local GameState = require("../../../src/core/core/GameState")
local GlobalVars = require("../../../src/core/logic/GlobalVars")
local LAccess = require("../../../src/core/logic/LAccess")
local LAssembler = require("../../../src/core/logic/LAssembler")
local LExecutor = require("../../../src/core/logic/LExecutor")
local LogicOp = require("../../../src/core/logic/LogicOp")
local Long = require("../../../src/core/java/Long")
local LVar = require("../../../src/core/logic/LVar")
local Team = require("../../../src/core/game/Team")
local UI = require("../../../src/core/core/UI") :: any
local Vars = require("../../../src/core/Vars")
local World = require("../../../src/core/core/World")

local vectors = json.decode(fs.readFile("data/upstream/vectors/logic.json"))
local vars: any = Vars

-- The operations whose Java is a library function that may differ from C's in the last bit.
local LIBRARY = {
	pow = 1,
	log = 1,
	logn = 2,
	log10 = 1,
	sin = 1,
	cos = 1,
	tan = 1,
	asin = 1,
	acos = 1,
	atan = 1,
	len = 0,
}

local scratch = buffer.create(8)

local function bits(x: number): string
	if x ~= x then
		return "7ff8000000000000"
	end
	buffer.writef64(scratch, 0, x)
	return string.format("%08x%08x", buffer.readu32(scratch, 4), buffer.readu32(scratch, 0))
end

local function value(v: any): string
	return if v.isobj then "=" .. LExecutor.PrintI.toString(v.objval) else bits(v.numval)
end

-- Whether two values are the same, or doubles at most ulps apart.
local function near(got: string, want: string, ulps: number): boolean
	if got == want then
		return true
	elseif ulps == 0 or string.sub(got, 1, 1) == "=" or string.sub(want, 1, 1) == "=" then
		return false
	end
	local ghi, glo = Long.fromHex(got)
	local whi, wlo = Long.fromHex(want)
	local hi, lo = Long.sub(ghi, glo, whi, wlo)
	return hi == 0 and lo <= ulps or hi == 0xffffffff and lo >= 2 ^ 32 - ulps
end

local function split(text: string): { string }
	return string.split(text, " ")
end

-- Vectors.java's values, in its order.
local NUMBERS = {
	0,
	-0,
	1,
	-1,
	2,
	3,
	-3,
	0.5,
	-2.5,
	1e-7,
	7.25,
	63,
	255,
	-256,
	100.75,
	1e10,
	-4294967297,
	9007199254740992,
	1e19,
	-1e300,
}

local function withContent()
	Vars.init()
	Vars.content:createBaseContent()
	Vars.content:init()
end

local function named(kind: any, name: string): any
	local found = Vars.content:getByName(kind, name)
	assert.truthy(found, name)
	return found
end

local function operands(): { any }
	local out: { any } = {}
	for _, n in NUMBERS do
		local v = LVar.new("v")
		v.numval = n
		table.insert(out, v)
	end
	for _, o in { false, "text", "text", named(ContentType.item, "copper"), Team.crux } :: { any } do
		local v = LVar.new("v")
		v.isobj = true
		v.objval = if o == false then nil else o
		table.insert(out, v)
	end
	return out
end

-- The world the programs with "block" in them run in.
local function makeWorld()
	local world = World.new()
	vars.world = world
	world:resize(12, 9)
	world.tiles:fill()
	local function block(name: string): any
		return named(ContentType.block, name)
	end
	for _, tile in world.tiles do
		tile.floorField = block(if (tile.x + tile.y) % 2 == 0 then "stone" else "sand-floor")
		tile.overlayField = block(if tile.x == 3 then "ore-copper" else "air")
		tile.blockField = block(if tile.y == 4 then "stone-wall" else "air")
	end
end

local function rulesText(): string
	local r: any = Vars.state.rules
	local out: { string } = {}
	local t = r.teams:get(Team.crux)
	for _, n in
		{
			Vars.state.wave,
			Vars.state.wavetime,
			r.waveSpacing,
			r.enemyCoreBuildRadius,
			r.dropZoneRadius,
			r.unitCap,
			r.musicVolume,
			r.solarMultiplier,
			r.dragMultiplier,
			r.limitX,
			r.limitY,
			r.limitWidth,
			r.limitHeight,
			r.ambientLight:toDoubleBits(),
			t.buildSpeedMultiplier,
			t.unitHealthMultiplier,
			t.unitBuildSpeedMultiplier,
			t.unitMineSpeedMultiplier,
			t.unitCostMultiplier,
			t.unitDamageMultiplier,
			t.blockHealthMultiplier,
			t.blockDamageMultiplier,
			t.rtsMinWeight,
			t.rtsMinSquad,
		}
	do
		table.insert(out, bits(n))
	end
	for _, b in
		{
			r.waveTimer,
			r.waves,
			r.waveSending,
			r.attackMode,
			r.lighting,
			r.canGameOver,
			r.pauseDisabled,
			r.unitLight,
			r.limitMapArea,
			r.bannedBlocks:contains(named(ContentType.block, "router")),
			r.bannedUnits:contains(named(ContentType.unit, "dagger")),
			r.objectiveFlags:contains("flag"),
		}
	do
		table.insert(out, if b then "1" else "0")
	end
	return table.concat(out, " ")
end

-- Runs one program as Java's program() does, by runOnce, or with `ready` as a processor does, by runWhile. Returns the lines that differ, or
-- the error.
local function run(case: any, ready: boolean): { string }
	vars.state = GameState.new()
	if string.find(case.code, "block", 1, true) then
		makeWorld()
	end
	Vars.state.tick = 12345.5
	Vars.state.wavetime = 100
	Vars.logicVars:update()
	GlobalVars.rand:setSeed(99)
	local exec: any = LExecutor.new()
	exec.privileged = case.privileged
	local ok, err = pcall(function()
		exec:load(LAssembler.assemble(case.code, case.privileged))
	end)
	if not ok or case.error ~= nil then
		if ok or case.error == nil or not string.find(tostring(err), case.error, 1, true) then
			return { `error: {if ok then "none" else tostring(err)}, Java's {case.error}` }
		end
		return {}
	end
	local yields = 0
	for _ = 1, if #exec.instructions > 0 then case.steps else 0 do
		local counter = exec.counter.numval
		local at = if counter >= 0 and counter < #exec.instructions then exec.instructions[counter // 1 + 1] else nil
		vars.headless = not (at ~= nil and getmetatable(at) == LExecutor.DrawI)
		if ready then
			-- what is left of 1 is 1 if it yielded
			yields += exec:runWhile(1)
		else
			exec:runOnce()
			if exec.yield then
				yields += 1
			end
			exec.yield = false
		end
	end
	vars.headless = true
	local out: { string } = {}
	local function same(what: string, got: any, want: any)
		if got ~= want then
			table.insert(out, `{what}: {tostring(got)}, Java's {tostring(want)}`)
		end
	end
	same("instructions", #exec.instructions, case.instructions)
	same("yields", yields, case.yields)
	same("stop", exec.stop, case.stop)
	same("text", exec.textBuffer:toString(), case.text)
	local graphics: { string } = {}
	for i = 0, exec.graphicsBuffer.size - 1 do
		local hi, lo = exec.graphicsBuffer:get(i)
		table.insert(graphics, Long.toHex(hi, lo))
	end
	same("graphics", table.concat(graphics, " "), case.graphics)
	local tiles: { string } = {}
	if string.find(case.code, "block", 1, true) then
		for _, tile in Vars.world.tiles do
			table.insert(tiles, `{tile:floor().name},{tile:overlay().name},{tile:block().name}`)
		end
	end
	local wantTiles = if case.tiles == "" then {} else split(case.tiles)
	same("tiles", #tiles, #wantTiles)
	for i, got in tiles do
		same(`tile {i - 1}`, got, wantTiles[i])
	end
	local want = split(case.rules)
	for i, got in split(rulesText()) do
		same(`rule {i}`, got, want[i])
	end
	same(
		"mission",
		tostring(if Vars.state.rules.mission == nil then "null" else Vars.state.rules.mission),
		case.mission
	)
	-- A HashMap orders Java's variables, so each is found by name.
	local byName: { [string]: any } = {}
	for _, v in exec.vars do
		byName[v.name] = v
	end
	same("variables", #exec.vars, #case.vars / 2)
	for i = 1, #case.vars, 2 do
		local v = byName[case.vars[i]]
		same(case.vars[i], if v ~= nil then value(v) else "missing", case.vars[i + 1])
	end
	return out
end

-- Runs fn, then puts back the headless flag, the state and the world it changed.
local function restoring(fn: () -> ())
	withContent()
	local world, headless = vars.world, vars.headless
	local ok, err = pcall(fn)
	vars.world, vars.headless = world, headless
	vars.state = GameState.new()
	if not ok then
		error(err, 0)
	end
end

return keep({}, {
	["every operation and condition gives Java's result on every kind of value"] = function()
		withContent()
		GlobalVars.rand:setSeed(1234)
		local values = operands()
		local wrong: { string } = {}
		local reads: { string } = {}
		for _, a in values do
			for _, n in { a:num(), a:numOrNan(), a:numf(), a:numfOrNan() } do
				table.insert(reads, bits(n))
			end
			table.insert(reads, tostring(a:numi()))
			table.insert(reads, tostring(a:bool()))
		end
		assert.equal(reads, split(vectors.ops[1].reads), "num, numOrNan, numf, numfOrNan, numi and bool")
		local at = 1
		for _, op in LogicOp.all do
			at += 1
			local case = vectors.ops[at]
			assert.equal(op.name, case.op)
			local want, i = split(case.out), 0
			for ai, a in values do
				for bi, b in if op.unary then { values[1] } else values do
					i += 1
					local dest = LVar.new("d")
					LExecutor.OpI.new(op, a, b, dest):run(nil)
					local got = value(dest)
					if not near(got, want[i], LIBRARY[op.name] or 0) then
						table.insert(wrong, `{op.name}({value(a)}, {value(b)}) [{ai}, {bi}]: {got}, Java's {want[i]}`)
					end
				end
			end
			assert.equal(i, #want, op.name)
		end
		for _, op in ConditionOp.all do
			at += 1
			local case = vectors.ops[at]
			assert.equal(op.name, case.condition)
			local out: { string } = {}
			for _, a in values do
				for _, b in values do
					table.insert(out, if op:test(a, b) then "1" else "0")
				end
			end
			assert.equal(table.concat(out), case.out, op.name)
		end
		assert.equal(at, #vectors.ops)
		assert.none(wrong, "operations that differ from Java's")
	end,

	["an operation on small whole numbers gives what it gives on longs"] = function()
		-- Both sides of every bound that the shortcuts of LogicOp have, and a fraction, -0 and what isn't finite.
		local edges = { 0, -0, 0.5, 1, 1.9, 5, 21, 21.9, 22, 31, 32, 33, 63, 64, 65, -1, -0.5, -7, 2 ^ 31 - 1, 2 ^ 31 }
		for _, x in
			{ 0xdeadbeef, 2 ^ 32 - 1, 2 ^ 32 - 0.5, 2 ^ 32, 2 ^ 53 - 1, 2 ^ 63, -2 ^ 31, -2 ^ 40, 0 / 0, math.huge }
		do
			table.insert(edges, x)
		end
		local function shift(op: any): any
			return function(ahi: number, alo: number, _bhi: number, blo: number): (number, number)
				return op(ahi, alo, blo % 64)
			end
		end
		local ops: { [string]: any } = {
			["and"] = Long.band,
			["or"] = Long.bor,
			xor = Long.bxor,
			shl = shift(Long.shl),
			shr = shift(Long.shr),
			ushr = shift(Long.ushr),
		}
		for name, op in ops do
			for _, a in edges do
				for _, b in edges do
					local ahi, alo = Long.fromDouble(a)
					local bhi, blo = Long.fromDouble(b)
					local want = Long.toNumber(op(ahi, alo, bhi, blo))
					assert.equal(bits(LogicOp[name].function2(a, b)), bits(want), `{a} {name} {b}`)
				end
			end
		end
	end,

	["an op reads a number that isn't finite as 0, and leaves a constant as it is"] = function()
		local a, b, dest = LVar.new("a"), LVar.new("b"), LVar.new("dest")
		b.numval = 2
		for _, x in { 0 / 0, math.huge, -math.huge } do
			-- No instruction leaves one, but a field can hold it.
			a.numval = x
			assert.equal({ a:num(), a:numi(), a:numf() }, { 0, 0, 0 })
			LExecutor.OpI.new(LogicOp.add, a, b, dest):run(nil)
			assert.equal(value(dest), bits(2))
			assert.equal(ConditionOp.lessThan:test(a, b), true)
			assert.equal(ConditionOp.greaterThan:test(a, b), false)
		end
		-- And what comes out as one is null, over the number that was there.
		LExecutor.OpI.new(LogicOp.div, b, LVar.new("zero"), dest):run(nil)
		assert.equal({ dest.isobj, dest.objval == nil, dest.numval } :: { any }, { true, true, 2 })

		local constant = LVar.new("constant", nil, true)
		constant.numval = 5
		LExecutor.OpI.new(LogicOp.add, b, b, constant):run(nil)
		assert.equal(value(constant), bits(5))
	end,

	["a printed number is a long's digits"] = function()
		for _, x in
			{ 0, -0, 1, -1, 0.000001, 12.999999, 2 ^ 31, -2 ^ 40, 2 ^ 53 - 1, 1 - 2 ^ 53, 2 ^ 53, -2 ^ 53, 2 ^ 60 }
		do
			local want = Long.toDecimal(Long.fromDouble(math.round(x)))
			assert.equal(LExecutor.PrintI.numberText(x), want)
		end
		assert.equal(LExecutor.PrintI.numberText(2.5), "2.5")
	end,

	["programs leave Java's variables, text, drawings, rules and errors"] = function()
		restoring(function()
			local wrong: { string } = {}
			for i, case in vectors.programs do
				for _, ready in { false, true } do
					local ok, out = pcall(run, case, ready)
					vars.headless = true
					for _, line in if ok then out else { tostring(out) } do
						table.insert(
							wrong,
							`program {i}{if ready then ", made ready" else ""} ({string.sub(case.code, 1, 60)}): {line}`
						)
					end
				end
			end
			assert.none(wrong, "programs that differ from Java's")
		end)
	end,

	["statements read and write Java's text"] = function()
		withContent()
		local wrong: { string } = {}
		for _, case in vectors.parse do
			local ok, out = pcall(function()
				return LAssembler.write(LAssembler.read(case.text, case.privileged))
			end)
			if case.error ~= nil then
				if ok or not string.find(tostring(out), case.error, 1, true) then
					table.insert(wrong, `{case.text}: {tostring(out)}, Java's error {case.error}`)
				end
			elseif not ok or out ~= case.out then
				table.insert(wrong, `{case.text}: {tostring(out)}, Java's {case.out}`)
			end
		end
		assert.none(wrong, "texts that differ from Java's")
	end,

	["the global variables are Java's"] = function()
		withContent()
		-- Java's were read after the last program.
		vars.state = GameState.new()
		Vars.state.tick = 12345.5
		Vars.state.wavetime = 100
		Vars.logicVars:update()
		local wrong: { string } = {}
		local known: { [string]: boolean } = {}
		for _, case in vectors.globals do
			local name, want, unprivileged = case[1], case[2], case[3]
			known[name] = true
			-- The map's size is the last world's, which the programs above cover.
			local v = Vars.logicVars:get(name, true)
			local plain = Vars.logicVars:get(name, false)
			if name ~= "@mapw" and name ~= "@maph" then
				if v == nil or value(v) ~= want then
					table.insert(wrong, `{name}: {if v == nil then "missing" else value(v)}, Java's {want}`)
				elseif plain == nil or value(plain) ~= unprivileged then
					table.insert(wrong, `{name}, unprivileged: Java's {unprivileged}`)
				end
			end
		end
		for _, entry in (Vars.logicVars :: any).vars do
			if not known[entry.key] then
				table.insert(wrong, `{entry.key} isn't Java's`)
			end
		end
		assert.none(wrong, "global variables that differ from Java's")
		local entries: { any } = {}
		for _, entry in Vars.logicVars:getEntries() do
			table.insert(entries, { entry.name, entry.privileged })
		end
		assert.equal(entries, vectors.entries)
	end,

	["the logic ids are Java's, both ways"] = function()
		withContent()
		assert.equal(#vectors.ids, #GlobalVars.writableLookableContent)
		for i, type in GlobalVars.writableLookableContent do
			local case = vectors.ids[i]
			assert.equal(type.name, case[1])
			local names: { string } = {}
			for id = 0, 599 do
				local found = Vars.logicVars:lookupContent(type, id)
				table.insert(names, if found == nil then "-" else found.name)
			end
			assert.equal(table.concat(names, " "), case[2])
			local back: { string } = {}
			for _, content in Vars.content:getBy(type) do
				table.insert(back, tostring(Vars.logicVars:lookupLogicId(content)))
			end
			local want = split(case[3])
			assert.equal(back, want)
		end
	end,

	["content answers a sensor as Java's does"] = function()
		restoring(function()
			Vars.state.rules.buildCostMultiplier = 1.2999999523162842 -- Java's 1.3f
			local types = { block = ContentType.block, unit = ContentType.unit, item = ContentType.item }
			local wrong: { string } = {}
			for _, case in vectors.sense do
				local content = named((types :: any)[case[1]] or ContentType.liquid, case[2])
				local want: { [string]: string } = {}
				local parts = split(case[3])
				for i = 1, #parts - 1, 2 do
					want[parts[i]] = parts[i + 1]
				end
				for _, access in LAccess.all do
					local got = content:sense(access)
					if (if got == got then bits(got) else nil) ~= want[access.name] then
						table.insert(wrong, `{case[2]} {access.name}: {got}, Java's {want[access.name]}`)
					end
				end
				for _, item in Vars.content:items() do
					local got = content:senseContent(item)
					if (if got == got and got ~= 0 then bits(got) else nil) ~= want[item.name] then
						table.insert(wrong, `{case[2]} {item.name}: {got}, Java's {want[item.name]}`)
					end
				end
			end
			assert.none(wrong, "sensors that differ from Java's")
		end)
	end,

	["an executor is initialized once it has an instruction"] = function()
		withContent()
		local exec = LExecutor.new()
		assert.equal(exec:initialized(), false)
		exec:load(LAssembler.assemble("stop", true))
		assert.equal(exec:initialized(), true)
		exec:load(LAssembler.assemble("set a 1\nset b 2", true))
		for i, v in (exec :: any).vars do
			assert.equal(v.id, i - 1, "a variable's id is its index, from 0")
		end
	end,

	["runLogicScript runs a privileged program to its stop, or to its limit"] = function()
		restoring(function()
			LExecutor.runLogicScript('setflag "ran" 1\nstop\nsetflag "after" 1')
			local flags = Vars.state.rules.objectiveFlags
			assert.equal(flags:contains("ran"), true)
			assert.equal(flags:contains("after"), false)
			-- Java's loop counts from 1, so a limit of 2 is one instruction.
			LExecutor.runLogicScript('setflag "first" 1\nsetflag "second" 1\nstop', 2)
			assert.equal(flags:contains("first"), true)
			assert.equal(flags:contains("second"), false)
			LExecutor.runLogicScript(nil)
			LExecutor.runLogicScript("")
		end)
	end,

	["a display command unpacks to what was packed"] = function()
		local hi, lo = DisplayCmd.get(12, 1023, 5, 600, 0, 1, 512)
		assert.equal(DisplayCmd.type(hi, lo), 12)
		assert.equal(DisplayCmd.x(hi, lo), 1023)
		assert.equal(DisplayCmd.y(hi, lo), 5)
		assert.equal(DisplayCmd.p1(hi, lo), 600)
		assert.equal(DisplayCmd.p2(hi, lo), 0)
		assert.equal(DisplayCmd.p3(hi, lo), 1)
		assert.equal(DisplayCmd.p4(hi, lo), 512)
	end,

	["a print drawn on a display is a command for each character"] = function()
		restoring(function()
			makeWorld()
			local exec: any = LExecutor.new()
			exec.privileged = true
			exec:load(LAssembler.assemble('print "x"\ndraw print 0 0 @center 0 0 0', true))
			exec:runOnce()
			vars.headless = false
			-- Fonts.spec holds where each is to Java's.
			local logic = Fonts.logic
			Fonts.logic = gamefonts.font("logic", gamefonts.world())
			exec:runOnce()
			-- A host may show less of a text, or nothing yet.
			local filtered: any = LExecutor.new()
			filtered.privileged = true
			filtered:load(LAssembler.assemble('print "xy"\ndraw print 0 0 @center 0 0 0', true))
			local asked: { string } = {}
			for _, answer in { "", "##" } do
				UI.printed = function(text: string): string
					table.insert(asked, text)
					return answer
				end
				filtered.counter.numval = 0
				filtered:runOnce()
				filtered:runOnce()
			end
			UI.printed = nil
			assert.equal(asked, { "xy", "xy" })
			assert.equal(filtered.textBuffer:length(), 0)
			assert.equal(filtered.graphicsBuffer.size, 2)
			assert.equal(DisplayCmd.p1(filtered.graphicsBuffer:get(1)), string.byte("#"))
			Fonts.logic = logic
			vars.headless = true
			assert.equal(exec.graphicsBuffer.size, 1)
			local hi, lo = exec.graphicsBuffer:get(0)
			assert.equal({ DisplayCmd.type(hi, lo), DisplayCmd.p1(hi, lo) }, { 11, string.byte("x") })
		end)
	end,

	["weatherset starts, renews and cuts weather short as upstream's does"] = function()
		withContent()
		Vars.logicVars:init()
		Groups.init()
		local rand = Mathf.rand
		-- A weather that an earlier spec freed is taken again without the random wind that a new one draws.
		Pools.clear()
		Mathf.rand = Rand.new(11)
		local ok, err = pcall(function()
			for i, step in json.decode(fs.readFile("data/upstream/vectors/logicweather.json")).steps do
				local w: any = nil
				local all = Groups.weather
				local life = string.match(step.step, "^life (%d+)$")
				if life ~= nil then
					all:index(all:size() - 1).life = tonumber(life)
				else
					local exec: any = LExecutor.new()
					exec.privileged = true
					exec:load(LAssembler.assemble(step.step, true))
					exec:runOnce()
					w = exec:optionalVar("w")
				end
				local after = {}
				for _, s in all do
					table.insert(
						after,
						`{s.weather.name} {bits(s.life)} {bits(s.intensity)} {bits(s.opacity)} {bits(s.windVector.x)} {bits(
							s.windVector.y
						)}`
					)
				end
				local at = `step {i}, {step.step}`
				assert.equal(if w == nil then "" else value(w), step.w, at)
				assert.equal(after, step.after, at)
			end
		end)
		Mathf.rand = rand
		Groups.init()
		if not ok then
			error(err, 0)
		end
	end,
})
