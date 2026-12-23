--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/logic/LExecutor.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: partial: every instruction, those on live units, bullets, waves and markers up to where they reach one.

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
-- - Call.x(...), upstream's remote call, runs x here, as Java's does in a game with no connection; the net layer sends
--   it on. syncVariable and clientLogicData only ever send, so sync does no more than note the time, and clientdata
--   nothing.
-- - sync's 50 ms are 3 ticks, as the core has no clock.
-- - The renderer, the input handler and the UI are the client's: what an instruction asks of them is left out where
--   Java checks for headless, and errors "not yet ported" otherwise.
--
-- Partial (port/status.json), each missing path erroring "not yet ported": anything that reaches a live unit, player
-- or bullet, spawning, damage and weather (entities); spawnwave (waves); markers and localeprint (game); draw print,
-- which needs the logic font's metrics; and the client's side of effect, message, playsound, cutscene and playmusic.
local Color = require("../arc/graphics/Color")
local Content = require("../ctype/Content")
local DisplayCmd = require("./DisplayCmd")
local EventType = require("../game/EventType")
local Events = require("../arc/Events")
local FetchType = require("./FetchType")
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

local f32 = Num.f32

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

Events.on(EventType.ResetEvent, function(_e: any)
	unitTimeouts:clear()
end)

local function notPorted(what: string): never
	error(`LExecutor: not yet ported ({what})`, 3)
end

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
	if counter.numval >= #instructions or counter.numval < 0 then
		counter.numval = 0
	end

	if counter.numval < #instructions then
		counter.isobj = false
		local index = Num.toInt(counter.numval)
		counter.numval += 1
		instructions[index + 1]:run(self)
	end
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

-- Uses a unit to find something that may not be in its range.
local UnitLocateI =
	instruction("UnitLocateI", { "locate", "flag", "enemy", "ore", "outX", "outY", "outFound", "outBuild" })

function UnitLocateI.run(self: any, exec: LExecutor)
	if not exec.privileged and not Vars.state.rules.logicUnitControl then
		return
	end

	if isUnit(exec.unit:obj()) then
		notPorted("LogicAI, M11")
	end
	self.outFound:setbool(false)
end

-- Controls the unit based on some parameters.
local UnitControlI = instruction("UnitControlI", { "type", "p1", "p2", "p3", "p4", "p5" })

-- Checks is a unit is valid for logic AI control, and returns the controller.
function UnitControlI.checkLogicAI(_exec: LExecutor, unitObj: any, _control: boolean): any
	return if isUnit(unitObj) then notPorted("LogicAI, M11") else nil
end

function UnitControlI.run(_self: any, exec: LExecutor)
	if not exec.privileged and not Vars.state.rules.logicUnitControl then
		return
	end

	--only control standard AI units
	if isUnit(exec.unit:obj()) then
		notPorted("LogicAI, M11")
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
	self.output:setobj(exec.links[self.index:numi() + 1])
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

local best: any = nil

function RadarI.run(self: any, exec: LExecutor)
	local base, output = self.radar:obj(), self.output

	local sortDir = if self.sortOrder:bool() then 1 else -1

	--must be a building or a controllable unit
	if Ranged.instanceOf(base) and (exec.privileged or base.team == exec.team) then
		if LVar.isBuilding(base) and (not base.block.privileged or exec.privileged) then
			local targeted
			--timers update on a fixed 30 tick interval
			if self.timer:get(30) or self.lastSourceBuild ~= base then
				local range = base:range()
				--if any of the targets involve enemies
				local enemy, ally = RadarTarget.enemy, RadarTarget.ally
				local enemies = self.target1 == enemy or self.target2 == enemy or self.target3 == enemy
				local allies = self.target1 == ally or self.target2 == ally or self.target3 == ally

				best = nil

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

				self.lastSourceBuild = base
				targeted = best
				self.lastTarget = targeted
			else
				targeted = self.lastTarget
			end
			output:setobj(targeted)
			return
		elseif UnitControlI.checkLogicAI(exec, base, true) ~= nil then
			return
		end
	end
	output:setobj(nil)
end

function RadarI.find(_self: any, _b: any, _range: number, _sortDir: number, _team: any)
	notPorted("Units.nearby, M9")
end

local SetI = instruction("SetI", { "from", "to" })

function SetI.run(self: any, _exec: LExecutor)
	if not self.to.constant then
		self.to:set(self.from)
	end
end

local OpI = instruction("OpI", { "op", "a", "b", "dest" })

function OpI.run(self: any, _exec: LExecutor)
	local op, a, b, dest = self.op, self.a, self.b, self.dest
	if op == LogicOp.strictEqual then
		local equal = a.isobj == b.isobj
			and (a.isobj and Structs.eq(a.objval, b.objval) or not a.isobj and a.numval == b.numval)
		dest:setnum(if equal then 1 else 0)
	elseif op.unary then
		dest:setnum(op.function1(a:num()))
	elseif op.objFunction2 ~= nil and a.isobj and b.isobj then
		--use object function if both are objects
		dest:setnum(op.objFunction2(a:obj(), b:obj()))
	else
		--otherwise use the numeric function
		dest:setnum(op.function2(a:num(), b:num()))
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
		if exec.textBuffer:length() > 0 then
			notPorted("Fonts.logic, M14")
		end
	else
		local num1, num4 = packSign(self.p1:numi()), packSign(self.p4:numi())
		local xval, yval = packSign(self.x:numi()), packSign(self.y:numi())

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
			DisplayCmd.get(type, xval, yval, num1, packSign(self.p2:numi()), packSign(self.p3:numi()), num4)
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
	build.ipt = math.clamp(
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

function CutsceneI.run(_self: any, _exec: LExecutor)
	if Vars.headless then
		return
	end
	notPorted("the client's camera, M16")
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
		if at(data.players) ~= nil then
			notPorted("Player, M9")
		end
		result:setobj(nil)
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

local SpawnUnitI = instruction("SpawnUnitI", { "type", "x", "y", "rotation", "team", "result", "effect" })

function SpawnUnitI.run(self: any, _exec: LExecutor)
	local type = self.type:obj()
	if self.team:team() ~= nil and isUnitType(type) and not type.internal then
		notPorted("UnitType.spawn, M9")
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
		type = if Obj.instanceOf(item, class("../type/Item")) then from.ammoTypes:get(item) else nil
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
	notPorted("BulletType.create, M8")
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
				Weather.createWeather(weather, 1, WeatherStateComp.fadeTime, Tmp.v1.x, Tmp.v1.y)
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
	local unit, effect = self.unit:obj(), self.effect:obj()
	if isUnit(unit) and Obj.instanceOf(effect, class("../type/StatusEffect")) then
		if self.clear then
			unit:unapply(effect)
		else
			unit:apply(effect, f32(self.duration:numf() * 60))
		end
	end
end

-- Whether the map area is already set to this value. (The renderer's darkness follows the rules by itself.)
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
			LExecutor.setMapArea(x, y, w, h)
		end
	end,
	[LogicRule.ambientLight] = function(rules, value)
		rules.ambientLight:fromDouble(value:num())
	end,
	[LogicRule.unitLight] = function(rules, value)
		rules.unitLight = value:bool()
	end,
	[LogicRule.solarMultiplier] = function(rules, value)
		rules.solarMultiplier = Num.max(value:numf(), 0)
	end,
	[LogicRule.dragMultiplier] = function(rules, value)
		rules.dragMultiplier = Num.max(value:numf(), 0)
	end,
	-- A client's build menu, which upstream rebuilds after a ban or unban, reads the rules itself here.
	[LogicRule.ban] = function(rules, value)
		local cont = value:obj()
		if isBlock(cont) then
			rules.bannedBlocks:add(cont)
		elseif isUnitType(cont) then
			rules.bannedUnits:add(cont)
		end
	end,
	[LogicRule.unban] = function(rules, value)
		local cont = value:obj()
		if isBlock(cont) then
			rules.bannedBlocks:remove(cont)
		elseif isUnitType(cont) then
			rules.bannedUnits:remove(cont)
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
		rules.unitCostMultiplier = Num.max(num, 0)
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
	if self.type ~= MessageType.mission then
		if not Vars.headless then
			notPorted("the client's messages, M16")
		end
		exec.textBuffer:setLength(0)
		return
	end

	local text = UI.formatIcons(exec.textBuffer:toString())
	if string.sub(text, 1, 1) == "@" then
		notPorted("Core.bundle")
	end

	--TODO desync?
	Vars.state.rules.mission = text

	exec.textBuffer:setLength(0)
end

local EffectI = instruction("EffectI", { "type", "x", "y", "rotation", "color", "data" })

function EffectI.run(self: any, _exec: LExecutor)
	-- Effect.create makes nothing on a headless server.
	if self.type ~= nil and not Vars.headless then
		notPorted("EffectState, M14")
	end
end

local ExplosionI =
	instruction("ExplosionI", { "team", "x", "y", "radius", "damage", "air", "ground", "pierce", "effect" })

function ExplosionI.run(self: any, _exec: LExecutor)
	--note that there is a radius cap
	LExecutor.logicExplosion(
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
	_team: any,
	_x: number,
	_y: number,
	_radius: number,
	damage: number,
	_air: boolean,
	_ground: boolean,
	_pierce: boolean,
	_effect: boolean
)
	if damage < 0 then
		return
	end

	notPorted("Damage.damage, M8")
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

--20 syncs per second: 1000 / 20 ms, in ticks
SyncI.syncInterval = 3

function SyncI.run(self: any, exec: LExecutor)
	local variable = self.variable
	if not variable.constant and Time.time - variable.syncTime > SyncI.syncInterval and exec.build ~= nil then
		variable.syncTime = Time.time
	end
end

local ClientDataI = instruction("ClientDataI", { "channel", "value", "reliable" })

function ClientDataI.run(_self: any, _exec: LExecutor) end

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
		LExecutor.setFlag(flag, value)
	end
end

local SpawnWaveI = instruction("SpawnWaveI", { "natural", "x", "y" })

function SpawnWaveI.run(_self: any, _exec: LExecutor)
	notPorted("WaveSpawner, M10")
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

function PlaySoundI.run(_self: any, _exec: LExecutor)
	-- A headless server has no sounds.
	if not Vars.headless then
		notPorted("Sounds, M14")
	end
end

local PlayMusicI = instruction("PlayMusicI", { "name", "interrupt" })

function PlayMusicI.run(_self: any, _exec: LExecutor)
	if not Vars.headless then
		notPorted("SoundControl, M14")
	end
end

local SetMarkerI = instruction("SetMarkerI", { "type", "id", "p1", "p2", "p3" })

function SetMarkerI.run(_self: any, _exec: LExecutor)
	notPorted("MapMarkers, M10")
end

local MakeMarkerI = instruction("MakeMarkerI", { "type", "id", "x", "y", "replace" })

--TODO arbitrary number
MakeMarkerI.maxMarkers = 20000

function MakeMarkerI.run(_self: any, _exec: LExecutor)
	notPorted("MapMarkers, M10")
end

local LocalePrintI = instruction("LocalePrintI", { "name" })

function LocalePrintI.run(self: any, exec: LExecutor)
	if exec.textBuffer:length() >= maxTextBuffer then
		return
	end

	if self.name.isobj then
		notPorted("MapLocales")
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
