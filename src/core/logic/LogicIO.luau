--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/logic/LStatements.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: partial: LogicIO, the class upstream generates from LStatements, driven by a table of fields.

-- Reads and writes statements as program text. Upstream's annotation processor (LogicStatementProcessor) generates
-- LogicIO, two long if chains over the statements LStatements registers, each field in declaration order and a
-- superclass's after its own; here one table of the same statements and fields drives both. read leaves a field the
-- tokens don't reach at its default, and errors where Java's valueOf throws (an unknown enum name, a bad int).
local BlockFlag = require("../world/meta/BlockFlag")
local ConditionOp = require("./ConditionOp")
local ContentType = require("../ctype/ContentType")
local CutsceneAction = require("./CutsceneAction")
local FetchType = require("./FetchType")
local Integer = require("../java/Integer")
local JavaEnum = require("../java/JavaEnum")
local LAccess = require("./LAccess")
local LLocate = require("./LLocate")
local LMarkerControl = require("./LMarkerControl")
local LStatements = require("./LStatements")
local LUnitControl = require("./LUnitControl")
local LogicDisplay = require("../world/blocks/logic/LogicDisplay")
local LogicOp = require("./LogicOp")
local LogicRule = require("./LogicRule")
local MessageType = require("./MessageType")
local QueryShape = require("./QueryShape")
local QueryType = require("./QueryType")
local RadarSort = require("./RadarSort")
local RadarTarget = require("./RadarTarget")
local TileLayer = require("./TileLayer")

type Field = { name: string, read: (string) -> any, write: (any) -> string }
type Registered = { name: string, class: any, fields: { Field } }

-- A field type: how valueOf reads its token, and how StringBuilder.append writes it back.
type Type = { read: (string) -> any, write: (any) -> string }

local string_: Type = {
	read = function(token)
		return token
	end,
	write = function(value)
		return value
	end,
}

local int: Type = {
	read = function(token)
		return Integer.valueOf(token)
	end,
	write = function(value)
		return Integer.toString(value)
	end,
}

-- Boolean.valueOf: "true" in any case is true, and anything else false.
local boolean_: Type = {
	read = function(token)
		return string.lower(token) == "true"
	end,
	write = function(value)
		return tostring(value)
	end,
}

local function enum(values: { any }): Type
	local byName: { [string]: any } = {}
	for _, value in values do
		byName[value.name] = value
	end
	return {
		read = function(token)
			local value = byName[token]
			if value == nil then
				error(`IllegalArgumentException: No enum constant {token}`, 0)
			end
			return value
		end,
		write = function(value)
			return value.name
		end,
	}
end

local blockFlag = enum(BlockFlag.all)
local conditionOp = enum(ConditionOp.all)
local contentType = enum(ContentType.all)
local cutsceneAction = enum(CutsceneAction.all)
local fetchType = enum(FetchType.all)
local graphicsType = enum(LogicDisplay.GraphicsType.all)
local lAccess = enum(LAccess.all)
local lLocate = enum(LLocate.all)
local lMarkerControl = enum(LMarkerControl.all)
local lUnitControl = enum(LUnitControl.all)
local logicOp = enum(LogicOp.all)
local logicRule = enum(LogicRule.all)
local messageType = enum(MessageType.all)
local queryShape = enum(JavaEnum.values(QueryShape))
local queryType = enum({ QueryType.unit, QueryType.building, QueryType.bullet })
local radarSort = enum(RadarSort.all)
local radarTarget = enum(RadarTarget.all)
local tileLayer = enum(TileLayer.all)

local registered: { Registered } = {}
local byName: { [string]: Registered } = {}
local byClass: { [any]: Registered } = {}

local function register(name: string, class: any, ...: any)
	local fields: { Field } = {}
	local args = { ... }
	for i = 1, #args, 2 do
		local kind: Type = args[i + 1]
		table.insert(fields, { name = args[i], read = kind.read, write = kind.write })
	end
	local entry = { name = name, class = class, fields = fields }
	table.insert(registered, entry)
	byName[name] = entry
	byClass[class] = entry
end

register("noop", LStatements.InvalidStatement)
register("read", LStatements.ReadStatement, "output", string_, "target", string_, "address", string_)
register("write", LStatements.WriteStatement, "input", string_, "target", string_, "address", string_)
register(
	"draw",
	LStatements.DrawStatement,
	"type",
	graphicsType,
	"x",
	string_,
	"y",
	string_,
	"p1",
	string_,
	"p2",
	string_,
	"p3",
	string_,
	"p4",
	string_
)
register("print", LStatements.PrintStatement, "value", string_)
register("printchar", LStatements.PrintCharStatement, "value", string_)
register("format", LStatements.FormatStatement, "value", string_)
register("drawflush", LStatements.DrawFlushStatement, "target", string_)
register("printflush", LStatements.PrintFlushStatement, "target", string_)
register("getlink", LStatements.GetLinkStatement, "output", string_, "address", string_)
register(
	"control",
	LStatements.ControlStatement,
	"type",
	lAccess,
	"target",
	string_,
	"p1",
	string_,
	"p2",
	string_,
	"p3",
	string_,
	"p4",
	string_
)
register(
	"radar",
	LStatements.RadarStatement,
	"target1",
	radarTarget,
	"target2",
	radarTarget,
	"target3",
	radarTarget,
	"sort",
	radarSort,
	"radar",
	string_,
	"sortOrder",
	string_,
	"output",
	string_
)
register("sensor", LStatements.SensorStatement, "to", string_, "from", string_, "type", string_)
register("set", LStatements.SetStatement, "to", string_, "from", string_)
register("op", LStatements.OperationStatement, "op", logicOp, "dest", string_, "a", string_, "b", string_)
register(
	"select",
	LStatements.SelectStatement,
	"result",
	string_,
	"op",
	conditionOp,
	"comp0",
	string_,
	"comp1",
	string_,
	"a",
	string_,
	"b",
	string_
)
register("wait", LStatements.WaitStatement, "value", string_)
register("stop", LStatements.StopStatement)
register("lookup", LStatements.LookupStatement, "type", contentType, "result", string_, "id", string_)
register(
	"packcolor",
	LStatements.PackColorStatement,
	"result",
	string_,
	"r",
	string_,
	"g",
	string_,
	"b",
	string_,
	"a",
	string_
)
register(
	"unpackcolor",
	LStatements.UnpackColorStatement,
	"r",
	string_,
	"g",
	string_,
	"b",
	string_,
	"a",
	string_,
	"value",
	string_
)
register("end", LStatements.EndStatement)
register("jump", LStatements.JumpStatement, "destIndex", int, "op", conditionOp, "value", string_, "compare", string_)
register("ubind", LStatements.UnitBindStatement, "type", string_)
register(
	"ucontrol",
	LStatements.UnitControlStatement,
	"type",
	lUnitControl,
	"p1",
	string_,
	"p2",
	string_,
	"p3",
	string_,
	"p4",
	string_,
	"p5",
	string_
)
register(
	"uradar",
	LStatements.UnitRadarStatement,
	"target1",
	radarTarget,
	"target2",
	radarTarget,
	"target3",
	radarTarget,
	"sort",
	radarSort,
	"radar",
	string_,
	"sortOrder",
	string_,
	"output",
	string_
)
register(
	"ulocate",
	LStatements.UnitLocateStatement,
	"locate",
	lLocate,
	"flag",
	blockFlag,
	"enemy",
	string_,
	"ore",
	string_,
	"outX",
	string_,
	"outY",
	string_,
	"outFound",
	string_,
	"outBuild",
	string_
)
register(
	"query",
	LStatements.QueryStatement,
	"shape",
	queryShape,
	"type",
	queryType,
	"team",
	string_,
	"x",
	string_,
	"y",
	string_,
	"w",
	string_,
	"h",
	string_
)
register("getblock", LStatements.GetBlockStatement, "layer", tileLayer, "result", string_, "x", string_, "y", string_)
register(
	"setblock",
	LStatements.SetBlockStatement,
	"layer",
	tileLayer,
	"block",
	string_,
	"x",
	string_,
	"y",
	string_,
	"team",
	string_,
	"rotation",
	string_
)
register(
	"spawn",
	LStatements.SpawnUnitStatement,
	"type",
	string_,
	"x",
	string_,
	"y",
	string_,
	"rotation",
	string_,
	"team",
	string_,
	"result",
	string_,
	"effect",
	string_
)
register(
	"bullet",
	LStatements.SpawnBulletStatement,
	"result",
	string_,
	"from",
	string_,
	"index",
	string_,
	"x",
	string_,
	"y",
	string_,
	"rotation",
	string_,
	"team",
	string_,
	"owner",
	string_,
	"damage",
	string_,
	"velocityScl",
	string_,
	"lifeScl",
	string_,
	"aimX",
	string_,
	"aimY",
	string_
)
register(
	"status",
	LStatements.ApplyStatusStatement,
	"clear",
	boolean_,
	"effect",
	string_,
	"unit",
	string_,
	"duration",
	string_
)
register("weathersense", LStatements.WeatherSenseStatement, "to", string_, "weather", string_)
register("weatherset", LStatements.WeatherSetStatement, "weather", string_, "state", string_)
register("spawnwave", LStatements.SpawnWaveStatement, "x", string_, "y", string_, "natural", string_)
register(
	"setrule",
	LStatements.SetRuleStatement,
	"rule",
	logicRule,
	"value",
	string_,
	"p1",
	string_,
	"p2",
	string_,
	"p3",
	string_,
	"p4",
	string_
)
register("message", LStatements.FlushMessageStatement, "type", messageType, "duration", string_, "outSuccess", string_)
register(
	"cutscene",
	LStatements.CutsceneStatement,
	"action",
	cutsceneAction,
	"p1",
	string_,
	"p2",
	string_,
	"p3",
	string_,
	"p4",
	string_
)
register(
	"effect",
	LStatements.EffectStatement,
	"type",
	string_,
	"x",
	string_,
	"y",
	string_,
	"sizerot",
	string_,
	"color",
	string_,
	"data",
	string_
)
register(
	"explosion",
	LStatements.ExplosionStatement,
	"team",
	string_,
	"x",
	string_,
	"y",
	string_,
	"radius",
	string_,
	"damage",
	string_,
	"air",
	string_,
	"ground",
	string_,
	"pierce",
	string_,
	"effect",
	string_
)
register("setrate", LStatements.SetRateStatement, "amount", string_)
register(
	"fetch",
	LStatements.FetchStatement,
	"type",
	fetchType,
	"result",
	string_,
	"team",
	string_,
	"index",
	string_,
	"extra",
	string_
)
register("sync", LStatements.SyncStatement, "variable", string_)
register("clientdata", LStatements.ClientDataStatement, "channel", string_, "value", string_, "reliable", string_)
register("getflag", LStatements.GetFlagStatement, "result", string_, "flag", string_)
register("setflag", LStatements.SetFlagStatement, "flag", string_, "value", string_)
register("setprop", LStatements.SetPropStatement, "type", string_, "of", string_, "value", string_)
register(
	"playsound",
	LStatements.PlaySoundStatement,
	"positional",
	boolean_,
	"id",
	string_,
	"volume",
	string_,
	"pitch",
	string_,
	"pan",
	string_,
	"x",
	string_,
	"y",
	string_,
	"limit",
	string_
)
register("playmusic", LStatements.PlayMusicStatement, "nameField", string_, "interrupt", string_)
register(
	"setmarker",
	LStatements.SetMarkerStatement,
	"type",
	lMarkerControl,
	"id",
	string_,
	"p1",
	string_,
	"p2",
	string_,
	"p3",
	string_
)
register(
	"makemarker",
	LStatements.MakeMarkerStatement,
	"type",
	string_,
	"id",
	string_,
	"x",
	string_,
	"y",
	string_,
	"replace",
	string_
)
register("localeprint", LStatements.LocalePrintStatement, "value", string_)

local LogicIO = {}

-- A maker of each registered statement, in upstream's order.
LogicIO.allStatements = {} :: { () -> any }
for _, entry in registered do
	table.insert(LogicIO.allStatements, entry.class.new)
end
table.freeze(LogicIO.allStatements)

-- Appends the statement's text to a StringBuilder: its name and each field, or nothing for a class not registered.
function LogicIO.write(obj: any, out: any)
	local entry = byClass[getmetatable(obj)]
	if entry == nil then
		return
	end
	out:append(entry.name)
	for _, field in entry.fields do
		out:append(" ")
		out:append(field.write(obj[field.name]))
	end
end

-- The statement the first `length` tokens give, or nil when no statement has the first one's name.
function LogicIO.read(tokens: { string }, length: number): any
	local entry = byName[tokens[1]]
	if entry == nil then
		return nil
	end
	local result = entry.class.new()
	for i, field in entry.fields do
		if length > i then
			result[field.name] = field.read(tokens[i + 1])
		end
	end
	result:afterRead()
	return result
end

return table.freeze(LogicIO)
