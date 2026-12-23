--!strict
-- Rodustry: original file (GPL-3.0).
-- arc.scene.actions against Java's results in data/upstream/vectors/scene-actions.json (tools/extract/VectorsArcScene.java):
-- scripts that build trees of actions at random, on a few elements, and act. Each step has what it returned, what the
-- actions ran, every element it changed, and how many of each action the pools hold.
local fs = require("@lune/fs")
local assert = require("../../../assert")
local json = require("../../../../tools/json")
local scenes = require("../../../scenes")
local Action = require("../../../../src/core/arc/scene/Action")
local Actions = require("../../../../src/core/arc/scene/actions/Actions")
local Align = require("../../../../src/core/arc/util/Align")
local Class = require("../../../../src/core/java/Class")
local Color = require("../../../../src/core/arc/graphics/Color")
local Core = require("../../../../src/core/arc/Core")
local DelayAction = require("../../../../src/core/arc/scene/actions/DelayAction")
local Element = require("../../../../src/core/arc/scene/Element")
local FloatAction = require("../../../../src/core/arc/scene/actions/FloatAction")
local IntAction = require("../../../../src/core/arc/scene/actions/IntAction")
local Interp = require("../../../../src/core/arc/math/Interp")
local Num = require("../../../../src/core/java/Num")
local Obj = require("../../../../src/core/java/Obj")
local Pools = require("../../../../src/core/arc/util/pooling/Pools")
local RepeatAction = require("../../../../src/core/arc/scene/actions/RepeatAction")
local RotateToAction = require("../../../../src/core/arc/scene/actions/RotateToAction")
local ScaleByAction = require("../../../../src/core/arc/scene/actions/ScaleByAction")
local ScaleToAction = require("../../../../src/core/arc/scene/actions/ScaleToAction")
local Scene = require("../../../../src/core/arc/scene/Scene")
local Seq = require("../../../../src/core/arc/struct/Seq")
local SequenceAction = require("../../../../src/core/arc/scene/actions/SequenceAction")
local TemporalAction = require("../../../../src/core/arc/scene/actions/TemporalAction")
local Touchable = require("../../../../src/core/arc/scene/event/Touchable")

local f32 = Num.f32
local bits, float = scenes.bits, scenes.float

-- The first, by the number 0, is none.
local INTERPS = { Interp.linear, Interp.smooth, Interp.pow2In, Interp.exp5Out, Interp.bounce, Interp.swing } :: { any }
local ALIGNS = {
	Align.center,
	Align.left,
	Align.right,
	Align.top,
	Align.bottom,
	Align.topLeft,
	Align.topRight,
	Align.bottomLeft,
	Align.bottomRight,
}
local TOUCHABLES = { Touchable.enabled, Touchable.enabled, Touchable.childrenOnly, Touchable.disabled }

-- The classes with a pool, as VectorsArcScene.types lists them.
local TYPES: { any } = {}
for _, name in
	{
		"AddAction",
		"AddListenerAction",
		"AfterAction",
		"AlphaAction",
		"ColorAction",
		"DelayAction",
		"LayoutAction",
		"MoveByAction",
		"MoveToAction",
		"ParallelAction",
		"RemoveAction",
		"RemoveActorAction",
		"RemoveListenerAction",
		"RepeatAction",
		"RotateByAction",
		"RotateToAction",
		"RunnableAction",
		"ScaleByAction",
		"ScaleToAction",
		"SequenceAction",
		"SizeByAction",
		"SizeToAction",
		"TimeScaleAction",
		"TouchableAction",
		"TranslateByAction",
		"VisibleAction",
	}
do
	table.insert(TYPES, (require :: any)("../../../../src/core/arc/scene/actions/" .. name))
end

local HEARD: { any } = {}
for i = 1, 2 do
	HEARD[i] = {
		handle = function(): boolean
			return false
		end,
	}
end

-- Every action made, in the order they were finished.
local made: { any } = {}

type Build = {
	a: number,
	b: number,
	c: number,
	d: number,
	given: number,
	interp: any,
	n: number,
	target: any,
	sub: { any },
	id: number,
}

local makers: { [string]: (o: Build) -> any } = {}

-- An action with a duration and an interpolation, as many of them as are given.
local function timed(o: Build, make: (...any) -> any, ...: any): any
	local args = { ... }
	local n = select("#", ...)
	if o.given == 0 then
		return make(table.unpack(args, 1, n))
	end
	args[n + 1] = o.d
	if o.given == 1 then
		return make(table.unpack(args, 1, n + 1))
	end
	args[n + 2] = o.interp
	return make(table.unpack(args, 1, n + 2))
end

for _, name in { "moveTo", "moveBy", "translateBy", "sizeTo", "sizeBy", "scaleTo", "scaleBy" } do
	makers[name] = function(o)
		return timed(o, (Actions :: any)[name], o.a, o.b)
	end
end
function makers.moveToAligned(o)
	return timed(o, Actions.moveToAligned, o.a, o.b, ALIGNS[o.n + 1])
end
function makers.translateTo(o)
	return Actions.translateTo(o.a, o.b)
end
function makers.rotateTo(o)
	return timed(o, Actions.rotateTo, o.a)
end
function makers.rotateBy(o)
	return timed(o, Actions.rotateBy, o.a)
end
function makers.color(o)
	return timed(o, Actions.color, Color.new(o.c, f32(o.a / 200), f32(o.b / 200), f32(1 - o.c)))
end
function makers.alpha(o)
	return timed(o, Actions.alpha, o.c)
end
function makers.fadeOut(o)
	return if o.given == 0 then Actions.fadeOut(o.d) else Actions.fadeOut(o.d, o.interp)
end
function makers.fadeIn(o)
	return if o.given == 0 then Actions.fadeIn(o.d) else Actions.fadeIn(o.d, o.interp)
end
makers.show = Actions.show
makers.hide = Actions.hide
function makers.visible(o)
	return Actions.visible(o.n < 5)
end
function makers.touchable(o)
	return Actions.touchable(TOUCHABLES[o.n % 4 + 1])
end
function makers.remove(o)
	return Actions.remove(o.target)
end
function makers.delay(o)
	return Actions.delay(o.d)
end
function makers.run(o)
	return Actions.run(function()
		scenes.tell("run", o.id)
		if o.n == 0 then
			scenes.elements[1]:clearActions()
		end
		if o.n == 1 then
			scenes.elements[2]:clearActions()
		end
		if o.n == 2 then
			scenes.elements[3]:remove()
		end
	end)
end
function makers.layout(o)
	return Actions.layout(o.n < 5)
end
function makers.addListener(o)
	return Actions.addListener(HEARD[o.n % 2 + 1], o.n < 5, o.target)
end
function makers.removeListener(o)
	return Actions.removeListener(HEARD[o.n % 2 + 1], o.n < 5, o.target)
end
makers.originCenter = Actions.originCenter

-- Says how long it's told each step is, for a few steps.
local Tell: any = setmetatable({}, Action)
Tell.__index = Tell
Class.define(Tell, { name = "rodustry.VectorsArcScene$ActionScripts$Tell", super = "arc.scene.Action" })
function Tell.act(self: any, delta: number): boolean
	scenes.tell("tell", self.id, self.left, bits(delta))
	self.left -= 1
	return self.left < 0
end
function Tell.restart(self: any)
	self.left = self.steps
end
function makers.tell(o)
	local self: any = setmetatable({ id = o.id, steps = o.n, left = o.n }, Tell)
	Action.construct(self)
	return self
end
function makers.float(o)
	return if o.n < 5 then FloatAction.new() else FloatAction.new(o.a, o.b)
end
function makers.int(o)
	return if o.n < 5 then IntAction.new() else IntAction.new(Num.toInt(o.a), Num.toInt(o.b))
end
function makers.rotateShort(o)
	local action = RotateToAction.new(o.n < 7)
	action:setRotation(f32(o.a * 5))
	action:setDuration(o.d)
	return action
end
function makers.scaleToOne(o)
	local action = ScaleToAction.new()
	action:setScale(o.a)
	return action
end
function makers.scaleByOne(o)
	return ScaleByAction.new(o.a)
end
function makers.removeAction(o)
	local gone = made[Num.toInt(f32(o.c * o.id)) + 1]
	return Actions.removeAction(if o.id == 0 then nil else gone, o.target)
end
function makers.addAction(o)
	return Actions.addAction(o.sub[1], o.target)
end
function makers.delayed(o)
	return Actions.delay(o.d, o.sub[1])
end
function makers.timeScale(o)
	return Actions.timeScale(f32(o.c * 3), o.sub[1])
end
makers["repeat"] = function(o)
	return Actions.repeatInt(o.n % 4, o.sub[1])
end
function makers.forever(o)
	return Actions.forever(o.sub[1])
end
function makers.after(o)
	return Actions.after(o.sub[1])
end
function makers.sequence(o)
	-- One made alone has no pool, but Java's constructors take from one to five.
	if o.n == 8 and #o.sub > 0 and #o.sub < 6 then
		return SequenceAction.new(table.unpack(o.sub))
	end
	return Actions.sequence(table.unpack(o.sub))
end
function makers.parallel(o)
	return Actions.parallel(table.unpack(o.sub))
end

local function build(row: any): any
	local sub = {}
	for i, child in row[10] do
		sub[i] = build(child)
	end
	local action = makers[row[1]]({
		a = float(row[2]),
		b = float(row[3]),
		c = float(row[4]),
		d = float(row[5]),
		given = row[6],
		interp = INTERPS[row[7]],
		n = row[8],
		target = if row[9] < 3 then scenes.elements[row[9] + 1] else nil,
		sub = sub,
		id = #made,
	})
	table.insert(made, action)
	return action
end

local INTS = { getCount = true, getAlignment = true }

-- What a getter returns, as VectorsArcScene.value writes it.
local function value(action: any, getter: string): string
	local v = action[getter](action)
	if v == nil then
		return "null"
	elseif type(v) == "number" then
		local int = INTS[getter]
			or Obj.instanceOf(action, IntAction)
				and (getter == "getValue" or getter == "getStart" or getter == "getEnd")
		return if int then string.format("%d", v) else bits(v)
	elseif type(v) == "boolean" then
		return tostring(v)
	elseif type(v) == "table" then
		if Obj.instanceOf(v, Color) then
			return bits(v.r, v.g, v.b, v.a)
		elseif Obj.instanceOf(v, Element) then
			return "element " .. scenes.name(v)
		elseif Seq.instanceOf(v) then
			return `seq {v.size}`
		elseif Obj.instanceOf(v, Action) then
			return v:toString()
		end
		for _, touchable in TOUCHABLES do
			if v == touchable then
				return v.name
			end
		end
	end
	for i, interp in INTERPS do
		if interp == v then
			return `interp {i}`
		end
	end
	return "some"
end

local function is(e: any): string
	local c = e.color
	return `{scenes.state(e)} {bits(c.r, c.g, c.b, c.a)} {e:getListeners().size} {e:getCaptureListeners().size} {e.layoutEnabled}`
end

local function freed(): string
	local counts = {}
	for i, class in TYPES do
		counts[i] = tostring(Pools.get(class, class.new):getFree())
	end
	return table.concat(counts, " ")
end

local ops: { [string]: (e: any, n: number, delta: number, args: any) -> any } = {}

function ops.add(e, _, _, args)
	local action = build(args[1])
	e:addAction(action)
	return action:toString()
end
function ops.actions(e, _, _, args)
	local all = {}
	for i, row in args do
		all[i] = build(row)
	end
	e:actions(all)
	return nil
end
function ops.clearActions(e)
	e:clearActions()
	return nil
end
function ops.readd()
	for _, e in scenes.elements do
		if e.parent == nil then
			Core.scene:add(e)
		end
	end
	return nil
end
function ops.removeAction(e, n)
	local actions = e:getActions()
	e:removeAction(actions:get(n % actions.size))
	return nil
end
function ops.set(_, n, delta, args)
	local action, name, kind = made[args[3] + 1], args[1], args[2]
	local v: any = if kind == "float"
		then delta
		elseif kind == "int" then ALIGNS[n % 9 + 1]
		elseif kind == "boolean" then n % 2 == 0
		elseif kind == "Color" then Color.new(delta, 0.5, 1, 0.25)
		elseif kind == "Interp" then INTERPS[n % 7]
		else TOUCHABLES[n % 4 + 1]
	action[name](action, v)
	return nil
end
function ops.poke(_, n)
	local action = made[n % #made + 1]
	if n % 3 == 0 then
		action:restart()
	elseif
		Obj.instanceOf(action, TemporalAction)
		or Obj.instanceOf(action, DelayAction)
		or Obj.instanceOf(action, RepeatAction)
	then
		action:finish()
	end
	return nil
end

local function replay(script: any, number: number)
	scenes.hosted(function()
		local scene = Scene.new()
		Core.scene = scene
		scenes.elements = { scenes.Branch.new(1), scenes.Leaf.new(5), scenes.Leaf.new(6) }
		made = {}
		Pools.clear()
		local states = {}
		for _, e in scenes.elements do
			scene:add(e)
		end
		for i, e in scenes.elements do
			states[i] = is(e)
		end
		local free = freed()
		for k, step in script do
			local op, e, n, delta, args, want =
				step[1], scenes.elements[step[2] + 1], step[3], float(step[4]), step[5], step[6]
			local where = `script {number}, step {k}, {op}`
			scenes.log = {}
			if op == "set" then
				ops.set(e, n, delta, args)
			end
			if op == "getters" or op == "set" then
				local action = made[if op == "set" then args[3] + 1 else n % #made + 1]
				for _, pair in want do
					assert.equal(value(action, pair[1]), pair[2], `{where}: {action:toString()}'s {pair[1]}`)
				end
			elseif op == "act" then
				if want == "null" then
					assert.errors(function()
						scene:act(delta)
					end, "attempt to")
				else
					scene:act(delta)
				end
			else
				local got = ops[op](e, n, delta, args)
				if got ~= nil then
					assert.equal(got, want, where)
				end
			end
			assert.equal(table.concat(scenes.log, ";"), step[7], where)
			local changed = {}
			for i, element in scenes.elements do
				local now = is(element)
				if now ~= states[i] then
					states[i] = now
					table.insert(changed, `{i - 1}: {now}`)
				end
			end
			local now = freed()
			if now ~= free then
				free = now
				table.insert(changed, `free: {now}`)
			end
			assert.equal(table.concat(changed, "\n"), table.concat(step[8], "\n"), where)
		end
	end)
	Pools.clear()
end

return {
	["trees of actions do what Java's do, to the bit, and go back to their pools"] = function()
		local scripts = json.decode(fs.readFile("data/upstream/vectors/scene-actions.json"))
		assert.equal(#scripts, 90)
		for i, script in scripts do
			replay(script, i - 1)
		end
	end,

	["an action whose function raises gets its pool back, and the error goes on"] = function()
		for _, wrap in { Actions.sequence, Actions.parallel, Actions.forever } :: { (any) -> any } do
			local action = wrap(Actions.run(function()
				error("run raised", 0)
			end))
			local pool = action:getPool()
			local e = Element.new()
			e:addAction(action)
			assert.errors(function()
				e:act(1)
			end, "run raised")
			assert.truthy(pool ~= nil and action:getPool() == pool, action:toString())
			e = Element.new()
		end
		Pools.clear()
	end,

	["a transition says when it begins and ends, once each"] = function()
		local Mine: any = setmetatable({}, TemporalAction)
		Mine.__index = Mine
		local told = {}
		function Mine.begin()
			table.insert(told, "begin")
		end
		function Mine.update(_: any, percent: number)
			table.insert(told, tostring(percent))
		end
		function Mine.end_()
			table.insert(told, "end")
		end
		local action: any = setmetatable({}, Mine)
		TemporalAction.construct(action, 1, Interp.linear)
		assert.equal(action:act(0.25), false)
		action:setReverse(true)
		assert.equal(action:act(0.25), false)
		assert.equal(action:act(0.75), true)
		assert.equal(action:act(0.25), true)
		assert.equal(table.concat(told, " "), "begin 0.25 0.5 0 end")
	end,

	["Class knows the actions, drawables and layouts as Java's reflection does"] = function()
		for _, row in json.decode(fs.readFile("data/upstream/vectors/scene-classes.json")) do
			local name, kind = row[1], row[2]
			local module = (require :: any)("../../../../src/core/" .. string.gsub(name, "%.", "/"))
			local class: any = Class.ofModule(module)
			assert.truthy(class ~= nil, `{name} isn't described`)
			assert.equal(class:getName(), name)
			assert.equal(class.data.kind, kind, name)
			assert.equal(class.data.super, if type(row[3]) == "string" then row[3] else nil, name)
			assert.equal(table.concat(class.data.interfaces or {}, " "), table.concat(row[4], " "), name)
			assert.equal(class.data.make, if row[5] then "0" else nil, name)
			assert.equal(class.data.opaque, true, name)
		end
	end,

	["a subclass of an action upstream doesn't have reads as the one it extends, or by the name it's given"] = function()
		local Mine: any = setmetatable({}, TemporalAction)
		Mine.__index = Mine
		assert.equal((setmetatable({}, Mine) :: any):toString(), "Temporal")
		local Other: any = setmetatable({}, TemporalAction)
		Other.__index = Other
		Class.define(Other, { name = "test.OtherAction", super = "arc.scene.actions.TemporalAction" })
		assert.equal((setmetatable({}, Other) :: any):toString(), "Other")
	end,
}
