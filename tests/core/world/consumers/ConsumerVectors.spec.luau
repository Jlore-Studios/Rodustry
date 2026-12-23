--!strict
-- Rodustry: original file (GPL-3.0).
-- Every consumer (src/core/world/consumers) against its Java class: data/upstream/vectors/liquids-consumers.json holds
-- what upstream's consumers did to generated buildings (tools/extract/VectorsLiquids.java), by float bits. A case gives
-- a consumer what the building holds and its time, then runs three rounds of efficiency, efficiencyMultiplier,
-- update(build), efficiency and trigger. The multiplier returns its values in turn, so reading it once more or once
-- less than Java does shows.

local fs = require("@lune/fs")
local assert = require("../../../assert")
local json = require("../../../../tools/json")
local Consume = require("../../../../src/core/world/consumers/Consume")
local ConsumeCoolant = require("../../../../src/core/world/consumers/ConsumeCoolant")
local ConsumeItemCharged = require("../../../../src/core/world/consumers/ConsumeItemCharged")
local ConsumeItemDynamic = require("../../../../src/core/world/consumers/ConsumeItemDynamic")
local ConsumeItemExplode = require("../../../../src/core/world/consumers/ConsumeItemExplode")
local ConsumeItemExplosive = require("../../../../src/core/world/consumers/ConsumeItemExplosive")
local ConsumeItemFilter = require("../../../../src/core/world/consumers/ConsumeItemFilter")
local ConsumeItemFlammable = require("../../../../src/core/world/consumers/ConsumeItemFlammable")
local ConsumeItemList = require("../../../../src/core/world/consumers/ConsumeItemList")
local ConsumeItemRadioactive = require("../../../../src/core/world/consumers/ConsumeItemRadioactive")
local ConsumeItems = require("../../../../src/core/world/consumers/ConsumeItems")
local ConsumeLiquid = require("../../../../src/core/world/consumers/ConsumeLiquid")
local ConsumeLiquidBase = require("../../../../src/core/world/consumers/ConsumeLiquidBase")
local ConsumeLiquidFilter = require("../../../../src/core/world/consumers/ConsumeLiquidFilter")
local ConsumeLiquidFlammable = require("../../../../src/core/world/consumers/ConsumeLiquidFlammable")
local ConsumeLiquids = require("../../../../src/core/world/consumers/ConsumeLiquids")
local ConsumeLiquidsDynamic = require("../../../../src/core/world/consumers/ConsumeLiquidsDynamic")
local ConsumePayloadDynamic = require("../../../../src/core/world/consumers/ConsumePayloadDynamic")
local ConsumePayloadFilter = require("../../../../src/core/world/consumers/ConsumePayloadFilter")
local ConsumePayloads = require("../../../../src/core/world/consumers/ConsumePayloads")
local ConsumePower = require("../../../../src/core/world/consumers/ConsumePower")
local ConsumePowerCondition = require("../../../../src/core/world/consumers/ConsumePowerCondition")
local ConsumePowerDynamic = require("../../../../src/core/world/consumers/ConsumePowerDynamic")
local Events = require("../../../../src/core/arc/Events")
local EventType = require("../../../../src/core/game/EventType")
local ItemModule = require("../../../../src/core/world/modules/ItemModule")
local ItemStack = require("../../../../src/core/type/ItemStack")
local LiquidModule = require("../../../../src/core/world/modules/LiquidModule")
local LiquidStack = require("../../../../src/core/type/LiquidStack")
local Mathf = require("../../../../src/core/arc/math/Mathf")
local Num = require("../../../../src/core/java/Num")
local PayloadSeq = require("../../../../src/core/type/PayloadSeq")
local PayloadStack = require("../../../../src/core/type/PayloadStack")
local PowerModule = require("../../../../src/core/world/modules/PowerModule")
local Seq = require("../../../../src/core/arc/struct/Seq")
local Vars = require("../../../../src/core/Vars")

local cases: { any } = json.decode(fs.readFile("data/upstream/vectors/liquids-consumers.json"))

local float, f32 = Num.intBitsToFloat, Num.f32

-- A float's bits. A result the port forgot to round is no float, and fails here rather than round now.
local function bits(x: number): number
	if x == x and f32(x) ~= x then
		error(`{x} isn't rounded to a float`, 2)
	end
	return Num.floatToRawIntBits(x)
end

local built = false
local function withContent()
	if not built then
		Vars.init()
		Vars.content:createBaseContent()
		Vars.content:init()
		built = true
	end
end

local function item(id: number): any
	return Vars.content:item(id)
end

local function liquid(id: number): any
	return Vars.content:liquid(id)
end

local function good(kind: string, id: number): any
	return if kind == "unit" then Vars.content:unit(id) else Vars.content:block(id)
end

-- Upstream's Probe: a building whose time, efficiency and trigger state are the case's, and that logs its damage.
local function probe(case: any, log: { any }): any
	local delta, edelta, scale = float(case.delta), float(case.edelta), float(case.scale)
	local payloads = PayloadSeq.new()
	local p: any = {
		liquids = LiquidModule.new(),
		items = ItemModule.new(),
		power = PowerModule.new(),
		x = float(case.x),
		y = float(case.y),
		block = nil,
		delta = function(): number
			return delta
		end,
		edelta = function(): number
			return edelta
		end,
		efficiencyScale = function(): number
			return scale
		end,
		consumeTriggerValid = function(): boolean
			return case.trigger
		end,
		shouldConsume = function(): boolean
			return case.shouldConsume
		end,
		getPayloads = function(): any
			return payloads
		end,
		damage = function(_self: any, amount: number)
			table.insert(log, { "damage", bits(amount) })
		end,
	}
	p.power.status = float(case.status)
	for _, give in case.gives do
		if give[1] == "add" then
			p.liquids:add(liquid(give[2]), float(give[3]))
		elseif give[1] == "set" then
			p.liquids:set(liquid(give[2]), float(give[3]))
		elseif give[1] == "item" then
			p.items:add(item(give[2]), give[3])
		else
			payloads:add(good(give[2], give[3]), give[4])
		end
	end
	return p
end

local function state(p: any): any
	local liquids, items, payloads = {}, {}, {}
	for i = 0, Vars.content:liquids().size - 1 do
		local amount = p.liquids:get(liquid(i))
		if amount ~= 0 then
			table.insert(liquids, { i, bits(amount) })
		end
	end
	for i = 0, Vars.content:items().size - 1 do
		local amount = p.items:get(item(i))
		if amount ~= 0 then
			table.insert(items, { i, amount })
		end
	end
	local held = p:getPayloads()
	for _, kind in { "block", "unit" } do
		local all = if kind == "unit" then Vars.content:units() else Vars.content:blocks()
		if held.payloads.size > 0 then
			for i = 0, all.size - 1 do
				local count = held:get(all:get(i))
				if count ~= 0 then
					table.insert(payloads, { kind, i, count } :: { any })
				end
			end
		end
	end
	return { p.liquids:current().id, liquids, p.items:total(), items, held:total(), payloads } :: { any }
end

local function setOf(ids: { number }): { [number]: boolean }
	local set = {}
	for _, id in ids do
		set[id] = true
	end
	return set
end

local function liquidStacks(args: any): { any }
	local out = {}
	for _, stack in args do
		table.insert(out, LiquidStack.new(liquid(stack[1]), float(stack[2])))
	end
	return out
end

local function itemStacks(args: any): { any }
	local out = {}
	for _, stack in args do
		table.insert(out, ItemStack.new(item(stack[1]), stack[2]))
	end
	return out
end

local function payloadStacks(args: any): any
	local out = Seq.new()
	for _, stack in args do
		out:add(PayloadStack.new(good(stack[1], stack[2]), stack[3]))
	end
	return out
end

local make: { [string]: (any, any, { any }) -> any } = {
	liquid = function(args)
		return ConsumeLiquid.new(liquid(args[1]), float(args[2]))
	end,
	liquidFilter = function(args)
		local set = setOf(args[1])
		return ConsumeLiquidFilter.new(function(l: any): boolean
			return set[l.id] == true
		end, float(args[2]))
	end,
	coolant = function(args)
		local coolant = ConsumeCoolant.new(float(args[1]), args[2], args[3])
		coolant.maxTemp = float(args[4])
		coolant.maxFlammability = float(args[5])
		return coolant
	end,
	liquidFlammable = function(args)
		return ConsumeLiquidFlammable.new(float(args[1]), float(args[2]))
	end,
	liquids = function(args)
		return ConsumeLiquids.new(liquidStacks(args))
	end,
	liquidsDynamic = function(args)
		local stacks = liquidStacks(args)
		return ConsumeLiquidsDynamic.new(function(_b: any): { any }
			return stacks
		end)
	end,
	items = function(args)
		return ConsumeItems.new(itemStacks(args))
	end,
	itemDynamic = function(args)
		local stacks = itemStacks(args)
		return ConsumeItemDynamic.new(function(_b: any): { any }
			return stacks
		end)
	end,
	itemFilter = function(args)
		local set = setOf(args)
		return ConsumeItemFilter.new(function(i: any): boolean
			return set[i.id] == true
		end)
	end,
	itemList = function(args)
		local items, multipliers = {}, {}
		for _, id in args[1] do
			table.insert(items, item(id))
		end
		for _, pair in args[2] do
			table.insert(multipliers, item(pair[1]))
			table.insert(multipliers, float(pair[2]))
		end
		local list = ConsumeItemList.new(items)
		list:setMultipliers(multipliers)
		return list
	end,
	charged = function(args)
		return ConsumeItemCharged.new(float(args[1]))
	end,
	explosive = function(args)
		return ConsumeItemExplosive.new(float(args[1]))
	end,
	flammable = function(args)
		return ConsumeItemFlammable.new(float(args[1]))
	end,
	radioactive = function(args)
		return ConsumeItemRadioactive.new(float(args[1]))
	end,
	explode = function(args, p, log)
		local explode = ConsumeItemExplode.new(float(args[1]))
		explode.baseChance = float(args[2])
		explode.damage = float(args[3])
		explode.explodeEffect = {
			at = function(_self: any, x: number, y: number)
				table.insert(log, { "effect", bits(x), bits(y) })
			end,
		}
		p.block = Vars.content:block(args[4])
		return explode
	end,
	payloads = function(args)
		return ConsumePayloads.new(payloadStacks(args))
	end,
	payloadDynamic = function(args)
		local stacks = payloadStacks(args)
		return ConsumePayloadDynamic.new(function(_b: any): any
			return stacks
		end)
	end,
	payloadFilter = function(args)
		local set: { [any]: boolean } = {}
		for _, stack in args do
			set[good(stack[1], stack[2])] = true
		end
		return ConsumePayloadFilter.new(function(c: any): boolean
			return set[c] == true
		end)
	end,
	power = function(args)
		return ConsumePower.new(float(args[1]), float(args[2]), args[3])
	end,
	powerCondition = function(args)
		return ConsumePowerCondition.new(float(args[1]), function(b: any): boolean
			return b:shouldConsume()
		end)
	end,
	powerDynamic = function(args)
		local a = float(args[2])
		return ConsumePowerDynamic.new(float(args[1]), function(b: any): number
			return f32(b.power.status * a)
		end)
	end,
	base = function(_args)
		return Consume.new()
	end,
}

local function marked(filter: { boolean }): { number }
	local out = {}
	for i, on in filter do
		if on then
			table.insert(out, i - 1)
		end
	end
	return out
end

local function replay(case: any)
	local log: { any } = {}
	local p = probe(case, log)
	assert.equal(state(p), case.before, "what it holds")
	local consume = make[case.kind](case.args, p, log)
	local at = 0
	consume.multiplier = function(_b: any): number
		at += 1
		return float(case.multiplier[(at - 1) % #case.multiplier + 1])
	end

	local block: any = {
		hasItems = false,
		acceptsItems = false,
		hasLiquids = false,
		hasPower = false,
		itemFilter = table.create(Vars.content:items().size, false),
		liquidFilter = table.create(Vars.content:liquids().size, false),
	}
	consume:apply(block)
	assert.equal(
		{
			block.hasItems,
			block.acceptsItems,
			block.hasLiquids,
			block.hasPower,
			marked(block.itemFilter),
			marked(block.liquidFilter),
		} :: { any },
		case.applied,
		"apply"
	)
	if ConsumePower.instanceOf(consume) then
		assert.truthy(block.consPower == consume, "apply sets consPower")
	end

	Mathf.rand:setSeed(case.seed)
	for i, step in case.steps do
		local efficiency, multiplier = consume:efficiency(p), consume:efficiencyMultiplier(p)
		consume:updateBuilding(p)
		local updated = state(p)
		local again = consume:efficiency(p)
		consume:trigger(p)
		local power = if ConsumePower.instanceOf(consume) then consume:requestedPower(p) else 0
		assert.equal(
			{ bits(efficiency), bits(multiplier), updated, bits(again), state(p), bits(power), at } :: { any },
			step,
			`round {i}`
		)
	end
	assert.equal(consume:ignore(), case.ignore, "ignore")

	-- upstream's Shown: the numbers display gives its stats, or just the stat for a value that draws itself
	local shown: { any } = {}
	if case.booster then
		assert.truthy(consume:boost() == consume)
	end
	consume:display({
		timePeriod = -1,
		add = function(_self: any, stat: any, value: any, a: any, b: any)
			if type(value) == "number" then
				table.insert(shown, { stat.name, bits(value), a.name } :: { any })
			elseif a ~= nil then
				table.insert(shown, { stat.name, value.id, bits(a), b } :: { any })
			else
				table.insert(shown, { stat.name })
			end
		end,
	})
	assert.equal(shown, case.display, "display")
	local consumes = {}
	if ConsumeLiquidBase.instanceOf(consume) then
		for i = 0, Vars.content:liquids().size - 1 do
			if consume:consumes(liquid(i)) then
				table.insert(consumes, i)
			end
		end
	end
	assert.equal(consumes, case.consumes, "consumes")
	assert.equal(log, case.log, "damage and effects")
end

local specs: { [string]: () -> () } = {}
local kinds: { [string]: { any } } = {}
for i, case in cases do
	kinds[case.kind] = kinds[case.kind] or {}
	table.insert(kinds[case.kind], { i, case })
end

for kind, list in kinds do
	specs[`{kind}: {#list} buildings match Java`] = function()
		withContent()
		for _, entry in list do
			local blasts = 0
			local listener = function()
				blasts += 1
			end
			if kind == "explode" then
				Events.on(EventType.Trigger.blastGenerator, listener)
			end
			local ok, err = pcall(replay, entry[2])
			if kind == "explode" then
				Events.remove(EventType.Trigger.blastGenerator, listener)
				if ok then
					assert.equal(blasts, #entry[2].log // 2, `case {entry[1]}: a blastGenerator a blast`)
				end
			end
			if not ok then
				error(`case {entry[1]}: {err}`, 0)
			end
		end
	end
end

specs["the vectors cover every consumer"] = function()
	for kind in make do
		assert.equal(
			#(kinds[kind] or {}),
			if string.sub(kind, 1, 6) == "liquid" or kind == "power" then 160 else 40,
			kind
		)
	end
	local blasts = 0
	for _, entry in kinds.explode do
		blasts += #entry[2].log
	end
	assert.truthy(blasts > 0, "something exploded")
end

-- A block's filters are as long as the content was when it was made; what came later doesn't fit, and is left out.
specs["apply leaves out content past the end of a block's filter"] = function()
	withContent()
	local last, before = liquid(2), liquid(1)
	local lastItem, beforeItem = item(2), item(1)
	local function any(_x: any): boolean
		return true
	end
	for _, consume in
		{
			ConsumeLiquid.new(last, 1),
			ConsumeLiquid.new(before, 1),
			ConsumeLiquidFilter.new(any, 1),
			ConsumeLiquids.new({ LiquidStack.new(before, 1), LiquidStack.new(last, 1) }),
			ConsumeItems.new({ ItemStack.new(beforeItem, 1), ItemStack.new(lastItem, 1) }),
			ConsumeItemFilter.new(any),
		} :: { any }
	do
		local block: any = { itemFilter = { false, false }, liquidFilter = { false, false } }
		consume:apply(block)
		assert.equal(#block.itemFilter, 2)
		assert.equal(#block.liquidFilter, 2)
	end
	local block: any = { itemFilter = { false, false }, liquidFilter = { false, false } }
	ConsumeLiquid.new(before, 1):apply(block)
	assert.equal(block.liquidFilter, { false, true })
end

return specs
