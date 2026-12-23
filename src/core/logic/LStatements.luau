--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/logic/LStatements.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: partial: every statement but its editor UI.

-- The statements of the logic language: each one's fields, as the program text gives them, and the instruction it
-- builds. LogicIO reads and writes them by the names they are registered under.
--
-- The translation: a statement's class is a subclass table of LStatement with upstream's name in simpleName, and
-- new() sets the fields, in upstream's order. build(LAssembler) keeps its name.
--
-- Partial (port/status.json): build(Table), LStatement's buildTable, and with it every method and field that only the
-- editor uses (rebuild, stype, the element a jump points at) come with the logic editor's UI (M16), erroring until
-- then.
local BlockFlag = require("../world/meta/BlockFlag")
local ConditionOp = require("./ConditionOp")
local ContentType = require("../ctype/ContentType")
local CutsceneAction = require("./CutsceneAction")
local FetchType = require("./FetchType")
local LAccess = require("./LAccess")
local LCategory = require("./LCategory")
local LExecutor = require("./LExecutor")
local LLocate = require("./LLocate")
local LMarkerControl = require("./LMarkerControl")
local LStatement = require("./LStatement")
local LUnitControl = require("./LUnitControl")
local LogicDisplay = require("../world/blocks/logic/LogicDisplay")
local LogicFx = require("./LogicFx")
local LogicOp = require("./LogicOp")
local LogicRule = require("./LogicRule")
local MessageType = require("./MessageType")
local QueryShape = require("./QueryShape")
local QueryType = require("./QueryType")
local RadarSort = require("./RadarSort")
local RadarTarget = require("./RadarTarget")
local TileLayer = require("./TileLayer")
local Vars = require("../Vars")

local GraphicsType = LogicDisplay.GraphicsType

local LStatements = {}

export type Statement = any

-- A statement class, its metatable its parent class.
local function statement(simpleName: string, parent: any): any
	local class: any = setmetatable({ simpleName = simpleName }, parent)
	class.__index = class
	LStatements[simpleName] = class
	return class
end

local function privileged(_self: Statement): boolean
	return true
end

-- Broken upstream, so it is not registered.
local CommentStatement = statement("CommentStatement", LStatement)

function CommentStatement.new(): Statement
	local self: any = setmetatable({}, CommentStatement)
	self.comment = ""
	return self
end

function CommentStatement.build(_self: Statement, _builder: any): any
	return nil
end

-- `noop`
local InvalidStatement = statement("InvalidStatement", LStatement)

function InvalidStatement.new(): Statement
	local self: any = setmetatable({}, InvalidStatement)
	return self
end

function InvalidStatement.build(_self: Statement, _builder: any): any
	return LExecutor.NoopI.new()
end

-- `read`
local ReadStatement = statement("ReadStatement", LStatement)

function ReadStatement.new(): Statement
	local self: any = setmetatable({}, ReadStatement)
	self.output = "result"
	self.target = "cell1"
	self.address = "0"
	return self
end

function ReadStatement.build(self: Statement, builder: any): any
	return LExecutor.ReadI.new(builder:var(self.target), builder:var(self.address), builder:var(self.output))
end

function ReadStatement.category(_self: Statement): any
	return LCategory.io
end

-- `write`
local WriteStatement = statement("WriteStatement", LStatement)

function WriteStatement.new(): Statement
	local self: any = setmetatable({}, WriteStatement)
	self.input = "result"
	self.target = "cell1"
	self.address = "0"
	return self
end

function WriteStatement.build(self: Statement, builder: any): any
	return LExecutor.WriteI.new(builder:var(self.target), builder:var(self.address), builder:var(self.input))
end

function WriteStatement.category(_self: Statement): any
	return LCategory.io
end

-- `draw`
local DrawStatement = statement("DrawStatement", LStatement)

function DrawStatement.new(): Statement
	local self: any = setmetatable({}, DrawStatement)
	self.type = GraphicsType.clear
	self.x = "0"
	self.y = "0"
	self.p1 = "0"
	self.p2 = "0"
	self.p3 = "0"
	self.p4 = "0"
	return self
end

function DrawStatement.build(self: Statement, builder: any): any
	return LExecutor.DrawI.new(
		self.type.ordinal,
		builder:var(self.x),
		builder:var(self.y),
		builder:var(self.p1),
		builder:var(self.p2),
		builder:var(self.p3),
		builder:var(self.p4)
	)
end

function DrawStatement.afterRead(self: Statement)
	--0 constant alpha for colors is not allowed
	if self.type == GraphicsType.color and self.p2 == "0" then
		self.p2 = "255"
	end

	if self.type == GraphicsType.print and LStatement.nameToAlign:get(self.p1) ~= nil then
		self.p1 = "@" .. self.p1
	end
end

function DrawStatement.category(_self: Statement): any
	return LCategory.io
end

-- `print`
local PrintStatement = statement("PrintStatement", LStatement)

function PrintStatement.new(): Statement
	local self: any = setmetatable({}, PrintStatement)
	self.value = '"frog"'
	return self
end

function PrintStatement.build(self: Statement, builder: any): any
	return LExecutor.PrintI.new(builder:var(self.value))
end

function PrintStatement.category(_self: Statement): any
	return LCategory.io
end

-- `printchar`
local PrintCharStatement = statement("PrintCharStatement", LStatement)

function PrintCharStatement.new(): Statement
	local self: any = setmetatable({}, PrintCharStatement)
	self.value = "65"
	return self
end

function PrintCharStatement.build(self: Statement, builder: any): any
	return LExecutor.PrintCharI.new(builder:var(self.value))
end

function PrintCharStatement.category(_self: Statement): any
	return LCategory.io
end

-- `format`
local FormatStatement = statement("FormatStatement", LStatement)

function FormatStatement.new(): Statement
	local self: any = setmetatable({}, FormatStatement)
	self.value = '"frog"'
	return self
end

function FormatStatement.build(self: Statement, builder: any): any
	return LExecutor.FormatI.new(builder:var(self.value))
end

function FormatStatement.category(_self: Statement): any
	return LCategory.io
end

-- `drawflush`
local DrawFlushStatement = statement("DrawFlushStatement", LStatement)

function DrawFlushStatement.new(): Statement
	local self: any = setmetatable({}, DrawFlushStatement)
	self.target = "display1"
	return self
end

function DrawFlushStatement.build(self: Statement, builder: any): any
	return LExecutor.DrawFlushI.new(builder:var(self.target))
end

function DrawFlushStatement.category(_self: Statement): any
	return LCategory.block
end

-- `printflush`
local PrintFlushStatement = statement("PrintFlushStatement", LStatement)

function PrintFlushStatement.new(): Statement
	local self: any = setmetatable({}, PrintFlushStatement)
	self.target = "message1"
	return self
end

function PrintFlushStatement.build(self: Statement, builder: any): any
	return LExecutor.PrintFlushI.new(builder:var(self.target))
end

function PrintFlushStatement.category(_self: Statement): any
	return LCategory.block
end

-- `getlink`
local GetLinkStatement = statement("GetLinkStatement", LStatement)

function GetLinkStatement.new(): Statement
	local self: any = setmetatable({}, GetLinkStatement)
	self.output = "result"
	self.address = "0"
	return self
end

function GetLinkStatement.build(self: Statement, builder: any): any
	return LExecutor.GetLinkI.new(builder:var(self.output), builder:var(self.address))
end

function GetLinkStatement.category(_self: Statement): any
	return LCategory.block
end

-- `control`
local ControlStatement = statement("ControlStatement", LStatement)

function ControlStatement.new(): Statement
	local self: any = setmetatable({}, ControlStatement)
	self.type = LAccess.enabled
	self.target = "block1"
	self.p1 = "0"
	self.p2 = "0"
	self.p3 = "0"
	self.p4 = "0"
	return self
end

function ControlStatement.build(self: Statement, builder: any): any
	return LExecutor.ControlI.new(
		self.type,
		builder:var(self.target),
		builder:var(self.p1),
		builder:var(self.p2),
		builder:var(self.p3),
		builder:var(self.p4)
	)
end

function ControlStatement.category(_self: Statement): any
	return LCategory.block
end

-- `radar`
local RadarStatement = statement("RadarStatement", LStatement)

function RadarStatement.new(): Statement
	local self: any = setmetatable({}, RadarStatement)
	self.target1 = RadarTarget.enemy
	self.target2 = RadarTarget.any
	self.target3 = RadarTarget.any
	self.sort = RadarSort.distance
	self.radar = "turret1"
	self.sortOrder = "1"
	self.output = "result"
	return self
end

function RadarStatement.build(self: Statement, builder: any): any
	return LExecutor.RadarI.new(
		self.target1,
		self.target2,
		self.target3,
		self.sort,
		builder:var(self.radar),
		builder:var(self.sortOrder),
		builder:var(self.output)
	)
end

function RadarStatement.buildFrom(_self: Statement): boolean
	return true
end

function RadarStatement.category(_self: Statement): any
	return LCategory.block
end

-- `sensor`
local SensorStatement = statement("SensorStatement", LStatement)

function SensorStatement.new(): Statement
	local self: any = setmetatable({}, SensorStatement)
	self.to = "result"
	self.from = "block1"
	self.type = "@copper"
	return self
end

function SensorStatement.build(self: Statement, builder: any): any
	return LExecutor.SenseI.new(builder:var(self.from), builder:var(self.to), builder:var(self.type))
end

function SensorStatement.category(_self: Statement): any
	return LCategory.block
end

-- `set`
local SetStatement = statement("SetStatement", LStatement)

function SetStatement.new(): Statement
	local self: any = setmetatable({}, SetStatement)
	self.to = "result"
	self.from = "0"
	return self
end

function SetStatement.build(self: Statement, builder: any): any
	return LExecutor.SetI.new(builder:var(self.from), builder:var(self.to))
end

function SetStatement.category(_self: Statement): any
	return LCategory.operation
end

-- `op`
local OperationStatement = statement("OperationStatement", LStatement)

function OperationStatement.new(): Statement
	local self: any = setmetatable({}, OperationStatement)
	self.op = LogicOp.add
	self.dest = "result"
	self.a = "a"
	self.b = "b"
	return self
end

function OperationStatement.build(self: Statement, builder: any): any
	return LExecutor.OpI.new(self.op, builder:var(self.a), builder:var(self.b), builder:var(self.dest))
end

function OperationStatement.category(_self: Statement): any
	return LCategory.operation
end

-- `select`
local SelectStatement = statement("SelectStatement", LStatement)

function SelectStatement.new(): Statement
	local self: any = setmetatable({}, SelectStatement)
	self.result = "result"
	self.op = ConditionOp.notEqual
	self.comp0 = "x"
	self.comp1 = "false"
	self.a = "a"
	self.b = "b"
	return self
end

function SelectStatement.build(self: Statement, builder: any): any
	return LExecutor.SelectI.new(
		self.op,
		builder:var(self.result),
		builder:var(self.comp0),
		builder:var(self.comp1),
		builder:var(self.a),
		builder:var(self.b)
	)
end

function SelectStatement.category(_self: Statement): any
	return LCategory.operation
end

-- `wait`
local WaitStatement = statement("WaitStatement", LStatement)

function WaitStatement.new(): Statement
	local self: any = setmetatable({}, WaitStatement)
	self.value = "0.5"
	return self
end

function WaitStatement.build(self: Statement, builder: any): any
	return LExecutor.WaitI.new(builder:var(self.value))
end

function WaitStatement.category(_self: Statement): any
	return LCategory.control
end

-- `stop`
local StopStatement = statement("StopStatement", LStatement)

function StopStatement.new(): Statement
	local self: any = setmetatable({}, StopStatement)
	return self
end

function StopStatement.build(_self: Statement, _builder: any): any
	return LExecutor.StopI.new()
end

function StopStatement.category(_self: Statement): any
	return LCategory.control
end

-- `lookup`
local LookupStatement = statement("LookupStatement", LStatement)

function LookupStatement.new(): Statement
	local self: any = setmetatable({}, LookupStatement)
	self.type = ContentType.item
	self.result = "result"
	self.id = "0"
	return self
end

function LookupStatement.build(self: Statement, builder: any): any
	return LExecutor.LookupI.new(builder:var(self.result), builder:var(self.id), self.type)
end

function LookupStatement.category(_self: Statement): any
	return LCategory.operation
end

-- `packcolor`
local PackColorStatement = statement("PackColorStatement", LStatement)

function PackColorStatement.new(): Statement
	local self: any = setmetatable({}, PackColorStatement)
	self.result = "result"
	self.r = "1"
	self.g = "0"
	self.b = "0"
	self.a = "1"
	return self
end

function PackColorStatement.build(self: Statement, builder: any): any
	return LExecutor.PackColorI.new(
		builder:var(self.result),
		builder:var(self.r),
		builder:var(self.g),
		builder:var(self.b),
		builder:var(self.a)
	)
end

function PackColorStatement.category(_self: Statement): any
	return LCategory.operation
end

-- `unpackcolor`
local UnpackColorStatement = statement("UnpackColorStatement", LStatement)

function UnpackColorStatement.new(): Statement
	local self: any = setmetatable({}, UnpackColorStatement)
	self.r = "r"
	self.g = "g"
	self.b = "b"
	self.a = "a"
	self.value = "color"
	return self
end

function UnpackColorStatement.build(self: Statement, builder: any): any
	return LExecutor.UnpackColorI.new(
		builder:var(self.r),
		builder:var(self.g),
		builder:var(self.b),
		builder:var(self.a),
		builder:var(self.value)
	)
end

function UnpackColorStatement.category(_self: Statement): any
	return LCategory.operation
end

-- `end`
local EndStatement = statement("EndStatement", LStatement)

function EndStatement.new(): Statement
	local self: any = setmetatable({}, EndStatement)
	return self
end

function EndStatement.build(_self: Statement, _builder: any): any
	return LExecutor.EndI.new()
end

function EndStatement.category(_self: Statement): any
	return LCategory.control
end

-- `jump`
local JumpStatement = statement("JumpStatement", LStatement)

function JumpStatement.new(): Statement
	local self: any = setmetatable({}, JumpStatement)
	self.destIndex = 0
	self.op = ConditionOp.notEqual
	self.value = "x"
	self.compare = "false"
	return self
end

function JumpStatement.build(self: Statement, builder: any): any
	return LExecutor.JumpI.new(self.op, builder:var(self.value), builder:var(self.compare), self.destIndex)
end

function JumpStatement.useWrapping(_self: Statement): boolean
	return false
end

function JumpStatement.category(_self: Statement): any
	return LCategory.control
end

-- `ubind`
local UnitBindStatement = statement("UnitBindStatement", LStatement)

function UnitBindStatement.new(): Statement
	local self: any = setmetatable({}, UnitBindStatement)
	self.type = "@poly"
	return self
end

function UnitBindStatement.build(self: Statement, builder: any): any
	return LExecutor.UnitBindI.new(builder:var(self.type))
end

function UnitBindStatement.category(_self: Statement): any
	return LCategory.unit
end

-- `ucontrol`
local UnitControlStatement = statement("UnitControlStatement", LStatement)

function UnitControlStatement.new(): Statement
	local self: any = setmetatable({}, UnitControlStatement)
	self.type = LUnitControl.move
	self.p1 = "0"
	self.p2 = "0"
	self.p3 = "0"
	self.p4 = "0"
	self.p5 = "0"
	return self
end

function UnitControlStatement.build(self: Statement, builder: any): any
	return LExecutor.UnitControlI.new(
		self.type,
		builder:var(self.p1),
		builder:var(self.p2),
		builder:var(self.p3),
		builder:var(self.p4),
		builder:var(self.p5)
	)
end

function UnitControlStatement.category(_self: Statement): any
	return LCategory.unit
end

-- `uradar`
local UnitRadarStatement = statement("UnitRadarStatement", RadarStatement)

function UnitRadarStatement.new(): Statement
	local self: any = setmetatable({}, UnitRadarStatement)
	self.target1 = RadarTarget.enemy
	self.target2 = RadarTarget.any
	self.target3 = RadarTarget.any
	self.sort = RadarSort.distance
	self.radar = "turret1"
	self.sortOrder = "1"
	self.output = "result"
	self.radar = "0"
	return self
end

function UnitRadarStatement.build(self: Statement, builder: any): any
	return LExecutor.RadarI.new(
		self.target1,
		self.target2,
		self.target3,
		self.sort,
		builder:var("@unit"),
		builder:var(self.sortOrder),
		builder:var(self.output)
	)
end

function UnitRadarStatement.buildFrom(_self: Statement): boolean
	return false
end

function UnitRadarStatement.category(_self: Statement): any
	return LCategory.unit
end

-- `ulocate`
local UnitLocateStatement = statement("UnitLocateStatement", LStatement)

function UnitLocateStatement.new(): Statement
	local self: any = setmetatable({}, UnitLocateStatement)
	self.locate = LLocate.building
	self.flag = BlockFlag.core
	self.enemy = "true"
	self.ore = "@copper"
	self.outX = "outx"
	self.outY = "outy"
	self.outFound = "found"
	self.outBuild = "building"
	return self
end

function UnitLocateStatement.build(self: Statement, builder: any): any
	return LExecutor.UnitLocateI.new(
		self.locate,
		self.flag,
		builder:var(self.enemy),
		builder:var(self.ore),
		builder:var(self.outX),
		builder:var(self.outY),
		builder:var(self.outFound),
		builder:var(self.outBuild)
	)
end

function UnitLocateStatement.category(_self: Statement): any
	return LCategory.unit
end

-- `query`
local QueryStatement = statement("QueryStatement", LStatement)

function QueryStatement.new(): Statement
	local self: any = setmetatable({}, QueryStatement)
	self.shape = QueryShape.circle
	self.type = QueryType.unit
	self.team = "null"
	self.x = "0"
	self.y = "0"
	self.w = "10"
	self.h = "10"
	return self
end

function QueryStatement.build(self: Statement, builder: any): any
	return LExecutor.QueryI.new(
		self.shape,
		self.type,
		builder:var(self.team),
		builder:var(self.x),
		builder:var(self.y),
		builder:var(self.w),
		builder:var(self.h)
	)
end

QueryStatement.privileged = privileged

function QueryStatement.category(_self: Statement): any
	return LCategory.world
end

-- `getblock`
local GetBlockStatement = statement("GetBlockStatement", LStatement)

function GetBlockStatement.new(): Statement
	local self: any = setmetatable({}, GetBlockStatement)
	self.layer = TileLayer.block
	self.result = "result"
	self.x = "0"
	self.y = "0"
	return self
end

function GetBlockStatement.build(self: Statement, builder: any): any
	return LExecutor.GetBlockI.new(builder:var(self.x), builder:var(self.y), builder:var(self.result), self.layer)
end

GetBlockStatement.privileged = privileged

function GetBlockStatement.category(_self: Statement): any
	return LCategory.world
end

-- `setblock`
local SetBlockStatement = statement("SetBlockStatement", LStatement)

function SetBlockStatement.new(): Statement
	local self: any = setmetatable({}, SetBlockStatement)
	self.layer = TileLayer.block
	self.block = "@air"
	self.x = "0"
	self.y = "0"
	self.team = "@derelict"
	self.rotation = "0"
	return self
end

function SetBlockStatement.build(self: Statement, builder: any): any
	return LExecutor.SetBlockI.new(
		builder:var(self.x),
		builder:var(self.y),
		builder:var(self.block),
		builder:var(self.team),
		builder:var(self.rotation),
		self.layer
	)
end

SetBlockStatement.privileged = privileged

function SetBlockStatement.category(_self: Statement): any
	return LCategory.world
end

-- `spawn`
local SpawnUnitStatement = statement("SpawnUnitStatement", LStatement)

function SpawnUnitStatement.new(): Statement
	local self: any = setmetatable({}, SpawnUnitStatement)
	self.type = "@dagger"
	self.x = "10"
	self.y = "10"
	self.rotation = "90"
	self.team = "@sharded"
	self.result = "result"
	self.effect = "true"
	return self
end

function SpawnUnitStatement.build(self: Statement, builder: any): any
	return LExecutor.SpawnUnitI.new(
		builder:var(self.type),
		builder:var(self.x),
		builder:var(self.y),
		builder:var(self.rotation),
		builder:var(self.team),
		builder:var(self.result),
		builder:var(self.effect)
	)
end

SpawnUnitStatement.privileged = privileged

function SpawnUnitStatement.category(_self: Statement): any
	return LCategory.world
end

-- `bullet`
local SpawnBulletStatement = statement("SpawnBulletStatement", LStatement)

function SpawnBulletStatement.new(): Statement
	local self: any = setmetatable({}, SpawnBulletStatement)
	self.result = "result"
	self.from = "@dagger"
	self.index = "0"
	self.x = "x"
	self.y = "y"
	self.rotation = "angle"
	self.team = "null"
	self.owner = "null"
	self.damage = "-1"
	self.velocityScl = "1"
	self.lifeScl = "1"
	self.aimX = "-1"
	self.aimY = "-1"
	return self
end

function SpawnBulletStatement.build(self: Statement, builder: any): any
	return LExecutor.SpawnBulletI.new(
		builder:var(self.result),
		builder:var(self.from),
		builder:var(self.index),
		builder:var(self.x),
		builder:var(self.y),
		builder:var(self.rotation),
		builder:var(self.team),
		builder:var(self.owner),
		builder:var(self.damage),
		builder:var(self.velocityScl),
		builder:var(self.lifeScl),
		builder:var(self.aimX),
		builder:var(self.aimY)
	)
end

SpawnBulletStatement.privileged = privileged

function SpawnBulletStatement.category(_self: Statement): any
	return LCategory.world
end

-- `status`
local ApplyStatusStatement = statement("ApplyStatusStatement", LStatement)

function ApplyStatusStatement.new(): Statement
	local self: any = setmetatable({}, ApplyStatusStatement)
	self.clear = false
	self.effect = "@status-wet"
	self.unit = "unit"
	self.duration = "10"
	return self
end

function ApplyStatusStatement.build(self: Statement, builder: any): any
	return LExecutor.ApplyEffectI.new(
		self.clear,
		builder:var(self.effect),
		builder:var(self.unit),
		builder:var(self.duration)
	)
end

ApplyStatusStatement.privileged = privileged

function ApplyStatusStatement.category(_self: Statement): any
	return LCategory.world
end

-- `weathersense`
local WeatherSenseStatement = statement("WeatherSenseStatement", LStatement)

function WeatherSenseStatement.new(): Statement
	local self: any = setmetatable({}, WeatherSenseStatement)
	self.to = "result"
	self.weather = "@rain"
	return self
end

function WeatherSenseStatement.build(self: Statement, builder: any): any
	return LExecutor.SenseWeatherI.new(builder:var(self.weather), builder:var(self.to))
end

WeatherSenseStatement.privileged = privileged

function WeatherSenseStatement.category(_self: Statement): any
	return LCategory.world
end

-- `weatherset`
local WeatherSetStatement = statement("WeatherSetStatement", LStatement)

function WeatherSetStatement.new(): Statement
	local self: any = setmetatable({}, WeatherSetStatement)
	self.weather = "@rain"
	self.state = "true"
	return self
end

function WeatherSetStatement.build(self: Statement, builder: any): any
	return LExecutor.SetWeatherI.new(builder:var(self.weather), builder:var(self.state))
end

WeatherSetStatement.privileged = privileged

function WeatherSetStatement.category(_self: Statement): any
	return LCategory.world
end

-- `spawnwave`
local SpawnWaveStatement = statement("SpawnWaveStatement", LStatement)

function SpawnWaveStatement.new(): Statement
	local self: any = setmetatable({}, SpawnWaveStatement)
	self.x = "10"
	self.y = "10"
	self.natural = "false"
	return self
end

function SpawnWaveStatement.build(self: Statement, builder: any): any
	return LExecutor.SpawnWaveI.new(builder:var(self.natural), builder:var(self.x), builder:var(self.y))
end

SpawnWaveStatement.privileged = privileged

function SpawnWaveStatement.category(_self: Statement): any
	return LCategory.world
end

-- `setrule`
local SetRuleStatement = statement("SetRuleStatement", LStatement)

function SetRuleStatement.new(): Statement
	local self: any = setmetatable({}, SetRuleStatement)
	self.rule = LogicRule.waveSpacing
	self.value = "10"
	self.p1 = "0"
	self.p2 = "0"
	self.p3 = "100"
	self.p4 = "100"
	return self
end

function SetRuleStatement.build(self: Statement, builder: any): any
	return LExecutor.SetRuleI.new(
		self.rule,
		builder:var(self.value),
		builder:var(self.p1),
		builder:var(self.p2),
		builder:var(self.p3),
		builder:var(self.p4)
	)
end

SetRuleStatement.privileged = privileged

function SetRuleStatement.category(_self: Statement): any
	return LCategory.world
end

-- `message`
local FlushMessageStatement = statement("FlushMessageStatement", LStatement)

function FlushMessageStatement.new(): Statement
	local self: any = setmetatable({}, FlushMessageStatement)
	self.type = MessageType.announce
	self.duration = "3"
	self.outSuccess = "@wait"
	return self
end

function FlushMessageStatement.build(self: Statement, builder: any): any
	return LExecutor.FlushMessageI.new(self.type, builder:var(self.duration), builder:var(self.outSuccess))
end

FlushMessageStatement.privileged = privileged

function FlushMessageStatement.category(_self: Statement): any
	return LCategory.world
end

-- `cutscene`
local CutsceneStatement = statement("CutsceneStatement", LStatement)

function CutsceneStatement.new(): Statement
	local self: any = setmetatable({}, CutsceneStatement)
	self.action = CutsceneAction.pan
	self.p1 = "100"
	self.p2 = "100"
	self.p3 = "0.06"
	self.p4 = "0"
	return self
end

function CutsceneStatement.build(self: Statement, builder: any): any
	return LExecutor.CutsceneI.new(
		self.action,
		builder:var(self.p1),
		builder:var(self.p2),
		builder:var(self.p3),
		builder:var(self.p4)
	)
end

CutsceneStatement.privileged = privileged

function CutsceneStatement.category(_self: Statement): any
	return LCategory.world
end

-- `effect`
local EffectStatement = statement("EffectStatement", LStatement)

function EffectStatement.new(): Statement
	local self: any = setmetatable({}, EffectStatement)
	self.type = "warn"
	self.x = "0"
	self.y = "0"
	self.sizerot = "2"
	self.color = "%ffaaff"
	self.data = ""
	return self
end

function EffectStatement.build(self: Statement, builder: any): any
	return LExecutor.EffectI.new(
		LogicFx.get(self.type),
		builder:var(self.x),
		builder:var(self.y),
		builder:var(self.sizerot),
		builder:var(self.color),
		builder:var(self.data)
	)
end

EffectStatement.privileged = privileged

function EffectStatement.category(_self: Statement): any
	return LCategory.world
end

-- `explosion`
local ExplosionStatement = statement("ExplosionStatement", LStatement)

function ExplosionStatement.new(): Statement
	local self: any = setmetatable({}, ExplosionStatement)
	self.team = "@crux"
	self.x = "0"
	self.y = "0"
	self.radius = "5"
	self.damage = "50"
	self.air = "true"
	self.ground = "true"
	self.pierce = "false"
	self.effect = "true"
	return self
end

function ExplosionStatement.build(self: Statement, builder: any): any
	return LExecutor.ExplosionI.new(
		builder:var(self.team),
		builder:var(self.x),
		builder:var(self.y),
		builder:var(self.radius),
		builder:var(self.damage),
		builder:var(self.air),
		builder:var(self.ground),
		builder:var(self.pierce),
		builder:var(self.effect)
	)
end

ExplosionStatement.privileged = privileged

function ExplosionStatement.category(_self: Statement): any
	return LCategory.world
end

-- `setrate`
local SetRateStatement = statement("SetRateStatement", LStatement)

function SetRateStatement.new(): Statement
	local self: any = setmetatable({}, SetRateStatement)
	self.amount = "10"
	return self
end

function SetRateStatement.build(self: Statement, builder: any): any
	return LExecutor.SetRateI.new(builder:var(self.amount))
end

function SetRateStatement.category(_self: Statement): any
	return LCategory.control
end

-- `fetch`
local FetchStatement = statement("FetchStatement", LStatement)

function FetchStatement.new(): Statement
	local self: any = setmetatable({}, FetchStatement)
	self.type = FetchType.unit
	self.result = "result"
	self.team = "@sharded"
	self.index = "0"
	self.extra = "@conveyor"
	return self
end

function FetchStatement.build(self: Statement, builder: any): any
	return LExecutor.FetchI.new(
		self.type,
		builder:var(self.result),
		builder:var(self.team),
		builder:var(self.extra),
		builder:var(self.index)
	)
end

FetchStatement.privileged = privileged

function FetchStatement.category(_self: Statement): any
	return LCategory.world
end

-- `sync`
local SyncStatement = statement("SyncStatement", LStatement)

function SyncStatement.new(): Statement
	local self: any = setmetatable({}, SyncStatement)
	self.variable = "var"
	return self
end

function SyncStatement.build(self: Statement, builder: any): any
	return LExecutor.SyncI.new(builder:var(self.variable))
end

SyncStatement.privileged = privileged

function SyncStatement.category(_self: Statement): any
	return LCategory.world
end

-- `clientdata`
local ClientDataStatement = statement("ClientDataStatement", LStatement)

function ClientDataStatement.new(): Statement
	local self: any = setmetatable({}, ClientDataStatement)
	self.channel = '"frog"'
	self.value = '"bar"'
	self.reliable = "0"
	return self
end

function ClientDataStatement.build(self: Statement, builder: any): any
	if not Vars.state.rules.allowLogicData then
		return nil
	end

	return LExecutor.ClientDataI.new(builder:var(self.channel), builder:var(self.value), builder:var(self.reliable))
end

function ClientDataStatement.hidden(_self: Statement): boolean
	return true
end

ClientDataStatement.privileged = privileged

function ClientDataStatement.category(_self: Statement): any
	return LCategory.world
end

-- `getflag`
local GetFlagStatement = statement("GetFlagStatement", LStatement)

function GetFlagStatement.new(): Statement
	local self: any = setmetatable({}, GetFlagStatement)
	self.result = "result"
	self.flag = '"flag"'
	return self
end

function GetFlagStatement.build(self: Statement, builder: any): any
	return LExecutor.GetFlagI.new(builder:var(self.result), builder:var(self.flag))
end

GetFlagStatement.privileged = privileged

function GetFlagStatement.category(_self: Statement): any
	return LCategory.world
end

-- `setflag`
local SetFlagStatement = statement("SetFlagStatement", LStatement)

function SetFlagStatement.new(): Statement
	local self: any = setmetatable({}, SetFlagStatement)
	self.flag = '"flag"'
	self.value = "true"
	return self
end

function SetFlagStatement.build(self: Statement, builder: any): any
	return LExecutor.SetFlagI.new(builder:var(self.flag), builder:var(self.value))
end

SetFlagStatement.privileged = privileged

function SetFlagStatement.category(_self: Statement): any
	return LCategory.world
end

-- `setprop`
local SetPropStatement = statement("SetPropStatement", LStatement)

function SetPropStatement.new(): Statement
	local self: any = setmetatable({}, SetPropStatement)
	self.type = "@copper"
	self.of = "block1"
	self.value = "0"
	return self
end

function SetPropStatement.build(self: Statement, builder: any): any
	return LExecutor.SetPropI.new(builder:var(self.type), builder:var(self.of), builder:var(self.value))
end

SetPropStatement.privileged = privileged

function SetPropStatement.category(_self: Statement): any
	return LCategory.world
end

-- `playsound`
local PlaySoundStatement = statement("PlaySoundStatement", LStatement)

function PlaySoundStatement.new(): Statement
	local self: any = setmetatable({}, PlaySoundStatement)
	self.positional = false
	self.id = "@sfx-shoot"
	self.volume = "1"
	self.pitch = "1"
	self.pan = "0"
	self.x = "@thisx"
	self.y = "@thisy"
	self.limit = "true"
	return self
end

function PlaySoundStatement.build(self: Statement, builder: any): any
	return LExecutor.PlaySoundI.new(
		self.positional,
		builder:var(self.id),
		builder:var(self.volume),
		builder:var(self.pitch),
		builder:var(self.pan),
		builder:var(self.x),
		builder:var(self.y),
		builder:var(self.limit)
	)
end

PlaySoundStatement.privileged = privileged

function PlaySoundStatement.category(_self: Statement): any
	return LCategory.world
end

-- `playmusic`
local PlayMusicStatement = statement("PlayMusicStatement", LStatement)

function PlayMusicStatement.new(): Statement
	local self: any = setmetatable({}, PlayMusicStatement)
	self.name = '"game1"'
	self.interrupt = "true"
	return self
end

function PlayMusicStatement.build(self: Statement, builder: any): any
	return LExecutor.PlayMusicI.new(builder:var(self.name), builder:var(self.interrupt))
end

PlayMusicStatement.privileged = privileged

function PlayMusicStatement.category(_self: Statement): any
	return LCategory.world
end

-- `setmarker`
local SetMarkerStatement = statement("SetMarkerStatement", LStatement)

function SetMarkerStatement.new(): Statement
	local self: any = setmetatable({}, SetMarkerStatement)
	self.type = LMarkerControl.pos
	self.id = "0"
	self.p1 = "0"
	self.p2 = "0"
	self.p3 = "0"
	return self
end

function SetMarkerStatement.build(self: Statement, builder: any): any
	return LExecutor.SetMarkerI.new(
		self.type,
		builder:var(self.id),
		builder:var(self.p1),
		builder:var(self.p2),
		builder:var(self.p3)
	)
end

SetMarkerStatement.privileged = privileged

function SetMarkerStatement.category(_self: Statement): any
	return LCategory.world
end

-- `makemarker`
local MakeMarkerStatement = statement("MakeMarkerStatement", LStatement)

function MakeMarkerStatement.new(): Statement
	local self: any = setmetatable({}, MakeMarkerStatement)
	self.type = "shape"
	self.id = "0"
	self.x = "0"
	self.y = "0"
	self.replace = "true"
	return self
end

function MakeMarkerStatement.build(self: Statement, builder: any): any
	return LExecutor.MakeMarkerI.new(
		self.type,
		builder:var(self.id),
		builder:var(self.x),
		builder:var(self.y),
		builder:var(self.replace)
	)
end

MakeMarkerStatement.privileged = privileged

function MakeMarkerStatement.category(_self: Statement): any
	return LCategory.world
end

-- `localeprint`
local LocalePrintStatement = statement("LocalePrintStatement", LStatement)

function LocalePrintStatement.new(): Statement
	local self: any = setmetatable({}, LocalePrintStatement)
	self.value = '"name"'
	return self
end

function LocalePrintStatement.build(self: Statement, builder: any): any
	return LExecutor.LocalePrintI.new(builder:var(self.value))
end

LocalePrintStatement.privileged = privileged

function LocalePrintStatement.category(_self: Statement): any
	return LCategory.world
end

return LStatements
