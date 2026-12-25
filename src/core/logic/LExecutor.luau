--!strict
--!native
-- Rodustry: derived from Mindustry core/src/mindustry/logic/LExecutor.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: an instruction whose variables are known is made ready once (LRuns).

-- Runs a logic program: the instructions, their variables, and what the instructions share (the text and graphics
-- buffers, the links, the bound units).
--
-- The translation:
-- - Every instruction class is here under upstream's name, made by new(...) with upstream's constructor arguments in
--   upstream's order, and run by run(exec). instructions, vars and links are Luau arrays, and an address, a link index
--   or a variable's id is Java's, from 0. binds is a table by unit id.
-- - optionalVar(int) is optionalVarInt. runLogicScript's three overloads are one method.
-- - An interface instanceof asks for the method the interface names (LReadable and its kin), and `instanceof Unit` for
--   resetController, which only a unit has.
-- - What message and cutscene ask of a client, they call on Vars.ui (hudfrag, announce), Vars.control.input's
--   logicCutscene and its kin, and Vars.renderer.
local Align = require("../arc/util/Align")
local BuildVisibility = require("../world/meta/BuildVisibility")
local Call = require("../gen/Call")
local CutsceneAction = require("./CutsceneAction")
local EntityProcess = require("../entities/EntityProcess")
local Idle = require("../entities/Idle")
local Fonts = require("../ui/Fonts")
local Geometry = require("../arc/math/geom/Geometry")
local LLocate = require("./LLocate")
local LMarkerControl = require("./LMarkerControl")
local LUnitControl = require("./LUnitControl")
local Point2 = require("../arc/math/geom/Point2")
local Color = require("../arc/graphics/Color")
local Content = require("../ctype/Content")
local Core = require("../arc/Core")
local DisplayCmd = require("./DisplayCmd")
local EventType = require("../game/EventType")
local Events = require("../arc/Events")
local FetchType = require("./FetchType")
local Icon = require("../gen/Icon") :: any
local IntFloatMap = require("../arc/struct/IntFloatMap")
local IntSet = require("../arc/struct/IntSet")
local Interval = require("../arc/util/Interval")
local JavaString = require("../java/JavaString")
local LAccess = require("./LAccess")
local LDrawable = require("./LDrawable")
local LPrintable = require("./LPrintable")
local LReadable = require("./LReadable")
local LVar = require("./LVar")
local LWritable = require("./LWritable")
local LogicDisplay = require("../world/blocks/logic/LogicDisplay")
local LogicOp = require("./LogicOp")
local LRuns = require("./LRuns")
local LogicRule = require("./LogicRule")
local Long = require("../java/Long")
local LongSeq = require("../arc/struct/LongSeq")
local MappableContent = require("../ctype/MappableContent")
local Mathf = require("../arc/math/Mathf")
local MessageType = require("./MessageType")
local Num = require("../java/Num")
local Obj = require("../java/Obj")
local ObjectIntMap = require("../arc/struct/ObjectIntMap")
local QueryShape = require("./QueryShape")
local QueryType = require("./QueryType")
local RadarTarget = require("./RadarTarget")
local Ranged = require("./Ranged")
local Senseable = require("./Senseable")
local Seq = require("../arc/struct/Seq")
local Settable = require("./Settable")
local SoundControl = require("../audio/SoundControl")
local Sounds = require("../gen/Sounds")
local StringBuilder = require("../java/StringBuilder")
local Structs = require("../arc/util/Structs")
local Team = require("../game/Team")
local TileLayer = require("./TileLayer")
local Time = require("../arc/util/Time")
local UI = require("../core/UI")
local UnlockableContent = require("../ctype/UnlockableContent")
local Tmp = require("../arc/util/Tmp")
local Vars = require("../Vars")
local WeatherStateComp = require("../entities/comp/WeatherStateComp")
local World = require("../core/World")

-- Num.f32, inlined here.
local function f32(x: number): number
	return vector.create(x, 0).x
end

-- What every instruction does with its variables, inlined here: LVar.num, LVar.numi and LVar.setnum.
local function getNum(v: LVar.LVar): number
	if v.isobj then
		return if v.objval ~= nil then 1 else 0
	end
	local value = v.numval
	-- NaN - NaN and inf - inf are NaN.
	return if value - value == 0 then value else 0
end

local function getInt(v: LVar.LVar): number
	local value = getNum(v)
	if value > -2147483648 and value < 2147483647 then
		return (if value < 0 then math.ceil(value) else math.floor(value)) + 0
	end
	return Num.toInt(value)
end

local function putNum(v: LVar.LVar, value: number)
	if v.constant then
		return
	end
	local valid = value - value == 0
	if valid then
		v.numval = value
	end
	v.objval = nil
	v.isobj = not valid
end

-- Vars.buildingRange and Vars.logicItemTransferRange
local buildingRange = 220
local logicItemTransferRange = 45

local LExecutor = {}
LExecutor.__index = LExecutor

type Fields = {
	instructions: { any },
	-- Non-constant variables used for network sync
	vars: { LVar.LVar },
	counter: LVar.LVar,
	unit: LVar.LVar,
	thisv: LVar.LVar,
	ipt: LVar.LVar?,
	queryResult: LVar.LVar?,
	binds: { number }?,
	yield: boolean,
	stop: boolean,
	graphicsBuffer: LongSeq.LongSeq,
	textBuffer: StringBuilder.StringBuilder,
	links: { any },
	build: any?,
	linkIds: IntSet.IntSet,
	team: Team.Team,
	privileged: boolean,
	--maps variable name to index in vars; lazily initialized
	nameMap: ObjectIntMap.ObjectIntMap?,
	-- What each instruction does, made ready once (LRuns.luau), and the instructions that it is of.
	runs: { (any, any) -> () },
	runsOf: { any }?,
}

export type LExecutor = typeof(setmetatable({} :: Fields, LExecutor))

LExecutor.maxInstructions = 1000

local maxGraphicsBuffer = 256
local maxTextBuffer = 400
LExecutor.maxGraphicsBuffer = maxGraphicsBuffer
LExecutor.maxDisplayBuffer = 1024
LExecutor.maxTextBuffer = maxTextBuffer

--yes, this is a minor memory leak, but it's probably not significant enough to matter
local unitTimeouts = IntFloatMap.new()

Events.onStatic(EventType.ResetEvent, function(_e: any)
	unitTimeouts:clear()
end)

-- Java's `x instanceof Unit`.
local function isUnit(x: any): boolean
	return type(x) == "table" and type(x.resetController) == "function"
end

-- A content class, required on first use, since the content classes load through Vars.
local classes: { [string]: any } = {}
local function class(path: string): any
	local found = classes[path]
	if found == nil then
		found = (require :: any)(path)
		classes[path] = found
	end
	return found
end

local function isBlock(x: any): boolean
	return Obj.instanceOf(x, class("../world/Block"))
end

local function isUnitType(x: any): boolean
	return Obj.instanceOf(x, class("../type/UnitType"))
end

-- Java's `x instanceof LAccess`.
local function isLAccess(x: any): boolean
	return type(x) == "table" and type(x.ordinal) == "number" and LAccess.all[x.ordinal + 1] == x
end

local function isItem(x: any): boolean
	return Obj.instanceOf(x, class("../type/Item"))
end

-- Java's `x instanceof Entityc`: a building, or an entity of one of upstream's generated classes.
local function isEntity(x: any): boolean
	return type(x) == "table" and type(x.components) == "table"
end

-- Java's `unit instanceof Payloadc`.
local function carriesPayloads(unit: any): boolean
	return EntityProcess.is(unit, "PayloadComp")
end

local function LogicAI(): any
	return class("../ai/types/LogicAI")
end

local function Units(): any
	return class("../entities/Units")
end

local function air(): any
	return class("../content/Blocks").air
end

function LExecutor.new(): LExecutor
	return setmetatable(
		{
			instructions = {},
			vars = {},
			-- Null until load() upstream.
			counter = nil :: any,
			unit = nil :: any,
			thisv = nil :: any,
			ipt = nil,
			queryResult = nil,
			binds = nil,
			yield = false,
			stop = false,
			graphicsBuffer = LongSeq.new(),
			textBuffer = StringBuilder.new(),
			links = {},
			build = nil,
			linkIds = IntSet.new(),
			team = Team.derelict,
			privileged = false,
			nameMap = nil,
			runs = {},
			runsOf = nil,
		} :: Fields,
		LExecutor
	)
end

function LExecutor.runLogicScript(code: string?, maxInstructions: number?, loop: boolean?)
	if code == nil or code == "" then
		return
	end
	local limit = maxInstructions or 100000

	local executor = LExecutor.new()
	executor.privileged = true

	--assembler has no variables, all the standard ones are null
	local ok = pcall(function()
		executor:load(class("./LAssembler").assemble(code, true))
	end)
	if not ok then
		return
	end

	--executions are limited to prevent a game freeze
	for _ = 1, limit - 1 do
		if
			not loop and executor.counter.numval >= #executor.instructions
			or executor.counter.numval < 0
			or executor.yield
		then
			break
		end
		executor:runOnce()
	end
end

function LExecutor.timeoutDone(_self: LExecutor, unit: any, delayTicks: number): boolean
	return Time.time >= f32(unitTimeouts:get(unit.id) + delayTicks)
end

function LExecutor.updateTimeout(_self: LExecutor, unit: any)
	unitTimeouts:put(unit.id, Time.time)
end

function LExecutor.initialized(self: LExecutor): boolean
	return #self.instructions > 0
end

-- Runs a single instruction.
function LExecutor.runOnce(self: LExecutor)
	local counter, instructions = self.counter, self.instructions
	--reset to start
	local at, count = counter.numval, #instructions
	if at >= count or at < 0 then
		at = 0
		counter.numval = 0
	end

	if at < count then
		counter.isobj = false
		counter.numval = at + 1
		-- Java's (int) of a number from 0 up.
		instructions[math.floor(at) + 1]:run(self)
	end
end

-- Runs one instruction after the other, as runOnce does, for as long as `accumulator` has one left or until one yields. What is left of it
-- then, of which each instruction that didn't yield takes 1: that is exact for any float from 1 up.
function LExecutor.runWhile(self: LExecutor, accumulator: number): number
	local instructions, runs = self.instructions, self.runs
	local count = #instructions
	if self.runsOf ~= instructions then
		runs = table.create(count)
		for i, one in instructions do
			runs[i] = one.ready ~= nil and one:ready() or one.run
		end
		self.runs, self.runsOf = runs, instructions
	end
	local counter = self.counter
	while accumulator >= 1 do
		local at = counter.numval
		if at >= count or at < 0 then
			at = 0
		end
		counter.isobj = false
		counter.numval = at + 1
		local place = at + 1
		local run = runs[place]
		if run == nil then
			-- a jump to between two
			place = math.floor(place)
			run = runs[place]
		end
		run(instructions[place], self)
		if self.yield then
			self.yield = false
			break
		end
		accumulator -= 1
	end
	return accumulator
end

-- Loads with a specified assembler. Resets all variables.
function LExecutor.load(self: LExecutor, builder: any)
	self.stop = false
	self.textBuffer:setLength(0)
	self.graphicsBuffer:clear()
	self.nameMap = nil
	--retain constants that are links, which, by convention, don't start with @ (builtin) or _ (numeric constant)
	local vars: { LVar.LVar } = {}
	for _, entry in builder.vars do
		local var: LVar.LVar = entry.value
		local first = string.sub(var.name, 1, 1)
		if not var.constant or first ~= "_" and first ~= "@" then
			table.insert(vars, var)
			var.id = #vars - 1
		end
	end
	self.vars = vars

	self.instructions = builder.instructions
	self.counter = builder:getVar("@counter")
	self.unit = builder:getVar("@unit")
	self.thisv = builder:getVar("@this")
	self.ipt = builder:putConst("@ipt", if self.build ~= nil then self.build.ipt else 0)
	if builder.privileged then
		self.queryResult = builder:putConst("@queries", nil)
	end
end

function LExecutor.optionalVar(self: LExecutor, name: string): LVar.LVar?
	local nameMap = self.nameMap
	if nameMap == nil then
		nameMap = ObjectIntMap.new()
		self.nameMap = nameMap
		for i, var in self.vars do
			(nameMap :: ObjectIntMap.ObjectIntMap):put(var.name, i - 1)
		end
	end
	return self:optionalVarInt((nameMap :: ObjectIntMap.ObjectIntMap):get(name, -1))
end

-- A Var from this processor. May be nil if out of bounds.
function LExecutor.optionalVarInt(self: LExecutor, index: number): LVar.LVar?
	return self.vars[index + 1]
end

-- An instruction class with these fields, the arguments of new(...) in order.
local function instruction(simpleName: string, fields: { string }): any
	local cls: any = { simpleName = simpleName }
	cls.__index = cls
	function cls.new(...: any): any
		local self: any = setmetatable({}, cls)
		for i, field in fields do
			self[field] = (select(i, ...))
		end
		return self
	end
	return cls
end

-- Binds the processor to a unit based on some filters.
local UnitBindI = instruction("UnitBindI", { "type" })

function UnitBindI.run(self: any, exec: LExecutor)
	if not exec.privileged and not Vars.state.rules.logicUnitControl then
		return
	end

	local count = Vars.content:units().size
	local binds = exec.binds
	if binds == nil or #binds ~= count then
		binds = table.create(count, 0)
		exec.binds = binds
	end
	local bound = binds :: { number }

	local obj = self.type:obj()
	--binding to `null` was previously possible, but was too powerful and exploitable
	if isUnitType(obj) and obj.logicControllable then
		local seq = exec.team:data():unitCache(obj)

		if seq ~= nil and seq.size > 0 then
			local id = obj.id + 1
			bound[id] %= seq.size
			--bind to the next unit
			exec.unit:setconst(seq:get(bound[id]))
			bound[id] += 1
		else
			--no units of this type found
			exec.unit:setconst(nil)
		end
	elseif isUnit(obj) and (obj.team == exec.team or exec.privileged) and obj.type.logicControllable then
		--bind to specific unit object
		exec.unit:setconst(obj)
	else
		exec.unit:setconst(nil)
	end
end

-- Checks is a unit is valid for logic AI control, and returns the controller. UnitControlI's.
local function checkLogicAI(exec: LExecutor, unit: any, control: boolean): any?
	if
		isUnit(unit)
		and unit:isValid()
		and exec.unit:obj() == unit
		and (unit.team == exec.team or exec.privileged)
		and unit.controller:isLogicControllable()
	then
		if LogicAI().instanceOf(unit.controller) then
			local la = unit.controller
			la.controller = exec.thisv:building()
			return la
		elseif control then
			local la = LogicAI().new()
			la.controller = exec.thisv:building()

			unit:setController(la)
			--clear old state
			unit.mineTile = nil
			unit:clearBuilding()

			return la
		end
	end
	return nil
end

-- What ulocate found last, which it answers with until its unit's timer lets it look again.
local function newCache(): any
	return { x = 0, y = 0, found = false, build = nil }
end

-- Uses a unit to find something that may not be in its range.
local UnitLocateI =
	instruction("UnitLocateI", { "locate", "flag", "enemy", "ore", "outX", "outY", "outFound", "outBuild" })

function UnitLocateI.run(self: any, exec: LExecutor)
	if not exec.privileged and not Vars.state.rules.logicUnitControl then
		return
	end

	local unit = exec.unit:obj()
	local ai = checkLogicAI(exec, unit, true)

	if ai == nil then
		self.outFound:setbool(false)
		return
	end
	ai.controlTimer = LogicAI().logicControlTimeout

	local outX, outY, outFound, outBuild = self.outX, self.outY, self.outFound, self.outBuild
	local cache = ai.execCache:getProv(self, newCache)

	if ai:checkTargetTimer(self) then
		local locate = self.locate
		local res: any = nil
		local build = false

		if locate == LLocate.ore then
			local item = self.ore:obj()
			if isItem(item) then
				res = Vars.indexer:findClosestOre(unit, item)
			end
		elseif locate == LLocate.building then
			local list = if self.enemy:bool()
				then Vars.indexer:getEnemy(unit.team, self.flag)
				else Vars.indexer:getFlagged(unit.team, self.flag)
			local b = Geometry.findClosest(unit.x, unit.y, list)
			res = if b == nil then nil else b.tile
			build = true
		elseif locate == LLocate.spawn then
			res = Geometry.findClosest(unit.x, unit.y, Vars.spawner:getSpawns())
		elseif locate == LLocate.damaged then
			local b = Units().findDamagedTile(unit.team, unit.x, unit.y)
			res = if b == nil then nil else b.tile
			build = true
		end

		if res ~= nil and (not build or res.build ~= nil) then
			cache.found = true
			--set result if found
			cache.x = World.conv(if build then res.build.x else res:worldx())
			outX:setnum(cache.x)
			cache.y = World.conv(if build then res.build.y else res:worldy())
			outY:setnum(cache.y)
			outFound:setnum(1)
		else
			cache.found = false
			outFound:setnum(0)
		end

		if
			res ~= nil
			and res.build ~= nil
			and (
				unit:within(res.build.x, res.build.y, Num.max(unit:range(), buildingRange))
				or res.build.team == exec.team
			)
		then
			cache.build = res.build
			outBuild:setobj(res.build)
		else
			outBuild:setobj(nil)
		end
	else
		outBuild:setobj(cache.build)
		outFound:setbool(cache.found)
		outX:setnum(cache.x)
		outY:setnum(cache.y)
	end
end

-- Controls the unit based on some parameters.
local UnitControlI = instruction("UnitControlI", { "type", "p1", "p2", "p3", "p4", "p5" })

UnitControlI.checkLogicAI = checkLogicAI

type Control = (exec: LExecutor, unit: any, ai: any, self: any, x: number, y: number, d: number) -> ()

local function stopUnit(unit: any)
	unit.mineTile = nil
	unit:clearBuilding()
end

-- Resets the state of the last request when necessary.
local function resetPlan(ai: any)
	ai.plan.progress = 0
	ai.plan.initialized = false
	ai.plan.stuck = false
end

-- within its reach of a building, for its items
local function reaches(unit: any, build: any): boolean
	return unit:within(build, f32(logicItemTransferRange + f32(build.block.size * 8 / 2)))
end

local function moveControl(_exec: LExecutor, unit: any, ai: any, self: any, x1: number, y1: number, d1: number)
	ai.control = self.type
	ai.moveX = x1
	ai.moveY = y1
	if self.type == LUnitControl.approach then
		ai.moveRad = d1
	end

	--stop mining/building
	if self.type == LUnitControl.stop then
		stopUnit(unit)
	end
end

local function setControl(_exec: LExecutor, _unit: any, ai: any, self: any)
	ai.control = self.type
end

-- Upstream's switch on the control. The ai is nil only for unbind and within.
local controls: { [any]: Control } = {
	[LUnitControl.idle] = setControl,
	[LUnitControl.autoPathfind] = setControl,
	[LUnitControl.move] = moveControl,
	[LUnitControl.stop] = moveControl,
	[LUnitControl.approach] = moveControl,
	[LUnitControl.pathfind] = moveControl,
	[LUnitControl.unbind] = function(_exec, unit)
		if LogicAI().instanceOf(unit.controller) then
			unit:resetController()
		end
	end,
	[LUnitControl.within] = function(_exec, unit, _ai, self, x1, y1, d1)
		self.p4:setnum(if unit:within(x1, y1, d1) then 1 else 0)
	end,
	[LUnitControl.target] = function(_exec, _unit, ai, self, x1, y1)
		ai.posTarget:set(x1, y1)
		ai.aimControl = self.type
		ai.mainTarget = nil
		ai.shoot = self.p3:bool()
	end,
	[LUnitControl.targetp] = function(_exec, _unit, ai, self)
		local t = self.p1:obj()
		ai.aimControl = self.type
		ai.mainTarget = if EntityProcess.is(t, "TeamComp") then t else nil
		ai.shoot = self.p2:bool()
	end,
	[LUnitControl.boost] = function(_exec, _unit, ai, self)
		ai.boost = self.p1:bool()
	end,
	[LUnitControl.flag] = function(_exec, unit, _ai, self)
		unit.flag = self.p1:num()
	end,
	[LUnitControl.mine] = function(_exec, unit, _ai, _self, x1, y1)
		local tile = Vars.world:tileWorld(x1, y1)
		if unit:canMine() then
			unit.mineTile = if unit:validMine(tile) then tile else nil
		end
	end,
	[LUnitControl.payDrop] = function(exec, unit)
		if not exec:timeoutDone(unit, LogicAI().transferDelay) then
			return
		end

		if carriesPayloads(unit) and unit:hasPayload() then
			Call.payloadDropped(unit, unit.x, unit.y)
			exec:updateTimeout(unit)
		end
	end,
	[LUnitControl.payTake] = function(exec, unit, _ai, self)
		if not exec:timeoutDone(unit, LogicAI().transferDelay) then
			return
		end

		if carriesPayloads(unit) then
			--units
			if self.p1:bool() then
				local result = Units().closest(unit.team, unit.x, unit.y, f32(unit.type.hitSize * 2), function(u: any)
					return u ~= unit
						and u:isAI()
						and u:isGrounded()
						and unit:canPickup(u)
						and u:within(unit, f32(u.hitSize + f32(unit.hitSize * f32(1.2))))
				end)

				if result ~= nil then
					Call.pickedUnitPayload(unit, result)
				end
			else --buildings
				local build = Vars.world:buildWorld(unit.x, unit.y)

				if build ~= nil and build.team == unit.team then
					local current = build:getPayload()
					if current ~= nil and unit:canPickupPayload(current) then
						Call.pickedBuildPayload(unit, build, false)
					--pick up whole building directly
					elseif
						build.block.buildVisibility ~= BuildVisibility.hidden
						and build:canPickup()
						and unit:canPickup(build)
					then
						Call.pickedBuildPayload(unit, build, true)
					end
				end
			end
			exec:updateTimeout(unit)
		end
	end,
	[LUnitControl.payEnter] = function(_exec, unit)
		local build = Vars.world:buildWorld(unit.x, unit.y)
		if build ~= nil and unit.team == build.team and build:canControlSelect(unit) then
			Call.unitBuildingControlSelect(unit, build)
		end
	end,
	[LUnitControl.build] = function(exec, unit, ai, self, x1, y1)
		local block = self.p3:obj()
		if
			(Vars.state.rules.logicUnitBuild or exec.privileged)
			and unit:canBuild()
			and isBlock(block)
			and block:canBeBuilt()
			and (block:unlockedNow() or unit.team:isAI())
		then
			local x = World.toTile(f32(x1 - f32(block.offset / 8)))
			local y = World.toTile(f32(y1 - f32(block.offset / 8)))
			local rot = Mathf.mod(self.p4:numi(), 4)

			local plan = ai.plan
			if plan.x ~= x or plan.y ~= y or plan.block ~= block or unit.plans:isEmpty() then
				resetPlan(ai)
			end

			local conf = self.p5:obj()
			plan:set(x, y, rot, block)
			plan.config = if Obj.instanceOf(conf, Content) or LVar.isBuilding(conf) then conf else nil

			unit:clearBuilding()
			local tile = plan:tile()
			if tile ~= nil and tile.build ~= nil then
				Idle.settled(tile.build)
			end

			if tile ~= nil and not (tile:block() == block and tile.build ~= nil and tile.build.rotation == rot) then
				unit.updateBuilding = true
				unit:addBuild(plan)
			end
		end
	end,
	[LUnitControl.deconstruct] = function(exec, unit, ai, _self, x1, y1)
		if (Vars.state.rules.logicUnitDeconstruct or exec.privileged) and unit:canBuild() then
			local plan = ai.plan
			if
				plan.x ~= World.toTile(x1)
				or plan.y ~= World.toTile(y1)
				or not plan.breaking
				or unit.plans:isEmpty()
			then
				resetPlan(ai)
			end

			plan.x = World.toTile(x1)
			plan.y = World.toTile(y1)
			plan.breaking = true

			unit:clearBuilding()
			local tile = plan:tile()

			if tile ~= nil and class("../world/Build").validBreak(unit.team, plan.x, plan.y) then
				unit.updateBuilding = true
				unit:addBuild(plan)
			end
		end
	end,
	[LUnitControl.getBlock] = function(_exec, unit, _ai, self, x1, y1)
		local range = Num.max(unit:range(), unit.type.buildRange)
		local tile = if unit:within(x1, y1, range) then Vars.world:tileWorld(x1, y1) else nil
		if tile == nil then
			self.p3:setobj(nil)
			self.p4:setobj(nil)
			self.p5:setobj(nil)
		else
			self.p3:setobj(tile:block())
			self.p4:setobj(tile.build)
			--Allows reading of ore tiles if they are present (overlay is not air) otherwise returns the floor
			self.p5:setobj(if tile:overlay() == air() then tile:floor() else tile:overlay())
		end
	end,
	[LUnitControl.itemDrop] = function(exec, unit, _ai, self)
		local dropsAll = self.p1:obj() == air()
		if not dropsAll and not exec:timeoutDone(unit, LogicAI().transferDelay) then
			return
		end

		--clear item when dropping to @air
		if dropsAll then
			if not Vars.net:client() then
				unit:clearItem()
			end
		else
			local build = self.p1:building()
			local dropped = math.min(unit.stack.amount, self.p2:numi())
			if
				build ~= nil
				and build.team == unit.team
				and build:isValid()
				and build:allowDeposit()
				and dropped > 0
				and reaches(unit, build)
			then
				local accepted = build:acceptStack(unit:item(), dropped, unit)
				if accepted > 0 then
					Call.transferItemTo(unit, unit:item(), accepted, unit.x, unit.y, build)
					exec:updateTimeout(unit)
				end
			end
		end
	end,
	[LUnitControl.itemTake] = function(exec, unit, _ai, self)
		if not exec:timeoutDone(unit, LogicAI().transferDelay) then
			return
		end

		local build, item = self.p1:building(), self.p2:obj()
		local amount = self.p3:numi()

		if
			build ~= nil
			and build.team == unit.team
			and build:isValid()
			and build.items ~= nil
			and isItem(item)
			and reaches(unit, build)
		then
			local taken = math.min(build.items:get(item), amount, unit:maxAccepted(item))

			if taken > 0 then
				Call.takeItems(build, item, taken, unit)
				exec:updateTimeout(unit)
			end
		end
	end,
}

function UnitControlI.run(self: any, exec: LExecutor)
	if not exec.privileged and not Vars.state.rules.logicUnitControl then
		return
	end

	local unit = exec.unit:obj()
	local type = self.type
	local control = type ~= LUnitControl.unbind and type ~= LUnitControl.within
	local ai = checkLogicAI(exec, unit, control)

	--only control standard AI units
	if isUnit(unit) and (ai ~= nil or not control) then
		if ai ~= nil then
			ai.controlTimer = LogicAI().logicControlTimeout
		end
		controls[type](exec, unit, ai, self, self.p1:numfWorld(), self.p2:numfWorld(), self.p3:numfWorld())
	end
end

-- Controls a building's state.
local ControlI = instruction("ControlI", { "type", "target", "p1", "p2", "p3", "p4" })

function ControlI.run(self: any, exec: LExecutor)
	local b = self.target:obj()
	if LVar.isBuilding(b) and (exec.privileged or (exec.build ~= nil and exec.build:validLink(b))) then
		local type, p1 = self.type, self.p1
		if type == LAccess.enabled then
			if p1:bool() then
				b:noSleep()
			else
				b.lastDisabler = exec.build
			end
		end

		if type.isObj and p1.isobj then
			b:controlObject(type, p1:obj(), self.p2:num(), self.p3:num(), self.p4:num())
		else
			b:control(type, p1:num(), self.p2:num(), self.p3:num(), self.p4:num())
		end
	end
end

local GetLinkI = instruction("GetLinkI", { "output", "index" })

function GetLinkI.run(self: any, exec: LExecutor)
	-- An index off either end is nil here, as upstream's bounds check makes it.
	-- A link whose building is gone is false there, for upstream's null.
	self.output:setobj(exec.links[getInt(self.index) + 1] or nil)
end

local ReadI = instruction("ReadI", { "target", "position", "output" })

local scratch = buffer.create(256)

function ReadI.run(self: any, exec: LExecutor)
	local target, output = self.target:obj(), self.output
	if LReadable.instanceOf(target) then
		if not target:readable(exec) then
			output:setobj(nil)
			return
		end
		target:readLVar(self.position, output)
	else
		local address = self.position:numi()
		if type(target) == "string" then
			local chars, length = JavaString.toChars(target, scratch)
			scratch = chars
			output:setnum(if address < 0 or address >= length then 0 / 0 else buffer.readu16(chars, 2 * address))
		elseif Seq.instanceOf(target) then
			output:setobj(if address < 0 or address >= target.size then nil else target:get(address))
		else
			output:setobj(nil)
		end
	end
end

local WriteI = instruction("WriteI", { "target", "position", "value" })

function WriteI.run(self: any, exec: LExecutor)
	local target = self.target:obj()
	if LWritable.instanceOf(target) then
		if not target:writable(exec) then
			return
		end
		target:writeLVar(self.position, self.value)
	end
end

local SenseI = instruction("SenseI", { "from", "to", "type" })
SenseI.ready = LRuns.sense

function SenseI.run(self: any, exec: LExecutor)
	local target, sense, to = self.from:obj(), self.type:obj(), self.to

	if target == nil and sense == LAccess.dead then
		to:setnum(1)
		return
	end

	--note that remote units/buildings can be sensed as well
	if Senseable.instanceOf(target) then
		if Obj.instanceOf(sense, Content) then
			to:setnum(target:senseContent(sense))
			return
		elseif isLAccess(sense) and (exec.privileged or not sense.privileged) then
			local objOut = target:senseObject(sense)

			if objOut == Senseable.noSensed then
				--numeric output
				to:setnum(target:sense(sense))
			else
				--object output
				to:setobj(objOut)
			end
			return
		end
	elseif sense == LAccess.size or sense == LAccess.bufferSize then
		if type(target) == "string" then
			to:setnum(JavaString.length(target))
			return
		elseif Seq.instanceOf(target) then
			to:setnum(target.size)
			return
		end
	end

	--unrecognized or unhandled property
	to:setobj(nil)
end

local RadarI = instruction("RadarI", { "target1", "target2", "target3", "sort", "radar", "sortOrder", "output" })

--radar instructions are special in that they cache their output and only change it at fixed intervals.
--this prevents lag from spam of radar instructions
local newRadar = RadarI.new
function RadarI.new(...: any): any
	local self = newRadar(...)
	self.lastTarget = nil
	self.lastSourceBuild = nil
	self.timer = Interval.new()
	return self
end

local bestValue = 0
local best: any = nil

function RadarI.run(self: any, exec: LExecutor)
	local base, output = self.radar:obj(), self.output

	local sortDir = if self.sortOrder:bool() then 1 else -1
	local ai: any = nil

	--must be a building or a controllable unit
	local ranged = Ranged.instanceOf(base) and (exec.privileged or base.team == exec.team)
	local isBuild = ranged and LVar.isBuilding(base)
	if ranged and not (isBuild and (not base.block.privileged or exec.privileged)) then
		ai = checkLogicAI(exec, base, true)
		ranged = ai ~= nil
	end
	if not ranged then
		output:setobj(nil)
		return
	end

	local range = base:range()
	local targeted

	--timers update on a fixed 30 tick interval
	--units update on a special timer per controller instance
	if
		(isBuild and (self.timer:get(30) or self.lastSourceBuild ~= base))
		or (ai ~= nil and ai:checkTargetTimer(self))
	then
		--if any of the targets involve enemies
		local enemy, ally = RadarTarget.enemy, RadarTarget.ally
		local enemies = self.target1 == enemy or self.target2 == enemy or self.target3 == enemy
		local allies = self.target1 == ally or self.target2 == ally or self.target3 == ally

		best = nil
		bestValue = 0

		if enemies then
			for _, data in Vars.state.teams.present do
				if data.team ~= base.team then
					self:find(base, range, sortDir, data.team)
				end
			end
		elseif not allies then
			for _, data in Vars.state.teams.present do
				self:find(base, range, sortDir, data.team)
			end
		else
			self:find(base, range, sortDir, base.team)
		end

		if ai ~= nil then
			ai.execCache:put(self, best)
		end

		self.lastSourceBuild = base
		targeted = best
		self.lastTarget = targeted
	elseif ai ~= nil then
		targeted = ai.execCache:get(self)
	else
		targeted = self.lastTarget
	end

	output:setobj(targeted)
end

function RadarI.find(self: any, b: any, range: number, sortDir: number, team: any)
	local first, second, third, sort = self.target1.func, self.target2.func, self.target3.func, self.sort.func
	Units().nearby(team, b.x, b.y, range, function(u: any)
		if not u:within(b, range) or not u:targetable(team) or b == u then
			return
		end

		if not (first(b.team, u) and second(b.team, u) and third(b.team, u)) then
			return
		end

		local val = sort(b, u) * sortDir
		if val > bestValue or best == nil then
			bestValue = val
			best = u
		end
	end)
end

local SetI = instruction("SetI", { "from", "to" })
SetI.ready = LRuns.set

function SetI.run(self: any, _exec: LExecutor)
	if not self.to.constant then
		self.to:set(self.from)
	end
end

local OpI = instruction("OpI", { "op", "a", "b", "dest" })
OpI.ready = LRuns.op

function OpI.run(self: any, _exec: LExecutor)
	local op, a, b, dest = self.op, self.a, self.b, self.dest
	if op == LogicOp.strictEqual then
		local equal = a.isobj == b.isobj
			and (a.isobj and Structs.eq(a.objval, b.objval) or not a.isobj and a.numval == b.numval)
		putNum(dest, if equal then 1 else 0)
	elseif op.unary then
		putNum(dest, op.function1(getNum(a)))
	elseif op.objFunction2 ~= nil and a.isobj and b.isobj then
		--use object function if both are objects
		putNum(dest, op.objFunction2(a.objval, b.objval))
	else
		--otherwise use the numeric function
		putNum(dest, op.function2(getNum(a), getNum(b)))
	end
end

local SelectI = instruction("SelectI", { "op", "result", "comp0", "comp1", "a", "b" })

function SelectI.run(self: any, _exec: LExecutor)
	if self.result.constant then
		return
	end
	self.result:set(if self.op:test(self.comp0, self.comp1) then self.a else self.b)
end

local EndI = instruction("EndI", {})

function EndI.run(_self: any, exec: LExecutor)
	exec.counter.numval = #exec.instructions
end

local NoopI = instruction("NoopI", {})

function NoopI.run(_self: any, _exec: LExecutor) end

local DrawI = instruction("DrawI", { "type", "x", "y", "p1", "p2", "p3", "p4" })

local function pack(value: number): number
	return bit32.band(value, 0b0111111111)
end

local function packSign(value: number): number
	return bit32.bor(bit32.band(math.abs(value), 0b0111111111), if value < 0 then 0b1000000000 else 0)
end

function DrawI.run(self: any, exec: LExecutor)
	--graphics on headless servers are useless.
	if Vars.headless or exec.graphicsBuffer.size >= maxGraphicsBuffer then
		return
	end

	local type = self.type
	--explicitly unpack colorPack, it's pre-processed here
	if type == LogicDisplay.commandColorPack then
		buffer.writef64(scratch, 0, self.x:num())
		local value = buffer.readu32(scratch, 0)
		local r = bit32.extract(value, 24, 8)
		local g = bit32.extract(value, 16, 8)
		local b = bit32.extract(value, 8, 8)
		local a = bit32.extract(value, 0, 8)

		exec.graphicsBuffer:add(DisplayCmd.get(LogicDisplay.commandColor, pack(r), pack(g), pack(b), pack(a), 0, 0))
	elseif type == LogicDisplay.commandPrint then
		local str = exec.textBuffer
		if UI.printed ~= nil then
			local text = UI.shown(str:toString())
			str = StringBuilder.new()
			str:append(text)
		end
		local length = str:length()

		if length > 0 then
			local data = Fonts.logic:getData()
			local advance, lineHeight = Num.toInt(data.spaceXadvance), Num.toInt(data.lineHeight)

			local align = self.p1:numi()

			local maxWidth, lines, lineWidth = 0, 1, 0
			for i = 0, length - 1 do
				if str:charAt(i) == 10 then
					maxWidth = math.max(maxWidth, lineWidth)
					lineWidth = 0
					lines += 1
				else
					lineWidth += 1
				end
			end
			maxWidth = math.max(maxWidth, lineWidth)

			local width = maxWidth * advance
			local height = lines * lineHeight
			local ha = ((if Align.isLeft(align) then -1 else 0) + 1 + (if Align.isRight(align) then 1 else 0)) / 2
			local va = ((if Align.isBottom(align) then -1 else 0) + 1 + (if Align.isTop(align) then 1 else 0)) / 2

			local xOffset = -Num.toInt(width * ha)
			local yOffset = -Num.toInt(height * va) + (lines - 1) * lineHeight

			local curX, curY = self.x:numi(), self.y:numi()
			for i = 0, length - 1 do
				local char = str:charAt(i)
				if char == 10 then
					--move Y down when newline is encountered
					curY = Num.int32(curY - lineHeight)
					curX = self.x:numi() --reset
					continue
				end
				if Fonts.logic:getData():hasGlyph(char) then
					exec.graphicsBuffer:add(
						DisplayCmd.get(
							LogicDisplay.commandPrint,
							packSign(Num.int32(curX + xOffset)),
							packSign(Num.int32(curY + yOffset)),
							char,
							0,
							0,
							0
						)
					)
				end
				curX = Num.int32(curX + advance)

				if exec.graphicsBuffer.size >= maxGraphicsBuffer then
					break
				end
			end
		end
		exec.textBuffer:setLength(0)
	else
		local num1, num4 = packSign(getInt(self.p1)), packSign(getInt(self.p4))
		local xval, yval = packSign(getInt(self.x)), packSign(getInt(self.y))

		if type == LogicDisplay.commandImage then
			local packed = -1
			local obj = self.p1:obj()
			if Obj.instanceOf(obj, UnlockableContent) then
				packed = bit32.bor(bit32.lshift(obj.id, 5), bit32.band(obj:getContentType().ordinal, 31))
			elseif LVar.isBuilding(obj) and obj.rootDisplay ~= nil then -- a LogicDisplayBuild
				packed = bit32.bor(bit32.lshift(obj.rootDisplay.index, 5), LogicDisplay.displayDrawType)
			end
			num1 = bit32.band(packed, 0x3FF)
			num4 = bit32.arshift(packed, 10)
		elseif type == LogicDisplay.commandScale then
			xval = packSign(Num.toInt(f32(self.x:numf() / LogicDisplay.scaleStep)))
			yval = packSign(Num.toInt(f32(self.y:numf() / LogicDisplay.scaleStep)))
		end

		--add graphics calls, cap graphics buffer size
		exec.graphicsBuffer:add(
			DisplayCmd.get(type, xval, yval, num1, packSign(getInt(self.p2)), packSign(getInt(self.p3)), num4)
		)
	end
end

local DrawFlushI = instruction("DrawFlushI", { "target" })

function DrawFlushI.run(self: any, exec: LExecutor)
	local d = self.target:building()
	if LDrawable.instanceOf(d) and d:drawable(exec) then
		d:drawLongSeq(exec.graphicsBuffer)
	end
	exec.graphicsBuffer:clear()
end

-- A number as print shows it: without a fraction when it is within 0.00001 of a whole number.
local function numberText(value: number): string
	--display integer version when possible
	local rounded = Num.roundLong(value)
	if math.abs(value - rounded) < 0.00001 then
		if math.abs(rounded) < 2 ^ 53 then
			return string.format("%d", rounded)
		end
		return Long.toDecimal(Long.fromDouble(rounded))
	end
	return Num.doubleToString(value)
end

local PrintI = instruction("PrintI", { "value" })
PrintI.numberText = numberText

function PrintI.run(self: any, exec: LExecutor)
	local textBuffer = exec.textBuffer
	if textBuffer:length() >= maxTextBuffer then
		return
	end

	local value = self.value
	if value.isobj then
		local strValue = PrintI.toString(value.objval)

		textBuffer:append(strValue, 0, math.min(JavaString.length(strValue), maxTextBuffer - textBuffer:length()))
	else
		textBuffer:append(numberText(value.numval))
	end
end

function PrintI.toString(obj: any): string
	if obj == nil then
		return "null"
	elseif type(obj) == "string" then
		return obj
	elseif type(obj) ~= "table" then
		return "[object]"
	elseif Obj.instanceOf(obj, MappableContent) then
		return obj.name
	elseif Obj.instanceOf(obj, Content) then
		return "[content]"
	elseif LVar.isBuilding(obj) then
		return obj.block.name
	elseif isUnit(obj) then
		return obj.type.name
	elseif getmetatable(obj) == nil and type(obj.name) == "string" and type(obj.ordinal) == "number" then
		return obj.name -- an enum's constant
	elseif Obj.instanceOf(obj, Team) then
		return obj.name
	end
	return "[object]"
end

local PrintCharI = instruction("PrintCharI", { "value" })

function PrintCharI.run(self: any, exec: LExecutor)
	if exec.textBuffer:length() >= maxTextBuffer then
		return
	end
	local value = self.value
	if value.isobj then
		if not Obj.instanceOf(value.objval, UnlockableContent) then
			return
		end
		exec.textBuffer:appendChar(value.objval:emojiChar())
		return
	end

	exec.textBuffer:appendChar(bit32.band(Num.toInt(math.floor(value.numval)), 0xffff))
end

local FormatI = instruction("FormatI", { "value" })

function FormatI.run(self: any, exec: LExecutor)
	local textBuffer = exec.textBuffer
	local placeholderIndex = -1
	local placeholderNumber = 10

	local length = textBuffer:length()
	for i = 0, length - 3 do
		if textBuffer:charAt(i) == 123 and textBuffer:charAt(i + 2) == 125 then -- { and }
			local number = textBuffer:charAt(i + 1) - 48

			if number >= 0 and number <= 9 and number < placeholderNumber then
				placeholderNumber = number
				placeholderIndex = i
			end
		end
	end

	if placeholderIndex == -1 then
		return
	end

	local value = self.value
	textBuffer:replace(
		placeholderIndex,
		placeholderIndex + 3,
		if value.isobj then PrintI.toString(value.objval) else numberText(value.numval)
	)

	if textBuffer:length() > maxTextBuffer then
		textBuffer:setLength(maxTextBuffer)
	end
end

local PrintFlushI = instruction("PrintFlushI", { "target" })

function PrintFlushI.run(self: any, exec: LExecutor)
	local d = self.target:building()
	if LPrintable.instanceOf(d) and d:printable(exec) then
		d:print(exec.textBuffer)
	end
	exec.textBuffer:setLength(0)
end

local JumpI = instruction("JumpI", { "op", "value", "compare", "address" })
JumpI.ready = LRuns.jump

function JumpI.run(self: any, exec: LExecutor)
	if self.address ~= -1 and self.op:test(self.value, self.compare) then
		exec.counter.numval = self.address
	end
end

local SetRateI = instruction("SetRateI", { "amount" })

function SetRateI.run(self: any, exec: LExecutor)
	local build = exec.build
	if build == nil then
		return
	end
	local block = build.block
	build.ipt = Mathf.clampInt(
		self.amount:numi(),
		1,
		if block.privileged then block.maxInstructionsPerTick else block.instructionsPerTick
	)
	if exec.ipt ~= nil then
		exec.ipt.numval = build.ipt
	end
end

local WaitI = instruction("WaitI", { "value" })

local newWait = WaitI.new
function WaitI.new(...: any): any
	local self = newWait(...)
	self.curTime = 0
	return self
end

function WaitI.run(self: any, exec: LExecutor)
	local value = self.value:num()
	if value <= 0 then
		-- Just yield without executing the wait again
		exec.yield = true
		-- Start the next wait afresh ('value' might have been modified remotely by a different processor)
		self.curTime = 0
	elseif self.curTime >= value then
		self.curTime = 0
	else
		--skip back to self.
		exec.counter.numval -= 1
		exec.yield = true
		self.curTime = f32(self.curTime + f32(Time.delta / 60))
	end
end

local StopI = instruction("StopI", {})

function StopI.run(_self: any, exec: LExecutor)
	--skip back to self.
	exec.counter.numval -= 1
	exec.yield = true
	exec.stop = true
end

local LookupI = instruction("LookupI", { "dest", "from", "type" })

function LookupI.run(self: any, _exec: LExecutor)
	self.dest:setobj(Vars.logicVars:lookupContent(self.type, self.from:numi()))
end

local PackColorI = instruction("PackColorI", { "result", "r", "g", "b", "a" })

function PackColorI.run(self: any, _exec: LExecutor)
	self.result:setnum(
		Color.toDoubleBits(
			Mathf.clamp(self.r:numf()),
			Mathf.clamp(self.g:numf()),
			Mathf.clamp(self.b:numf()),
			Mathf.clamp(self.a:numf())
		)
	)
end

local UnpackColorI = instruction("UnpackColorI", { "r", "g", "b", "a", "value" })

local unpacked = Color.new()

function UnpackColorI.run(self: any, _exec: LExecutor)
	local color = unpacked:fromDouble(self.value:num())
	self.r:setnum(color.r)
	self.g:setnum(color.g)
	self.b:setnum(color.b)
	self.a:setnum(color.a)
end

local CutsceneI = instruction("CutsceneI", { "action", "p1", "p2", "p3", "p4" })

function CutsceneI.run(self: any, _exec: LExecutor)
	if Vars.headless then
		return
	end

	local action, p1, p2 = self.action, self.p1, self.p2
	local input = Vars.control.input
	if action == CutsceneAction.active then
		p1:setbool(input.logicCutscene)
	elseif action == CutsceneAction.pan then
		input.logicCutscene = true
		input.logicCamPan:set(World.unconv(p1:numf()), World.unconv(p2:numf()))
		input.logicCamSpeed = self.p3:numf()
	elseif action == CutsceneAction.zoom then
		input.logicCutscene = true
		input.logicCutsceneZoom = Mathf.clamp(p1:numf())
	elseif action == CutsceneAction.stop then
		input.logicCutscene = false
	elseif action == CutsceneAction.shake then
		Vars.renderer:shake(p1:numf(), f32(p2:numf() * 60))
	elseif action == CutsceneAction.getHud then
		p1:setbool(not input.logicHideHud)
	elseif action == CutsceneAction.setHud then
		input.logicHideHud = not p1:bool()
	end
end

local FetchI = instruction("FetchI", { "type", "result", "team", "extra", "index" })

function FetchI.run(self: any, _exec: LExecutor)
	local i = self.index:numi()
	local t = self.team:team()
	if t == nil then
		return
	end
	local data = t:data()
	local type, result, extra = self.type, self.result, self.extra:obj()

	local function at(list: any): any
		return if list == nil or i < 0 or i >= list.size then nil else list:get(i)
	end

	if type == FetchType.unit then
		result:setobj(at(if isUnitType(extra) then data:unitCache(extra) else data.units))
	elseif type == FetchType.player then
		local player = at(data.players)
		local unit: any = if player == nil then nil else player.unit
		result:setobj(if EntityProcess.is(unit, "BlockUnitComp") then unit.tile else unit)
	elseif type == FetchType.core then
		result:setobj(at(data.cores))
	elseif type == FetchType.build then
		result:setobj(at(if isBlock(extra) then data:getBuildings(extra) else data.buildings))
	elseif type == FetchType.unitCount then
		local units = if isUnitType(extra) then data:unitCache(extra) else data.units
		result:setnum(if units == nil then 0 else units.size)
	elseif type == FetchType.coreCount then
		result:setnum(data.cores.size)
	elseif type == FetchType.playerCount then
		result:setnum(data.players.size)
	elseif type == FetchType.buildCount then
		result:setnum((if isBlock(extra) then data:getBuildings(extra) else data.buildings).size)
	end
end

local QueryI = instruction("QueryI", { "shape", "type", "team", "x", "y", "width", "height" })

function QueryI.run(self: any, exec: LExecutor)
	local queryResult = exec.queryResult
	if queryResult == nil then
		return
	end
	local held = queryResult:obj()
	local results = if Seq.instanceOf(held) then held else nil
	if results == nil then
		results = Seq.new(false)
		queryResult:setconst(results)
	end

	local x, y, w, h = self.x:numfWorld(), self.y:numfWorld(), self.width:numfWorld(), self.height:numfWorld()
	local radius, circleX, circleY = w, x, y
	local circle = self.shape == QueryShape.circle
	if circle then
		x = f32(x - radius)
		y = f32(y - radius)
		w = f32(radius * 2)
		h = f32(radius * 2)
	end

	results:clear()
	local team = self.team:team()

	-- Upstream returns here for bullets too: they are pooled, so a reference to one could outlive it.
	if self.type == QueryType.unit then
		if team ~= nil then
			team:data():tree():intersect(x, y, w, h, results)
		else
			for _, other in Vars.state.teams.present do
				other:tree():intersect(x, y, w, h, results)
			end
		end
	elseif self.type == QueryType.building then
		if team ~= nil then
			local tree = team:data().buildingTree
			if tree == nil then
				return
			end
			tree:intersect(x, y, w, h, results)
		else
			for _, other in Vars.state.teams.present do
				if other.buildingTree ~= nil then
					other.buildingTree:intersect(x, y, w, h, results)
				end
			end
		end
	end

	if circle then
		local isUnits = self.type == QueryType.unit
		results:removeAll(function(u: any)
			local size = if isUnits then u.hitSize else u:hitSize()
			return not u:within(circleX, circleY, f32(radius + f32(size / 2)))
		end)
	end
end

local GetBlockI = instruction("GetBlockI", { "x", "y", "dest", "layer" })

function GetBlockI.run(self: any, _exec: LExecutor)
	local tile = Vars.world:tile(Mathf.round(self.x:numf()), Mathf.round(self.y:numf()))
	local layer = self.layer
	local found: any = nil
	if tile ~= nil then
		if layer == TileLayer.floor then
			found = tile:floor()
		elseif layer == TileLayer.ore then
			found = tile:overlay()
		elseif layer == TileLayer.block then
			found = tile:block()
		else
			found = tile.build
		end
	end
	self.dest:setobj(found)
end

local SetBlockI = instruction("SetBlockI", { "x", "y", "block", "team", "rotation", "layer" })

function SetBlockI.run(self: any, _exec: LExecutor)
	if Vars.net:client() then
		return
	end

	local tile: any = Vars.world:tile(self.x:numi(), self.y:numi())
	local b, layer = self.block:obj(), self.layer
	if tile ~= nil and isBlock(b) then
		if layer == TileLayer.ore then
			if (b:isOverlay() or b == air()) and tile:overlay() ~= b then
				tile:setOverlayNet(b)
			end
		elseif layer == TileLayer.floor then
			if b:isFloor() and tile:floor() ~= b and not b:isOverlay() and not b:isAir() then
				tile:setFloorNet(b)
			end
		elseif layer == TileLayer.block then
			if not b:isFloor() or b == air() then
				local t = self.team:team() or Team.derelict

				if tile:block() ~= b or tile:team() ~= t then
					tile:setNet(b, t, math.clamp(self.rotation:numi(), 0, 3))
				end
			end
		end
		--building case not allowed
	end
end

local SPAWN_OFFSET = f32(0.01)

local SpawnUnitI = instruction("SpawnUnitI", { "type", "x", "y", "rotation", "team", "result", "effect" })

function SpawnUnitI.run(self: any, _exec: LExecutor)
	if Vars.net:client() then
		return
	end

	local t, type = self.team:team(), self.type:obj()

	if t ~= nil and isUnitType(type) and not type.internal and Units().canCreate(t, type) then
		--random offset to prevent stacking
		local x = f32(self.x:numfWorld() + Mathf.range(SPAWN_OFFSET))
		local y = f32(self.y:numfWorld() + Mathf.range(SPAWN_OFFSET))
		local unit = type:spawn(t, x, y, self.rotation:numf())
		if self.effect:bool() then
			Vars.spawner:spawnEffect(unit)
		else
			--manually call events
			unit:unloaded()
			Events.fire(EventType.UnitSpawnEvent.new(unit))
		end
		self.result:setobj(unit)
	end
end

local SpawnBulletI = instruction("SpawnBulletI", {
	"result",
	"from",
	"weapon",
	"x",
	"y",
	"rotation",
	"team",
	"owner",
	"damage",
	"velocityScl",
	"lifeScl",
	"aimX",
	"aimY",
})

function SpawnBulletI.run(self: any, _exec: LExecutor)
	local teamVal, ownerVal = self.team:team(), self.owner:obj()
	if not isEntity(ownerVal) then
		ownerVal = nil
	end
	if teamVal == nil and EntityProcess.is(ownerVal, "TeamComp") then
		teamVal = ownerVal.team
	end
	if teamVal == nil then
		teamVal = Team.derelict
	end

	local from, weapon = self.from:obj(), self.weapon
	local function turret(name: string): boolean
		return Obj.instanceOf(from, class("../world/blocks/defense/turrets/" .. name))
	end
	local type: any

	if isUnitType(from) then
		local index = weapon:numi()
		type = if index < 0 or index >= from.weapons.size then nil else from.weapons:get(index).bullet
	elseif turret("ItemTurret") then
		local item = weapon:obj()
		type = if isItem(item) then from.ammoTypes:get(item) else nil
	elseif turret("LiquidTurret") or turret("ContinuousLiquidTurret") then
		local liquid = weapon:obj()
		type = if Obj.instanceOf(liquid, class("../type/Liquid")) then from.ammoTypes:get(liquid) else nil
	elseif turret("PowerTurret") or turret("ContinuousTurret") then
		type = from.shootType
	else
		return
	end

	if type == nil then
		return
	end
	self.result:setobj(
		type:create(
			ownerVal,
			teamVal,
			self.x:numfWorld(),
			self.y:numfWorld(),
			self.rotation:numf(),
			self.damage:numf(),
			self.velocityScl:numf(),
			self.lifeScl:numf(),
			nil,
			nil,
			self.aimX:numfWorld(),
			self.aimY:numfWorld()
		)
	)
end

local SenseWeatherI = instruction("SenseWeatherI", { "type", "to" })

function SenseWeatherI.run(self: any, _exec: LExecutor)
	local weather = self.type:obj()
	self.to:setbool(Obj.instanceOf(weather, class("../type/Weather")) and weather:isActive())
end

local SetWeatherI = instruction("SetWeatherI", { "type", "state" })

function SetWeatherI.run(self: any, _exec: LExecutor)
	local Weather = class("../type/Weather")
	local weather = self.type:obj()
	if Obj.instanceOf(weather, Weather) then
		if self.state:bool() then
			if not weather:isActive() then --Create is not already active
				Tmp.v1:setToRandomDirection()
				Call.createWeather(weather, 1, WeatherStateComp.fadeTime, Tmp.v1.x, Tmp.v1.y)
			else
				weather:instance().life = WeatherStateComp.fadeTime
			end
		else
			if weather:isActive() and weather:instance().life > WeatherStateComp.fadeTime then
				weather:instance().life = WeatherStateComp.fadeTime
			end
		end
	end
end

local ApplyEffectI = instruction("ApplyEffectI", { "clear", "effect", "unit", "duration" })

function ApplyEffectI.run(self: any, _exec: LExecutor)
	if Vars.net:client() then
		return
	end

	local unit, effect = self.unit:obj(), self.effect:obj()
	if isUnit(unit) and Obj.instanceOf(effect, class("../type/StatusEffect")) then
		if self.clear then
			unit:unapply(effect)
		else
			unit:apply(effect, f32(self.duration:numf() * 60))
		end
	end
end

-- Whether the map area is already set to this value.
function LExecutor.checkMapArea(ax: number, ay: number, aw: number, ah: number, set: boolean): boolean
	local rules, world = Vars.state.rules, Vars.world
	local x, y = math.max(ax, 0), math.max(ay, 0)
	local w, h = math.min(world:width(), aw), math.min(world:height(), ah)
	local full = x == 0 and y == 0 and w == world:width() and h == world:height()

	local prevX, prevY, prevW, prevH = rules.limitX, rules.limitY, rules.limitWidth, rules.limitHeight
	if rules.limitMapArea then
		if prevX == x and prevY == y and prevW == w and prevH == h then
			return true
		elseif full then
			--disable the rule, covers the whole map
			if set then
				rules.limitMapArea = false
				if not Vars.headless then
					Vars.renderer:updateAllDarkness()
				end
				world:checkMapArea(prevX, prevY, prevW, prevH)
				return false
			end
		end
	elseif full then --was already disabled, no need to change anything
		return true
	end

	if set then
		if not rules.limitMapArea then
			--it was never on in the first place, so the old bounds don't apply
			prevW = 0
			prevH = 0
			prevX = -1
			prevY = -1
		end
		rules.limitMapArea = true
		rules.limitX = x
		rules.limitY = y
		rules.limitWidth = w
		rules.limitHeight = h
		world:checkMapArea(prevX, prevY, prevW, prevH)

		if not Vars.headless then
			Vars.renderer:updateAllDarkness()
		end
	end

	return false
end

function LExecutor.setMapArea(x: number, y: number, w: number, h: number)
	LExecutor.checkMapArea(x, y, w, h, true)
end

local SetRuleI = instruction("SetRuleI", { "rule", "value", "p1", "p2", "p3", "p4" })

type RuleSetter = (rules: any, value: LVar.LVar, self: any) -> ()

-- Upstream's switch on the rule.
local setters: { [any]: RuleSetter } = {
	[LogicRule.waveTimer] = function(rules, value)
		rules.waveTimer = value:bool()
	end,
	[LogicRule.wave] = function(_rules, value)
		Vars.state.wave = math.max(value:numi(), 1)
	end,
	[LogicRule.currentWaveTime] = function(_rules, value)
		Vars.state.wavetime = Num.max(f32(value:numf() * 60), 0)
	end,
	[LogicRule.waves] = function(rules, value)
		rules.waves = value:bool()
	end,
	[LogicRule.waveSending] = function(rules, value)
		rules.waveSending = value:bool()
	end,
	[LogicRule.attackMode] = function(rules, value)
		rules.attackMode = value:bool()
	end,
	[LogicRule.waveSpacing] = function(rules, value)
		rules.waveSpacing = f32(value:numf() * 60)
	end,
	[LogicRule.enemyCoreBuildRadius] = function(rules, value)
		rules.enemyCoreBuildRadius = f32(value:numf() * 8)
	end,
	[LogicRule.dropZoneRadius] = function(rules, value)
		rules.dropZoneRadius = f32(value:numf() * 8)
	end,
	[LogicRule.unitCap] = function(rules, value)
		rules.unitCap = math.max(value:numi(), 0)
	end,
	[LogicRule.lighting] = function(rules, value)
		rules.lighting = value:bool()
		Idle.relight()
	end,
	[LogicRule.canGameOver] = function(rules, value)
		rules.canGameOver = value:bool()
	end,
	[LogicRule.pauseDisabled] = function(rules, value)
		rules.pauseDisabled = value:bool()
	end,
	[LogicRule.musicVolume] = function(rules, value)
		rules.musicVolume = Mathf.clamp(value:numf())
	end,
	[LogicRule.mapArea] = function(_rules, _value, self)
		local x, y, w, h = self.p1:numi(), self.p2:numi(), self.p3:numi(), self.p4:numi()
		if not LExecutor.checkMapArea(x, y, w, h, false) then
			Call.setMapArea(x, y, w, h)
		end
	end,
	[LogicRule.ambientLight] = function(rules, value)
		rules.ambientLight:fromDouble(value:num())
		Idle.relight()
	end,
	[LogicRule.unitLight] = function(rules, value)
		rules.unitLight = value:bool()
	end,
	[LogicRule.solarMultiplier] = function(rules, value)
		rules.solarMultiplier = Num.max(value:numf(), 0)
		Idle.relight()
	end,
	[LogicRule.dragMultiplier] = function(rules, value)
		rules.dragMultiplier = Num.max(value:numf(), 0)
	end,
	[LogicRule.ban] = function(rules, value)
		local cont = value:obj()
		if isBlock(cont) then
			-- Rebuild PlacementFragment if anything has changed
			if rules.bannedBlocks:add(cont) and not Vars.headless then
				Vars.ui.hudfrag.blockfrag:rebuild()
			end
		elseif isUnitType(cont) and rules.bannedUnits:add(cont) then
			-- factories whose turn is still to come in this tick go by it
			Idle.wakeAll()
		end
	end,
	[LogicRule.unban] = function(rules, value)
		local cont = value:obj()
		if isBlock(cont) then
			if rules.bannedBlocks:remove(cont) and not Vars.headless then
				Vars.ui.hudfrag.blockfrag:rebuild()
			end
		elseif isUnitType(cont) and rules.bannedUnits:remove(cont) then
			Idle.wakeAll()
		end
	end,
}

local MIN_HEALTH = f32(0.001)

-- The rules that p1's team has of its own: the switch's last case.
local teamSetters: { [any]: (rules: any, num: number) -> () } = {
	[LogicRule.buildSpeed] = function(rules, num)
		rules.buildSpeedMultiplier = Mathf.clamp(num, MIN_HEALTH, 50)
	end,
	[LogicRule.unitHealth] = function(rules, num)
		rules.unitHealthMultiplier = Num.max(num, MIN_HEALTH)
	end,
	[LogicRule.unitBuildSpeed] = function(rules, num)
		rules.unitBuildSpeedMultiplier = Mathf.clamp(num, 0, 50)
	end,
	[LogicRule.unitMineSpeed] = function(rules, num)
		rules.unitMineSpeedMultiplier = Num.max(num, 0)
	end,
	[LogicRule.unitCost] = function(rules, num)
		local cost = Num.max(num, 0)
		if cost ~= rules.unitCostMultiplier then
			rules.unitCostMultiplier = cost
			-- as with a ban
			Idle.wakeAll()
		end
	end,
	[LogicRule.unitDamage] = function(rules, num)
		rules.unitDamageMultiplier = Num.max(num, 0)
	end,
	[LogicRule.blockHealth] = function(rules, num)
		rules.blockHealthMultiplier = Num.max(num, MIN_HEALTH)
	end,
	[LogicRule.blockDamage] = function(rules, num)
		rules.blockDamageMultiplier = Num.max(num, 0)
	end,
	[LogicRule.rtsMinWeight] = function(rules, num)
		rules.rtsMinWeight = num
	end,
	[LogicRule.rtsMinSquad] = function(rules, num)
		rules.rtsMinSquad = Num.toInt(num)
	end,
}

function SetRuleI.run(self: any, _exec: LExecutor)
	local setter = setters[self.rule]
	if setter ~= nil then
		setter(Vars.state.rules, self.value, self)
		return
	end
	local team = self.p1:team()
	if team ~= nil then
		teamSetters[self.rule](team:rules(), self.value:numf())
	end
end

local FlushMessageI = instruction("FlushMessageI", { "type", "duration", "outSuccess" })

function FlushMessageI.run(self: any, exec: LExecutor)
	--set default to success
	self.outSuccess:setnum(1)
	local type = self.type
	if Vars.headless and type ~= MessageType.mission then
		exec.textBuffer:setLength(0)
		return
	end

	local ui = Vars.ui
	if
		type == MessageType.announce and ui:hasAnnouncement()
		or type == MessageType.notify and ui.hudfrag:hasToast()
		or type == MessageType.toast and ui:hasAnnouncement()
	then
		--backwards compatibility; if it is @wait, block execution
		if self.outSuccess == Vars.logicVars:waitVar() then
			exec.counter.numval -= 1
			exec.yield = true
		else
			--set outSuccess=false to let user retry.
			self.outSuccess:setnum(0)
		end
		return
	end

	local text = UI.formatIcons(exec.textBuffer:toString())
	if string.sub(text, 1, 1) == "@" then
		local substr = string.sub(text, 2)
		if Core.bundle:has(substr) then
			text = Core.bundle:get(substr)
		end
	end

	if type == MessageType.notify then
		ui.hudfrag:showToast(Icon.info, text)
	elseif type == MessageType.announce then
		ui:announce(text, self.duration:numf())
	elseif type == MessageType.toast then
		ui:showInfoToast(text, self.duration:numf())
	elseif type == MessageType.mission then
		--TODO desync?
		Vars.state.rules.mission = text
	end

	exec.textBuffer:setLength(0)
end

local EffectI = instruction("EffectI", { "type", "x", "y", "rotation", "color", "data" })

function EffectI.run(self: any, _exec: LExecutor)
	local type = self.type
	if type ~= nil then
		local col = self.color:num()
		--limit size so people don't create lag with ridiculous numbers (some explosions scale with size)
		local rot = self.rotation:numf()
		if not type.rotateField then
			rot = Num.min(rot, 1000)
		end

		type.effect:at(self.x:numfWorld(), self.y:numfWorld(), rot, Tmp.c1:fromDouble(col), self.data:obj())
	end
end

local ExplosionI =
	instruction("ExplosionI", { "team", "x", "y", "radius", "damage", "air", "ground", "pierce", "effect" })

function ExplosionI.run(self: any, _exec: LExecutor)
	if Vars.net:client() then
		return
	end

	--note that there is a radius cap
	Call.logicExplosion(
		self.team:team(),
		self.x:numfWorld(),
		self.y:numfWorld(),
		World.unconv(Num.min(self.radius:numf(), 100)),
		self.damage:numf(),
		self.air:bool(),
		self.ground:bool(),
		self.pierce:bool(),
		self.effect:bool()
	)
end

function LExecutor.logicExplosion(
	team: any,
	x: number,
	y: number,
	radius: number,
	damage: number,
	toAir: boolean,
	toGround: boolean,
	pierce: boolean,
	effect: boolean
)
	if damage < 0 then
		return
	end

	class("../entities/Damage").damage(team, x, y, radius, damage, pierce, toAir, toGround, true, nil)
	if effect then
		local Fx = class("../content/Fx")
		if pierce then
			Fx.spawnShockwave:at(x, y, World.conv(radius))
		else
			Fx.dynamicExplosion:at(x, y, f32(World.conv(radius) / 8))
		end
	end
end

-- Another machine's value for a processor's variable.
function LExecutor.syncVariable(building: any, variable: number, value: any)
	if LVar.isBuilding(building) and building.executor ~= nil then -- a LogicBuild
		local v = building.executor:optionalVarInt(variable)
		if v ~= nil and not v.constant then
			if type(value) == "number" then
				v.isobj = false
				v.numval = value
			else
				v.isobj = true
				v.objval = value
			end
		end
	end
end

local SyncI = instruction("SyncI", { "variable" })

--20 syncs per second
SyncI.syncInterval = 1000 / 20

function SyncI.run(self: any, exec: LExecutor)
	local variable = self.variable
	if not variable.constant and Time.timeSinceMillis(variable.syncTime) > SyncI.syncInterval and exec.build ~= nil then
		variable.syncTime = Time.millis()
		Call.syncVariable(exec.build, variable.id, if variable.isobj then variable.objval else variable.numval)
	end
end

local ClientDataI = instruction("ClientDataI", { "channel", "value", "reliable" })

function ClientDataI.run(self: any, _exec: LExecutor)
	local channel, value = self.channel:obj(), self.value
	if type(channel) == "string" then
		local v = if value.isobj then value.objval else value.numval
		if self.reliable:bool() then
			Call.clientLogicDataReliable(channel, v)
		else
			Call.clientLogicDataUnreliable(channel, v)
		end
	end
end

local GetFlagI = instruction("GetFlagI", { "result", "flag" })

function GetFlagI.run(self: any, _exec: LExecutor)
	local flag = self.flag:obj()
	if type(flag) == "string" then
		self.result:setbool(Vars.state.rules.objectiveFlags:contains(flag))
	else
		self.result:setobj(nil)
	end
end

function LExecutor.setFlag(flag: string, add: boolean)
	if add then
		Vars.state.rules.objectiveFlags:add(flag)
	else
		Vars.state.rules.objectiveFlags:remove(flag)
	end
end

local SetFlagI = instruction("SetFlagI", { "flag", "value" })

function SetFlagI.run(self: any, _exec: LExecutor)
	local flag, value = self.flag:obj(), self.value:bool()
	--don't invoke unless the flag state actually changes
	if type(flag) == "string" and Vars.state.rules.objectiveFlags:contains(flag) ~= value then
		Call.setFlag(flag, value)
	end
end

local SpawnWaveI = instruction("SpawnWaveI", { "natural", "x", "y" })

function SpawnWaveI.run(self: any, _exec: LExecutor)
	if Vars.net:client() then
		return
	end

	if self.natural:bool() then
		Vars.logic:skipWave()
		return
	end

	local state = Vars.state
	local spawnX, spawnY = self.x:numfWorld(), self.y:numfWorld()
	local packed = Point2.pack(self.x:numi(), self.y:numi())

	for _, group in state.rules.spawns do
		if group.type == nil or (group.spawn ~= -1 and group.spawn ~= packed) then
			continue
		end

		local spawned = group:getSpawned(state.wave - 1)
		local spread = 8 * 2

		for _ = 1, spawned do
			Tmp.v1:rnd(spread)

			Vars.spawner:spawnUnit(group, f32(spawnX + Tmp.v1.x), f32(spawnY + Tmp.v1.y))
		end
	end
end

local SetPropI = instruction("SetPropI", { "type", "of", "value" })

function SetPropI.run(self: any, _exec: LExecutor)
	local sp, key, value = self.of:obj(), self.type:obj(), self.value
	if Settable.instanceOf(sp) then
		if isLAccess(key) then
			if value.isobj then
				sp:setPropObject(key, value.objval)
			else
				sp:setProp(key, value.numval)
			end
		elseif Obj.instanceOf(key, UnlockableContent) then
			sp:setPropContent(key, value:num())
		end
	end
end

local PlaySoundI = instruction("PlaySoundI", { "positional", "id", "volume", "pitch", "pan", "x", "y", "limit" })

function PlaySoundI.run(self: any, _exec: LExecutor)
	local sound = Sounds.getSound(self.id:numi())
	if sound == nil then
		sound = Sounds.none
	end

	if self.positional then
		sound:at(
			World.unconv(self.x:numf()),
			World.unconv(self.y:numf()),
			self.pitch:numf(),
			Num.min(self.volume:numf(), 2),
			self.limit:bool()
		)
	else
		-- Without an audio player, a headless game's volume is 0.
		local sfxVolume = if Core.audio == nil then 0 else Core.audio.sfxVolume
		sound:play(
			Num.min(f32(self.volume:numf() * sfxVolume), 2),
			self.pitch:numf(),
			self.pan:numf(),
			false,
			self.limit:bool()
		)
	end
end

local PlayMusicI = instruction("PlayMusicI", { "name", "interrupt" })

function PlayMusicI.run(self: any, _exec: LExecutor)
	if Vars.headless then
		return
	end

	-- null music = stop
	local music = SoundControl.findMusic(LExecutor.PrintI.toString(self.name:obj()));
	(Vars :: any).control.sound:playMusic(music, self.interrupt:bool())
end

local SetMarkerI = instruction("SetMarkerI", { "type", "id", "p1", "p2", "p3" })

function SetMarkerI.run(self: any, exec: LExecutor)
	local type, id = self.type, self.id:numi()
	local markers = Vars.state.markers
	if type == LMarkerControl.remove then
		markers:remove(id)
		return
	end
	local marker = markers:get(id)
	if marker == nil then
		return
	end

	if type == LMarkerControl.flushText then
		marker:setText(exec.textBuffer:toString(), self.p1:bool())
		exec.textBuffer:setLength(0)
	elseif type == LMarkerControl.texture then
		if self.p1:bool() then
			marker:setTexture(exec.textBuffer:toString())
			exec.textBuffer:setLength(0)
		else
			marker:setTexture(self.p2:obj())
		end
	else
		marker:control(type, self.p1:numOrNan(), self.p2:numOrNan(), self.p3:numOrNan())
	end
end

local MakeMarkerI = instruction("MakeMarkerI", { "type", "id", "x", "y", "replace" })

--TODO arbitrary number
MakeMarkerI.maxMarkers = 20000

function MakeMarkerI.run(self: any, _exec: LExecutor)
	local cons = class("../game/MapObjectives").markerNameToType:get(self.type)
	local markers = Vars.state.markers

	if cons ~= nil and markers:size() < MakeMarkerI.maxMarkers then
		local mid = self.id:numi()
		if self.replace:bool() or not markers:has(mid) then
			local marker = cons.new()
			marker:control(LMarkerControl.pos, self.x:num(), self.y:num(), 0)
			markers:add(mid, marker)
		end
	end
end

function LExecutor.createMarker(id: number, marker: any)
	Vars.state.markers:add(id, marker)
end

function LExecutor.removeMarker(id: number)
	Vars.state.markers:remove(id)
end

function LExecutor.updateMarker(id: number, control: any, p1: number, p2: number, p3: number)
	local marker = Vars.state.markers:get(id)
	if marker ~= nil then
		marker:control(control, p1, p2, p3)
	end
end

function LExecutor.updateMarkerText(id: number, type: any, fetch: boolean, text: string)
	local marker = Vars.state.markers:get(id)
	if marker ~= nil then
		if type == LMarkerControl.flushText then
			marker:setText(text, fetch)
		end
	end
end

function LExecutor.updateMarkerTexture(id: number, texture: any)
	local marker = Vars.state.markers:get(id)
	if marker ~= nil then
		marker:setTexture(texture)
	end
end

local LocalePrintI = instruction("LocalePrintI", { "name" })

function LocalePrintI.run(self: any, exec: LExecutor)
	if exec.textBuffer:length() >= maxTextBuffer then
		return
	end

	if self.name.isobj then
		local name = PrintI.toString(self.name.objval)

		local mapLocales = Vars.state.mapLocales
		local strValue: string
		if Vars.mobile and mapLocales:containsProperty(name .. ".mobile") then
			strValue = mapLocales:getProperty(name .. ".mobile")
		else
			strValue = mapLocales:getProperty(name)
		end

		exec.textBuffer:append(strValue)
	end
end

LExecutor.UnitBindI = UnitBindI
LExecutor.UnitLocateI = UnitLocateI
LExecutor.UnitControlI = UnitControlI
LExecutor.ControlI = ControlI
LExecutor.GetLinkI = GetLinkI
LExecutor.ReadI = ReadI
LExecutor.WriteI = WriteI
LExecutor.SenseI = SenseI
LExecutor.RadarI = RadarI
LExecutor.SetI = SetI
LExecutor.OpI = OpI
LExecutor.SelectI = SelectI
LExecutor.EndI = EndI
LExecutor.NoopI = NoopI
LExecutor.DrawI = DrawI
LExecutor.DrawFlushI = DrawFlushI
LExecutor.PrintI = PrintI
LExecutor.isUnit = isUnit
LExecutor.PrintCharI = PrintCharI
LExecutor.FormatI = FormatI
LExecutor.PrintFlushI = PrintFlushI
LExecutor.JumpI = JumpI
LExecutor.SetRateI = SetRateI
LExecutor.WaitI = WaitI
LExecutor.StopI = StopI
LExecutor.LookupI = LookupI
LExecutor.PackColorI = PackColorI
LExecutor.UnpackColorI = UnpackColorI
LExecutor.CutsceneI = CutsceneI
LExecutor.FetchI = FetchI
LExecutor.QueryI = QueryI
LExecutor.GetBlockI = GetBlockI
LExecutor.SetBlockI = SetBlockI
LExecutor.SpawnUnitI = SpawnUnitI
LExecutor.SpawnBulletI = SpawnBulletI
LExecutor.SenseWeatherI = SenseWeatherI
LExecutor.SetWeatherI = SetWeatherI
LExecutor.ApplyEffectI = ApplyEffectI
LExecutor.SetRuleI = SetRuleI
LExecutor.FlushMessageI = FlushMessageI
LExecutor.EffectI = EffectI
LExecutor.ExplosionI = ExplosionI
LExecutor.SyncI = SyncI
LExecutor.ClientDataI = ClientDataI
LExecutor.GetFlagI = GetFlagI
LExecutor.SetFlagI = SetFlagI
LExecutor.SpawnWaveI = SpawnWaveI
LExecutor.SetPropI = SetPropI
LExecutor.PlaySoundI = PlaySoundI
LExecutor.PlayMusicI = PlayMusicI
LExecutor.SetMarkerI = SetMarkerI
LExecutor.MakeMarkerI = MakeMarkerI
LExecutor.LocalePrintI = LocalePrintI

return LExecutor
