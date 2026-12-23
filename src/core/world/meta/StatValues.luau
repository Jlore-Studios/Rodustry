--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/meta/StatValues.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: overloads are told apart as they run; see below.

-- Utilities for displaying certain stats in a table.
--
-- A StatValue is a function (StatValue's header), so each factory returns one. It takes the Table it fills.
--
-- The translation:
-- - Overloads by class or arity are one function telling its arguments apart as it runs. A varargs stack list is a Luau
--   array, so items(stacks), items(displayName, stacks), items(timePeriod, stacks), items(filter) and
--   items(timePeriod, filter) are the one `items`, and liquids, content, blocks, stack and ammo likewise.
-- - displayItem(item, amount, timePeriod, showName) is upstream's of a float amount. Its int one, which pads its text less,
--   is displayItemInt.
-- - The modules that need the blocks (Floor, Turret, UnitType, the bullets) are required on first use, since a Block
--   needs this one.
local Collapser = require("../../arc/scene/ui/layout/Collapser")
local Color = require("../../arc/graphics/Color")
local Core = require("../../arc/Core")
local HandCursorListener = require("../../arc/scene/event/HandCursorListener")
local Icon = require("../../gen/Icon")
local Image = require("../../arc/scene/ui/Image")
local ItemStack = require("../../type/ItemStack")
local Mathf = require("../../arc/math/Mathf")
local Num = require("../../java/Num")
local ObjectMap = require("../../arc/struct/ObjectMap")
local Pal = require("../../graphics/Pal")
local PayloadStack = require("../../type/PayloadStack")
local Scaling = require("../../arc/util/Scaling")
local Seq = require("../../arc/struct/Seq")
local Stack = require("../../arc/scene/ui/layout/Stack")
local StatUnit = require("./StatUnit")
local Strings = require("../../arc/util/Strings")
local Styles = require("../../ui/Styles")
local Table = require("../../arc/scene/ui/layout/Table")
local Tooltip = require("../../arc/scene/ui/Tooltip")
local UI = require("../../core/UI")
local Vars = require("../../Vars") :: any

local autoFixed = Strings.autoFixed
local f32 = Num.f32

local StatValues = {}

local FLOAT_MAX = 3.4028234663852886e38
local HUNDREDTH = f32(0.01)

local lazy: { [string]: any } = {}

-- A module that needs the blocks, kept once it's there.
local function late(name: string, load: () -> any): () -> any
	return function(): any
		local module = lazy[name]
		if module == nil then
			module = load()
			lazy[name] = module
		end
		return module
	end
end

local Floor = late("Floor", function(): any
	return (require :: any)("../blocks/environment/Floor")
end)
local Turret = late("Turret", function(): any
	return (require :: any)("../blocks/defense/turrets/Turret")
end)
local UnitType = late("UnitType", function(): any
	return (require :: any)("../../type/UnitType")
end)
local LaserBulletType = late("LaserBulletType", function(): any
	return (require :: any)("../../entities/bullet/LaserBulletType")
end)
local EmpBulletType = late("EmpBulletType", function(): any
	return (require :: any)("../../entities/bullet/EmpBulletType")
end)
local StatusEffects = late("StatusEffects", function(): any
	return (require :: any)("../../content/StatusEffects")
end)

local function bundle(key: string, ...: any): string
	return Core.bundle:format(key, { ... })
end

local function ammoStat(val: number): string
	return (if val > 0 then "[stat]+" else "[negstat]") .. autoFixed(val, 1)
end

local function multStat(val: number): string
	return (if val >= 1 then "[stat]" else "[negstat]") .. autoFixed(val, 2)
end

-- The unit's text after a value.
local function unitText(unit: StatUnit.StatUnit): string
	return (if unit.space then " " else "") .. unit:localized()
end

-- What number() and the modifiers share: the unit's icon and the value, then the unit, as one text or two.
local function valueFn(text: () -> string, unit: StatUnit.StatUnit, merge: boolean): (any) -> ()
	return function(table_: any)
		local l1, l2 = (if unit.icon == nil then "" else unit.icon .. " ") .. text(), unitText(unit)

		if merge then
			table_:add(l1 .. l2):left()
		else
			table_:add(l1):left()
			table_:add(l2):left()
		end
	end
end

function StatValues.string(value: string, args: { any }?): (any) -> ()
	local result = Strings.format(value, args)
	return function(table_: any)
		table_:add(result)
	end
end

function StatValues.bool(value: boolean): (any) -> ()
	return function(table_: any)
		table_:add(if not value then "@no" else "@yes")
	end
end

function StatValues.fixValue(value: number): string
	return autoFixed(value, 3)
end

function StatValues.squared(value: number, unit: StatUnit.StatUnit): (any) -> ()
	return function(table_: any)
		local fixed = StatValues.fixValue(value)
		table_:add(fixed .. "x" .. fixed)
		table_:add(unitText(unit))
	end
end

function StatValues.number(value: number, unit: StatUnit.StatUnit, merge: boolean?): (any) -> ()
	return valueFn(function()
		return StatValues.fixValue(value)
	end, unit, merge == true)
end

function StatValues.multiplierModifier(value: number, unit: StatUnit.StatUnit?, merge: boolean?): (any) -> ()
	return valueFn(function()
		return multStat(value)
	end, unit or StatUnit.multiplier, merge ~= false)
end

function StatValues.percentModifier(value: number, unit: StatUnit.StatUnit?, merge: boolean?): (any) -> ()
	return valueFn(function()
		return ammoStat(f32(f32(value - 1) * 100))
	end, unit or StatUnit.percent, merge ~= false)
end

function StatValues.liquid(liquid: any, amount: number, perSecond: boolean): (any) -> ()
	return function(table_: any)
		table_:add(StatValues.displayLiquid(liquid, amount, perSecond)):left()
	end
end

-- The contents of a list a filter takes, that a player may see.
local function shown(list: any, filter: (any) -> boolean): any
	return list:select(function(i: any): boolean
		return filter(i) and i:unlockedNow() and not i:isHidden()
	end)
end

-- liquids(filter, amount, perSecond), liquids(timePeriod, stacks) and liquids(timePeriod, perSecond, stacks).
function StatValues.liquids(a: any, b: any, c: any): (any) -> ()
	if type(a) == "function" then
		local filter, amount, perSecond = a, b, c
		return function(table_: any)
			local list = shown(Vars.content:liquids(), filter)

			for i = 0, list.size - 1 do
				table_:add(StatValues.displayLiquid(list:get(i), amount, perSecond)):padRight(5)

				if i ~= list.size - 1 then
					table_:add("/")
				end
			end
		end
	end
	local timePeriod: number = a
	local perSecond, stacks = b, c
	if type(b) ~= "boolean" then
		perSecond, stacks = true, b
	end
	return function(table_: any)
		for _, stack in stacks do
			table_
				:add(StatValues.displayLiquid(stack.liquid, f32(stack.amount * f32(60 / timePeriod)), perSecond))
				:padRight(5)
		end
	end
end

-- items(stacks), items(displayName, stacks), items(timePeriod, stacks), items(filter) and items(timePeriod, filter).
function StatValues.items(a: any?, b: any?): (any) -> ()
	if type(a) == "function" then
		return StatValues.items(-1, a)
	elseif type(b) == "function" then
		local timePeriod: number, filter: any = a :: any, b
		return function(table_: any)
			local list = shown(Vars.content:items(), filter)

			for i = 0, list.size - 1 do
				local item = list:get(i)

				table_
					:add(
						if timePeriod <= 0
							then StatValues.displayItem(item)
							else StatValues.displayItemInt(item, 1, timePeriod, true)
					)
					:padRight(5)

				if i ~= list.size - 1 then
					table_:add("/")
				end
			end
		end
	elseif type(a) == "number" then
		local timePeriod, stacks = a, b :: any
		return function(table_: any)
			for _, stack in stacks do
				table_:add(StatValues.displayItemInt(stack.item, stack.amount, timePeriod, true)):padRight(5)
			end
		end
	elseif type(a) == "boolean" then
		local displayName, stacks = a, b :: any
		return function(table_: any)
			for _, stack in stacks do
				table_:add(StatValues.displayItem(stack.item, stack.amount, displayName)):padRight(5)
			end
		end
	end
	return StatValues.items(true, a)
end

function StatValues.displayLiquid(liquid: any, amount: number, perSecond: boolean): any
	local t = Table.new()

	local stack = Stack.new()
	stack:add(Image.new(liquid.uiIcon):setScaling(Scaling.fit))

	if amount ~= 0 then
		local inner = Table.new():left():bottom()
		inner:add(autoFixed(amount, 3)):style(Styles.outlineLabel)
		stack:add(inner)
	end
	t:add(stack)
		:size(Vars.iconMed)
		:padRight(3 + (if amount ~= 0 then (#autoFixed(amount, 3) - 1) * 10 else 0))
		:with(function(s: any)
			StatValues.withTooltip(s, liquid, false)
		end)

	if perSecond and amount ~= 0 then
		t:add(StatUnit.perSecond:localized()):padLeft(2):padRight(5):color(Color.lightGray):style(Styles.outlineLabel)
	end

	t:add(liquid.localizedName)

	return t
end

-- tooltip: false if it's left out.
function StatValues.withTooltip(element: any, content: any, tooltip: boolean?): any
	if content ~= nil then
		if not Vars.mobile then
			if tooltip then
				element:addListener(Tooltip.Tooltips.getInstance():create(content.localizedName, Vars.mobile))
			end
			element:addListener(HandCursorListener.new(function(): boolean
				return not content:isHidden()
			end, true))
		end
		element:clicked(function()
			if not content:isHidden() then
				Vars.ui.content:show(content)
			end
		end)
	end
	return element
end

-- Displays the chance for status effects
function StatValues.statusText(status: any, duration: number, chance: number): string
	return (if chance < 1 then Core.bundle:format("stat.chance", { autoFixed(f32(chance * 100), 4) }) else "")
		.. (if status:hasEmoji() then status:emoji() .. " " else "")
		.. "[stat]"
		.. status.localizedName
		.. (
			if status.reactive
				then ""
				else "[lightgray] ~ [stat]" .. autoFixed(f32(duration / 60), 1) .. "[lightgray] " .. Core.bundle:get(
					"unit.seconds"
				)
		)
end

-- Displays an item with a specified amount.
local function stackOf(region: any, amount: number, content: any, tooltip: boolean): any
	local stack = Stack.new()

	stack:add(Table.new(function(o: any)
		o:left()
		o:add(Image.new(region)):size(32):scaling(Scaling.fit)
	end))

	if amount ~= 0 then
		stack:add(Table.new(function(t: any)
			t:left():bottom()
			t:add(
				if amount >= 1000 or Mathf.equal(amount, Num.toInt(amount))
					then UI.formatAmount(Num.toInt(amount))
					else Num.floatToString(amount)
			)
				:name("stack amount")
				:style(Styles.outlineLabel)
			t:pack()
		end))
	end

	StatValues.withTooltip(stack, content, tooltip)

	return stack
end

-- stack(stack) of an ItemStack or a PayloadStack, stack(item), stack(content, amount) and stack(content, amount, tooltip).
function StatValues.stack(a: any, amount: number?, tooltip: boolean?): any
	if amount == nil then
		if ItemStack.instanceOf(a) or PayloadStack.instanceOf(a) then
			return stackOf(a.item.uiIcon, a.amount, a.item, true)
		end
		return stackOf(a.uiIcon, 0, a, true)
	end
	return stackOf(a.uiIcon, amount, a, tooltip ~= false)
end

-- What an item with a "/sec" qualifier shows, padded by pad from its icon.
local function displayRate(item: any, amount: number, timePeriod: number, showName: boolean, pad: number): any
	local t = Table.new()
	t:add(StatValues.stack(item, amount, not showName))
	t:add(
		(if showName then item.localizedName .. "\n" else "")
			.. "[lightgray]"
			.. autoFixed(f32(amount / f32(timePeriod / 60)), 3)
			.. StatUnit.perSecond:localized()
	)
		:padLeft(pad)
		:padRight(5)
		:style(Styles.outlineLabel)
	return t
end

-- displayItem(item), displayItem(item, amount), displayItem(item, amount, showName), all of an int amount, and
-- displayItem(item, amount, timePeriod, showName) of a float one.
function StatValues.displayItem(item: any, amount: number?, a: any, b: boolean?): any
	if b ~= nil then
		return displayRate(item, amount :: number, a, b, 8)
	end
	local count: number, showName: boolean = amount or 0, a ~= false
	local t = Table.new()
	t:add(StatValues.stack(item, count, not showName))
	if showName then
		t:add(item.localizedName):padLeft(if 4 + count > 99 then 4 else 0)
	end
	return t
end

-- Displays the item with a "/sec" qualifier based on the time period, in ticks.
function StatValues.displayItemInt(item: any, amount: number, timePeriod: number, showName: boolean): any
	return displayRate(item, amount, timePeriod, showName, 2)
end

-- Displays the item with a "/sec" qualifier based on the time period, in ticks.
function StatValues.displayItemPercent(item: any, percent: number, showName: boolean): any
	local t = Table.new()
	t:add(StatValues.stack(item, 0, not showName))
	t:add((if showName then item.localizedName .. "\n" else "") .. "[lightgray]" .. percent .. "%")
		:padLeft(2)
		:padRight(5)
		:style(Styles.outlineLabel)
	return t
end

-- content(content), and content(list), content(list, check) and content(list, check, noneText) of a Seq.
function StatValues.content(a: any, check: ((any) -> boolean)?, noneText: string?): (any) -> ()
	if not Seq.instanceOf(a) then
		return function(table_: any)
			table_:add(Image.new(a.uiIcon)):size(Vars.iconSmall):padRight(3)
			table_:add(a.localizedName):padRight(3)
		end
	end
	local list = a
	return function(table_: any)
		table_:tableCons(function(l: any)
			l:left()

			local any = false
			for i = 0, list.size - 1 do
				local item = list:get(i)

				if check ~= nil and not check(item) then
					continue
				end
				any = true

				if item.uiIcon:found() then
					l:image(item.uiIcon)
						:size(Vars.iconSmall)
						:scaling(Scaling.fit)
						:padRight(2)
						:padLeft(2)
						:padTop(3)
						:padBottom(3)
						:with(function(img: any)
							StatValues.withTooltip(img, item, false)
						end)
				end
				l:add(item.localizedName):left():padLeft(1):padRight(4):colspan(if item.uiIcon:found() then 1 else 2)
				if i % 5 == 4 then
					l:row()
				end
			end

			if not any then
				l:add(noneText or "@none.inmap")
			end
		end)
	end
end

function StatValues.blockEfficiency(floor: any, multiplier: number, startZero: boolean): (any) -> ()
	return function(table_: any)
		table_
			:stack({
				Image.new(floor.uiIcon):setScaling(Scaling.fit),
				Table.new(function(t: any)
					t:top()
						:right()
						:add(
							(if multiplier < 0 then "[scarlet]" elseif startZero then "[accent]" else "[accent]+")
								.. Num.toInt(f32(multiplier * 100))
								.. "%"
						)
						:style(Styles.outlineLabel)
				end),
			})
			:maxSize(64)
	end
end

-- Fills c with fill's blocks that have the attribute and are in the map, and again whenever the map changes.
local function mapBlocks(c: any, attr: any, floating: boolean, checkFloors: boolean, fill: (any) -> ())
	local lastMap: any = nil

	local function rebuild()
		c:clearChildren()
		c:left()

		if Vars.state:isGame() then
			local blocks = Vars.content
				:blocks()
				:select(function(block: any): boolean
					local floor = Floor().instanceOf(block)
					return (not checkFloors or floor)
						and Vars.indexer:isBlockPresent(block)
						and block.attributes:get(attr) ~= 0
						and not (floor and block:isDeep() and not floating)
				end)
				:withCons(function(s: any)
					s:sortFloatf(function(f: any): number
						return f.attributes:get(attr)
					end)
				end)

			if blocks:any() then
				fill(blocks)
			else
				c:add("@none.inmap")
			end
		else
			c:add("@stat.showinmap")
		end
	end

	rebuild()

	--rebuild when map changes.
	c:update(function()
		local current = if Vars.state:isGame() then Vars.state.map else nil

		if current ~= lastMap then
			rebuild()
			lastMap = current
		end
	end)
end

local function floorBlocks(
	attr: any,
	floating: boolean,
	scale: number,
	startZero: boolean,
	checkFloors: boolean
): (any) -> ()
	return function(table_: any)
		table_:tableCons(function(c: any)
			mapBlocks(c, attr, floating, checkFloors, function(blocks: any)
				local i = 0
				for _, block in blocks do
					StatValues.blockEfficiency(block, f32(block.attributes:get(attr) * scale), startZero)(c)
					i += 1
					if i % 5 == 0 then
						c:row()
					end
				end
			end)
		end)
	end
end

-- Expands the spacer on the row above to push everything to the left.
local function growAbove(table_: any)
	if table_:getCells().size > 0 then
		table_:getCells():peek():growX()
	end
	table_:row()
end

local function floorOutputs(
	attr: any,
	floating: boolean,
	scaleEff: number,
	scaleAmount: number,
	outputs: any,
	timePeriod: number,
	checkFloors: boolean
): (any) -> ()
	return function(table_: any)
		growAbove(table_)

		table_
			:tableCons(function(c: any)
				mapBlocks(c, attr, floating, checkFloors, function(blocks: any)
					for _, block in blocks do
						c:table(Styles.grayPanel, function(b: any)
							local efficiency = f32(1 + f32(block.attributes:get(attr) * scaleEff))

							b:image(block.uiIcon):size(40):pad(10):left():scaling(Scaling.fit)
							b:tableCons(function(center: any)
								center:left()

								if outputs ~= nil and outputs:any() then
									for _, output in outputs do
										local scaled =
											f32(output.amount * f32(1 + f32(block.attributes:get(attr) * scaleAmount)))

										center
											:tableCons(function(it: any)
												it:left()
												it:add(
													StatValues.displayItem(
														output.item,
														scaled,
														f32(timePeriod / efficiency),
														true
													)
												)
													:left()
													:padLeft(6)
											end)
											:padRight(8)
									end
								else
									center:add("@none")
								end
							end)
								:left()
								:grow()
							b:add(
								(if efficiency < 1 then "[negstat]" else "[stat]")
									.. bundle("stat.efficiency", StatValues.fixValue(f32(efficiency * 100)))
							)
								:right()
								:pad(10)
								:padRight(15)
						end)
							:growX()
							:pad(5)
							:row()
					end
				end)
			end)
			:growX()
			:colspan(table_:getColumns())
			:row()
	end
end

-- blocks(attr, floating, scale, startZero), blocks(attr, floating, scale, startZero, checkFloors),
-- blocks(attr, floating, scaleEff, scaleAmount, outputs, timePeriod, startZero) and the same with checkFloors, which is
-- true if it's left out. blocks(pred), and blocks(list) of a Seq.
function StatValues.blocks(a: any, b: any?, c: any?, d: any?, e: any?, f: any?, _startZero: any?, h: any?): (any) -> ()
	if type(a) == "function" then
		return StatValues.content(Vars.content:blocks(), a)
	elseif Seq.instanceOf(a) then
		return StatValues.content(a)
	elseif type(d) == "boolean" then
		return floorBlocks(a, b :: any, c :: any, d, e ~= false)
	end
	return floorOutputs(a, b :: any, c :: any, d :: any, e, f :: any, h ~= false)
end

function StatValues.statusEffects(list: any): (any) -> ()
	return StatValues.content(list, nil, "@none")
end

function StatValues.drillables(
	drillTime: number,
	drillMultiplier: number,
	size: number,
	multipliers: any,
	filter: (any) -> boolean
): (any) -> ()
	return function(table_: any)
		table_:row()
		table_
			:tableCons(function(c: any)
				local i = 0
				for _, block in Vars.content:blocks() do
					if not filter(block) then
						continue
					end

					c:table(Styles.grayPanel, function(b: any)
						b:image(block.uiIcon):size(40):pad(10):left():scaling(Scaling.fit)
						b:tableCons(function(info: any)
							info:left()
							info:add(block.localizedName):left():row()
							info:add(block.itemDrop:emoji())
								:with(function(l: any)
									StatValues.withTooltip(l, block.itemDrop)
								end)
								:left()
						end):grow()
						if multipliers ~= nil then
							local base =
								Num.max(f32(drillTime + f32(drillMultiplier * block.itemDrop.hardness)), drillTime)
							b
								:add(
									autoFixed(f32(f32(60 / f32(base / multipliers:get(block.itemDrop, 1))) * size), 2)
										.. StatUnit.perSecond:localized()
								)
								:right()
								:pad(10)
								:padRight(15)
								:color(Color.lightGray)
						end
					end)
						:growX()
						:pad(5)
					i += 1
					if i % 2 == 0 then
						c:row()
					end
				end
			end)
			:growX()
			:colspan(table_:getColumns())
	end
end

-- The rows of the liquids a filter takes: each one's icon and name, how much of it is used a second, and what fill adds.
local function liquidRows(amount: number, filter: (any) -> boolean, fill: (any, any) -> ()): (any) -> ()
	return function(table_: any)
		table_:row()
		table_
			:tableCons(function(c: any)
				for _, liquid in Vars.content:liquids() do
					if not filter(liquid) then
						continue
					end

					c:table(Styles.grayPanel, function(b: any)
						b:image(liquid.uiIcon):size(40):pad(10):left():scaling(Scaling.fit):with(function(i: any)
							StatValues.withTooltip(i, liquid, false)
						end)
						b:tableCons(function(info: any)
							info:add(liquid.localizedName):left():row()
							info:add(autoFixed(f32(amount * 60), 2) .. StatUnit.perSecond:localized())
								:left()
								:color(Color.lightGray)
						end)

						b:tableCons(function(bt: any)
							bt:right():defaults():padRight(3):left()
							fill(bt, liquid)
						end)
							:right()
							:grow()
							:pad(10)
							:padRight(15)
					end)
						:growX()
						:pad(5)
						:row()
				end
			end)
			:growX()
			:colspan(table_:getColumns())
		table_:row()
	end
end

function StatValues.boosters(
	reload: number,
	maxUsed: number,
	multiplier: number,
	baseReload: boolean,
	filter: (any) -> boolean
): (any) -> ()
	return liquidRows(maxUsed, filter, function(bt: any, liquid: any)
		local used = f32(maxUsed * multiplier)
		local reloadRate = f32((if baseReload then 1 else 0) + f32(used * liquid.heatCapacity))
		local standardReload = if baseReload then reload else f32(reload / f32(used * f32(0.4)))
		local result = f32(standardReload / f32(reload / reloadRate))
		bt:add(bundle("bullet.reload", autoFixed(f32(result * 100), 2))):pad(5)
	end)
end

-- itemDurationMultipliers: an ObjectFloatMap, or nil.
function StatValues.itemEffMultiplier(
	efficiency: (any) -> number,
	timePeriod: number,
	filter: (any) -> boolean,
	itemDurationMultipliers: any?
): (any) -> ()
	return function(table_: any)
		growAbove(table_)
		table_
			:tableCons(function(c: any)
				for _, item in shown(Vars.content:items(), filter) do
					local timeMultiplier = if itemDurationMultipliers == nil
						then 1
						else itemDurationMultipliers:get(item, 1)
					local rate = f32(1 / f32(f32(timePeriod * timeMultiplier) / 60))

					c:table(Styles.grayPanel, function(b: any)
						b:image(item.uiIcon):size(40):pad(10):left():scaling(Scaling.fit)
						b:add(
							item.localizedName
								.. (
									if timePeriod > 0
										then "\n[lightgray]"
											.. autoFixed(rate, if rate < HUNDREDTH then 4 else 2)
											.. StatUnit.perSecond:localized()
										else ""
								)
						)
							:left()
							:grow()
						b:add("[stat]" .. bundle("stat.efficiency", StatValues.fixValue(f32(efficiency(item) * 100))))
							:right()
							:pad(10)
							:padRight(15)
					end)
						:growX()
						:pad(5)
						:row()
				end
			end)
			:growX()
			:colspan(table_:getColumns())
			:row()
	end
end

function StatValues.liquidEffMultiplier(
	efficiency: (any) -> number,
	amount: number,
	filter: (any) -> boolean
): (any) -> ()
	return function(table_: any)
		growAbove(table_)
		table_
			:tableCons(function(c: any)
				for _, liquid in shown(Vars.content:liquids(), filter) do
					c
						:table(Styles.grayPanel, function(b: any)
							b:add(StatValues.displayLiquid(liquid, amount, true)):pad(10):left():grow()
							b:add(
								"[stat]"
									.. bundle("stat.efficiency", StatValues.fixValue(f32(efficiency(liquid) * 100)))
							)
								:right()
								:pad(10)
								:padRight(15)
						end)
						:growX()
						:pad(5)
						:row()
				end
			end)
			:growX()
			:colspan(table_:getColumns())
			:row()
	end
end

function StatValues.speedBoosters(
	unit: string,
	amount: number,
	speed: number,
	strength: boolean,
	filter: (any) -> boolean
): (any) -> ()
	return liquidRows(amount, filter, function(bt: any, liquid: any)
		if speed ~= FLOAT_MAX then
			local boost = f32(f32(speed * (if strength then liquid.heatCapacity else 1)) + (if strength then 1 else 0))
			bt:add(Strings.replace(unit, "{0}", "[stat]" .. autoFixed(boost, 2) .. "[lightgray]")):pad(5)
		end
	end)
end

function StatValues.itemBoosters(
	unit: string,
	timePeriod: number,
	speedBoost: number,
	rangeBoost: number,
	items: { any }
): (any) -> ()
	return function(table_: any)
		table_:row()
		table_
			:tableCons(function(c: any)
				c:table(Styles.grayPanel, function(b: any)
					b:tableCons(function(it: any)
						for _, stack in items do
							it:add(
								if timePeriod < 0
									then StatValues.displayItem(stack.item, stack.amount, true)
									else StatValues.displayItemInt(stack.item, stack.amount, timePeriod, true)
							)
								:pad(10)
								:padLeft(15)
								:left()
							it:row()
						end
					end):left()

					b:tableCons(function(bt: any)
						bt:right():defaults():padRight(3):left()
						if rangeBoost ~= 0 then
							bt:add(
								"[lightgray]+[stat]"
									.. autoFixed(f32(rangeBoost / Vars.tilesize), 2)
									.. "[lightgray] "
									.. StatUnit.blocks:localized()
							):row()
						end
						if speedBoost ~= 0 then
							bt:add(
								"[lightgray]"
									.. Strings.replace(
										unit,
										"{0}",
										"[stat]" .. autoFixed(speedBoost, 2) .. "[lightgray]"
									)
							)
						end
					end)
						:right()
						:top()
						:grow()
						:pad(10)
						:padRight(15)
				end)
					:growX()
					:pad(5)
					:padBottom(-5)
					:row()
			end)
			:growX()
			:colspan(table_:getColumns())
		table_:row()
	end
end

-- Adds an info table with an icon and description key from the bundle
local function tableInfo(table_: any, key: string): any
	if not Core.bundle:has(key) then
		return nil
	end
	return table_:tableCons(function(t: any)
		if not Vars.headless then
			t:image(Icon.info:getRegion()):size(20):color(Color.lightGray):scaling(Scaling.fit):padRight(8):padLeft(12)
		end
		t:add("[lightgray]" .. Core.bundle:get(key)):padBottom(10)
	end)
end

-- Adds a note under a value
local function note(table_: any, text: string): any
	table_:row()
	return table_:tableCons(function(t: any)
		if not Vars.headless then
			t:image(Icon.arrowNoteSmall:getRegion())
				:size(15)
				:color(Pal.stat)
				:scaling(Scaling.fit)
				:padRight(6)
				:padLeft(12)
		end
		t:add(text)
	end)
end

--for AmmoListValue
local function sep(table_: any, text: string): any
	table_:row()
	return table_:add(text)
end

function StatValues.weapons(unit: any, weapons: any): (any) -> ()
	return function(table_: any)
		table_:row()
		for i = 0, weapons.size - 1 do
			local weapon = weapons:get(i)

			if weapon.flipSprite or not weapon:hasStats(unit) then
				--flipped weapons are not given stats
				continue
			end

			local region = if weapon.name ~= "" then Core.atlas:find(weapon.name .. "-preview", weapon.region) else nil

			table_
				:table(Styles.grayPanel, function(w: any)
					w:left():top():defaults():padRight(3):left()
					if region ~= nil and region:found() and weapon.showStatSprite then
						w:image(region):size(60):scaling(Scaling.bounded):left():top()
					end
					w:row()
					tableInfo(w, `unit.{unit.name}.weapon.{i}.info`)

					weapon:addStats(unit, w)
				end)
				:growX()
				:pad(5)
				:margin(10)
			table_:row()
		end
	end
end

function StatValues.abilities(abilities: any): (any) -> ()
	return function(table_: any)
		table_:row()
		table_:tableCons(function(t: any)
			local count = 0
			for _, ability in abilities do
				if ability.display then
					ability:displayTable(t)

					count += 1
					if count == 2 then
						count = 0
						t:row()
					end
				end
			end
		end)
	end
end

-- A row of text, and one under it that holds inner, folded away. The button, if it has one, folds and unfolds it.
local function unfolding(bt: any, inner: any, text: string, hasButton: boolean)
	local coll = Collapser.new(inner, true)
	coll:setDuration(f32(0.1))

	bt:tableCons(function(it: any)
		it:left():defaults():left()

		it:add(text)
		if hasButton then
			it:button(Icon.downOpen, Styles.emptyi, function()
				coll:toggle(false)
			end)
				:update(function(i: any)
					i:getStyle().imageUp = if not coll:isCollapsed() then Icon.upOpen else Icon.downOpen
				end)
				:size(8)
				:padLeft(16)
				:expandX()
		end
	end)
	bt:row()
	bt:add(coll)
end

local function percentOf(value: number): number
	return Num.toInt(f32(f32(1 - value) * 100))
end

-- What a bullet's multiplier of the armor it meets does. The keys are of more armor, of some armor pierced, and of armor
-- that helps it.
local function armor(bt: any, value: number, weakness: string, partial: string, anti: string)
	if value ~= 1 then
		if value > 1 then
			sep(bt, bundle(weakness, value))
		elseif Mathf.sign(value) == 1 then
			sep(bt, bundle(partial, percentOf(value)))
		else
			sep(bt, bundle(anti, -value))
		end
	end
end

-- What a bullet does, in bt. t is what fires it, compact whether it's inside another's.
local function bulletStats(bt: any, t: any, type_: any, compact: boolean, blockName: string?)
	local tilesize = Vars.tilesize
	local isTurret = Turret().instanceOf(t)

	bt:left():top():defaults():padRight(3):left()
	--no point in displaying unit icon twice
	if not compact and not isTurret then
		bt:tableCons(function(title: any)
			title:image(t.uiIcon):size(3 * 8):padRight(4):right():scaling(Scaling.fit):top():with(function(i: any)
				StatValues.withTooltip(i, t, false)
			end)

			title:add(t.localizedName):padRight(10):left():top()

			if type_.displayAmmoMultiplier and type_.statLiquidConsumed > 0 then
				title:add(
					"[stat]"
						.. StatValues.fixValue(f32(f32(type_.statLiquidConsumed / type_.ammoMultiplier) * 60))
						.. " [lightgray]"
						.. StatUnit.perSecond:localized()
				)
			end
		end)
		bt:row()
	end

	if blockName ~= nil and t ~= nil then
		tableInfo(bt, `block.{blockName}.{t.name}.info`)
		bt:row()
	end

	if type_.damage > 0 and (type_.collides or type_.splashDamage <= 0) then
		bt:add(
			bundle("bullet.damage", type_.damage)
				.. (
					if type_:continuousDamage() > 0
						then "[lightgray] ~ [stat]"
							.. bundle("bullet.damage", type_:continuousDamage())
							.. StatUnit.perSecond:localized()
						else ""
				)
		)
	end

	if type_.buildingDamageMultiplier ~= 1 then
		sep(
			bt,
			bundle("bullet.buildingdamage", ammoStat(Num.toInt(f32(f32(type_.buildingDamageMultiplier * 100) - 100))))
		)
	end

	if type_.rangeChange ~= 0 and not compact then
		sep(bt, bundle("bullet.range", ammoStat(f32(type_.rangeChange / tilesize))))
	end

	if type_.shieldDamageMultiplier ~= 1 then
		sep(bt, bundle("bullet.shielddamage", ammoStat(Num.toInt(f32(f32(type_.shieldDamageMultiplier * 100) - 100)))))
	end

	if type_.splashDamage > 0 then
		sep(
			bt,
			bundle(
				"bullet.splashdamage",
				Num.toInt(type_.splashDamage),
				Strings.fixed(f32(type_.splashDamageRadius / tilesize), 1)
			)
		)
	end

	if
		type_.statLiquidConsumed <= 0
		and not compact
		and not Mathf.equal(type_.ammoMultiplier, 1)
		and type_.displayAmmoMultiplier
		and (not isTurret or t.displayAmmoMultiplier)
	then
		sep(bt, bundle("bullet.multiplier", Num.toInt(type_.ammoMultiplier)))
	end

	if not compact and not Mathf.equal(type_.reloadMultiplier, 1) then
		local val = Num.toInt(f32(f32(type_.reloadMultiplier * 100) - 100))
		sep(bt, bundle("bullet.reload", ammoStat(val)))
	end

	if type_.knockback > 0 then
		sep(bt, bundle("bullet.knockback", autoFixed(type_.knockback, 2)))
	end

	if type_.healPercent > 0 then
		sep(bt, bundle("bullet.healpercent", autoFixed(type_.healPercent, 2)))
	end

	if type_.healAmount > 0 then
		sep(bt, bundle("bullet.healamount", autoFixed(type_.healAmount, 2)))
	end

	if type_.pierce or type_.pierceCap ~= -1 then
		sep(bt, if type_.pierceCap == -1 then "@bullet.infinitepierce" else bundle("bullet.pierce", type_.pierceCap))
	end

	if type_.incendAmount > 0 then
		sep(bt, "@bullet.incendiary")
	end

	if type_.homingPower > HUNDREDTH then
		sep(bt, "@bullet.homing")
	end

	-- Showing the correct value for lightning damage is annoyinh
	if type_.lightning > 0 then
		sep(
			bt,
			bundle(
				"bullet.lightning",
				type_.lightning,
				if type_.lightningDamage < 0 then type_.damage else type_.lightningDamage
			)
		)
	end

	if LaserBulletType().instanceOf(type_) and type_.lightningSpacing > 0 then
		local b = type_
		local count = Num.toInt(f32(b.length / b.lightningSpacing)) * 2 + 2
		local damage = if b.lightningDamage < 0 then b.damage else b.lightningDamage
		sep(bt, bundle("bullet.lightning", count, damage))
		local length = if b.lightningLengthRand > 0
			then Strings.format(
				"@[]-[stat]@",
				{ autoFixed(b.lightningLength, 2), autoFixed(b.lightningLength + b.lightningLengthRand, 2) }
			)
			else autoFixed(b.lightningLength, 2)
		note(bt, bundle("bullet.lightninginterval", autoFixed(f32(b.lightningSpacing / tilesize), 2), length)):left()
	end

	if EmpBulletType().instanceOf(type_) and type_.radius > 0 then
		local b = type_
		sep(bt, bundle("bullet.empradius", Strings.fixed(f32(b.radius / tilesize), 1)))
		if b.timeDuration > 0 and b.timeIncrease > 1 then
			sep(
				bt,
				bundle(
					"bullet.empboost",
					autoFixed(f32(b.timeIncrease * 100), 2),
					autoFixed(f32(b.timeDuration / 60), 1)
				)
					.. " "
					.. StatUnit.seconds:localized()
			)
		end
		if b.timeDuration > 0 and b.powerSclDecrease < 1 then
			sep(
				bt,
				bundle(
					"bullet.empslowdown",
					"[negstat]" .. autoFixed(f32(f32(b.powerSclDecrease - 1) * 100), 2),
					autoFixed(f32(b.timeDuration / 60), 1)
				)
					.. " "
					.. StatUnit.seconds:localized()
			)
		end
		if not Mathf.equal(b.powerDamageScl, 1) then
			sep(bt, bundle("bullet.empdamage", autoFixed(f32(b.powerDamageScl * 100), 2)))
		end
		if b.hitUnits then
			sep(
				bt,
				bundle(
					"bullet.empunitdamage",
					(if b.unitDamageScl < 1 then "[negstat]" else "") .. autoFixed(f32(b.unitDamageScl * 100), 2)
				)
			)
		end
	end

	if type_.pierceArmor then
		sep(bt, "@bullet.armorpierce")
	end

	if not type_.pierceArmor then
		armor(bt, type_.armorMultiplier, "bullet.armorweakness", "bullet.partialarmorpierce", "bullet.antiarmor")
		armor(
			bt,
			type_.blockArmorMultiplier,
			"bullet.blockarmorweakness",
			"bullet.blockpartialarmorpierce",
			"bullet.blockantiarmor"
		)
	end

	if type_.maxDamageFraction > 0 then
		sep(bt, bundle("bullet.maxdamagefraction", Num.toInt(f32(type_.maxDamageFraction * 100))))
	end

	if type_.suppressionRange > 0 then
		sep(
			bt,
			bundle(
				"bullet.suppression",
				autoFixed(f32(type_.suppressionDuration / 60), 2),
				Strings.fixed(f32(type_.suppressionRange / tilesize), 1)
			)
		)
	end

	-- It is redundant to show the status effect if it can't be applied
	if type_.status ~= StatusEffects().none and type_.statusChance > 0 then
		sep(bt, StatValues.statusText(type_.status, type_.statusDuration, type_.statusChance)):with(function(c: any)
			StatValues.withTooltip(c, type_.status)
		end)
	end

	if not type_.targetMissiles then
		sep(bt, "@bullet.notargetsmissiles")
	end

	if not type_.targetBlocks then
		sep(bt, "@bullet.notargetsbuildings")
	end

	if type_.intervalBullet ~= nil then
		bt:row()

		local ic = Table.new()
		StatValues.ammo(ObjectMap.of(t, type_.intervalBullet), true, false)(ic)
		local rate = f32(f32(type_.intervalBullets / type_.bulletInterval) * 60)
		unfolding(bt, ic, bundle("bullet.interval", autoFixed(rate, 2)), true)
	end

	if type_.fragBullet ~= nil then
		bt:row()

		local fc = Table.new()
		StatValues.ammo(ObjectMap.of(t, type_.fragBullet), true, false)(fc)
		unfolding(bt, fc, bundle("bullet.frags", type_.fragBullets), true)
	end

	if type_.spawnBullets ~= nil and type_.spawnBullets.size > 0 then
		bt:row()

		local sc = Table.new()
		for _, spawned in type_.spawnBullets do
			if spawned.showStats then
				StatValues.ammo(ObjectMap.of(t, spawned), true, false)(sc)
			end
		end
		unfolding(bt, sc, bundle("bullet.spawnBullets", type_.spawnBullets.size), sc:getChildren().size > 0)
	end
end

-- ammo(map), ammo(map, showUnit), ammo(map, blockName), ammo(map, showUnit, blockName), ammo(map, nested, showUnit) and
-- ammo(map, nested, showUnit, blockName).
function StatValues.ammo(map: any, a: any?, b: any?, c: string?): (any) -> ()
	local nested, showUnit, blockName = false, false, c
	if type(b) == "boolean" then
		nested, showUnit = a :: any, b
	elseif type(a) == "string" then
		blockName = a
	else
		showUnit, blockName = a == true, b :: any
	end
	return function(table_: any)
		table_:row()

		local orderedKeys = map:keys():toSeq()
		orderedKeys:sort()

		for _, t in orderedKeys do
			local compact = UnitType().instanceOf(t) and not showUnit or nested

			local type_ = map:get(t)

			if type_.spawnUnit ~= nil and type_.spawnUnit.weapons.size > 0 then
				StatValues.ammo(ObjectMap.of(t, type_.spawnUnit.weapons:first().bullet), nested, false, blockName)(
					table_
				)
				continue
			end

			table_
				:table(Styles.grayPanel, function(bt: any)
					bulletStats(bt, t, type_, compact, blockName)
				end)
				:padLeft(5)
				:padTop(5)
				:padBottom(if compact then 0 else 5)
				:growX()
				:margin(if compact then 0 else 10)
			table_:row()
		end
	end
end

return StatValues
