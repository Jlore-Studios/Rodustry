--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/logic/LStatements.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: what the build(Table) methods repeat is shared.

-- The statements of the logic language: each one's fields, as the program text gives them, and the instruction it
-- builds. LogicIO reads and writes them by the names they are registered under.
--
-- The translation: a statement's class is a subclass table of LStatement with upstream's name in simpleName, and
-- new() sets the fields, in upstream's order. build(LAssembler) keeps its name.
--
-- The editor's UI is build(Table), LStatement's buildTable. What upstream repeats in many of them is a function here, above
-- the statements.
local Align = require("../arc/util/Align")
local BlockFlag = require("../world/meta/BlockFlag")
local ButtonGroup = require("../arc/scene/ui/ButtonGroup")
local ConditionOp = require("./ConditionOp")
local ContentType = require("../ctype/ContentType")
local Core = require("../arc/Core")
local CutsceneAction = require("./CutsceneAction")
local FetchType = require("./FetchType")
local GlobalVars = require("./GlobalVars")
local Icon = require("../gen/Icon") :: any
local Integer = require("../java/Integer")
local LAccess = require("./LAccess")
local LCategory = require("./LCategory")
local LExecutor = require("./LExecutor")
local LLocate = require("./LLocate")
local LMarkerControl = require("./LMarkerControl")
local LStatement = require("./LStatement")
local LUnitControl = require("./LUnitControl")
local Layer: any = require("../graphics/Layer")
local LogicDisplay = require("../world/blocks/logic/LogicDisplay")
local LogicFx = require("./LogicFx")
local LogicOp = require("./LogicOp")
local LogicRule = require("./LogicRule")
local MessageType = require("./MessageType")
local Num = require("../java/Num")
local Obj = require("../java/Obj")
local ObjectMap = require("../arc/struct/ObjectMap")
local QueryShape = require("./QueryShape")
local QueryType = require("./QueryType")
local RadarSort = require("./RadarSort")
local RadarTarget = require("./RadarTarget")
local Scl = require("../arc/scene/ui/layout/Scl")
local Seq = require("../arc/struct/Seq")
local Sound = require("../arc/audio/Sound")
local Sounds = require("../gen/Sounds")
local Stack = require("../arc/scene/ui/layout/Stack")
local StatusEffects = require("../content/StatusEffects")
local Strings = require("../arc/util/Strings")
local Styles = require("../ui/Styles") :: any
local Table = require("../arc/scene/ui/layout/Table")
local TextureRegionDrawable = require("../arc/scene/style/TextureRegionDrawable")
local TileLayer = require("./TileLayer")
local Vars = require("../Vars")

local f32 = Num.f32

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

-- What upstream's build(Table) methods repeat, once each. A statement's field is given by its name.

local bundle = LStatement.bundle

-- Vars.iconSmall
local ICON_SMALL = 24

-- What a button does that has its own listener: () -> {}.
local function NOTHING() end

-- LCanvas, which requires this module.
local function LCanvas(): any
	return (require :: any)("./LCanvas")
end

local function isCompact(): boolean
	return LCanvas().isCompact()
end

-- str -> name = str
local function set(self: Statement, name: string): (any) -> ()
	return function(value)
		self[name] = value
	end
end

local function field(self: Statement, table: any, name: string): any
	return self:field(table, self[name], set(self, name))
end

local function fields(self: Statement, table: any, desc: string?, name: string): any
	return self:fields(table, desc, nil, self[name], set(self, name))
end

-- this::param
local function param(self: Statement): (any) -> ()
	return function(label)
		self:param(label)
	end
end

local function sized(width: number, height: number): (any) -> ()
	return function(cell)
		cell:size(width, height)
	end
end

local function wide(width: number): (any) -> ()
	return function(cell)
		cell:width(width)
	end
end

local function centered(label: any)
	label:growX():wrap():labelAlign(Align.center)
end

-- A button that shows the enum's constant in a field, and offers values for it. label lays out its text.
local function selectButton(
	self: Statement,
	table: any,
	values: any,
	name: string,
	getter: (any) -> (),
	cols: number?,
	sizer: ((any) -> ())?,
	label: ((any) -> ())?
): any
	return table:buttonCons(function(b)
		local cell = b:label(function()
			return LStatement.bundleEnum(self[name])
		end)
		if label ~= nil then
			label(cell)
		end
		b:clicked(function()
			self:showSelect(b, if type(values) == "function" then values() else values, self[name], getter, cols, sizer)
		end)
	end, Styles.logict, NOTHING)
end

-- The pencil button, which opens a popup.
local function pencil(table: any, cons: (any, () -> ()) -> ()): any
	return table:buttonCons(function(b)
		b:image(Icon.pencilSmall)
		b:clicked(function()
			LStatement.showSelectTable(b, cons)
		end)
	end, Styles.logict, NOTHING)
end

local function shownNow(item: any): boolean
	return item:unlockedNow() and not item.hidden
end

-- Buttons for content by its icon, six to a row, after the c that are there. Returns how many there are then.
local function icons(i: any, c: number, contents: any, filter: (any) -> boolean, choose: (string) -> ()): number
	for _, item in contents do
		if not filter(item) then
			continue
		end
		i:button(TextureRegionDrawable.new(item.uiIcon), Styles.flati, ICON_SMALL, function()
			choose("@" .. item.name)
		end):size(40)

		c += 1
		if c % 6 == 0 then
			i:row()
		end
	end
	return c
end

-- A status effect's icon, or the effects' own if it has none.
local function statusIcon(status: any): any
	return if status.uiIcon ~= Core.atlas:find("error") then TextureRegionDrawable.new(status.uiIcon) else Icon.effect
end

local function accesses(i: any, values: { any }, choose: (string) -> ())
	for _, sensor in values do
		i:button(LStatement.bundleEnum(sensor), Styles.flatt, function()
			choose("@" .. sensor.name)
		end)
			:size(240, 40)
			:self(function(c)
				LCanvas().tooltipEnum(c, sensor)
			end)
			:row()
	end
end

-- The tables of a popup, one shown at a time, with a tab for each. The statement remembers which.
local function tabs(self: Statement, t: any, tables: { any }, tabIcons: { any })
	local stack = Stack.new({ tables[self.selected + 1] })
	local group = ButtonGroup.new()

	for i, icon in tabIcons do
		t:button(icon, Styles.squareTogglei, function()
			self.selected = i - 1

			stack:clearChildren()
			stack:addChild(tables[i])

			t.parent.parent:pack()
			t.parent.parent:invalidateHierarchy()
		end)
			:height(50)
			:growX()
			:checked(self.selected == i - 1)
			:group(group)
	end
	t:row()
	t:add(stack):colspan(4):width(240):left()
end

local function stype(self: Statement, text: string)
	self.tfield:setText(text)
	self.type = text
end

-- "%" and a color's hex digits, without its alpha if it has none.
local function colorText(color: any): string
	return "%" .. string.sub(color:toString(), 1, if color.a >= 1 then 6 else 8)
end

-- fieldAlignSelect for the field p1.
local function alignButton(self: Statement, table: any, ver: boolean)
	self:fieldAlignSelect(table, function()
		return self.p1
	end, function(v)
		self.p1 = v
		self:rebuild(table)
	end, true, ver)
end

local function weatherButton(self: Statement, table: any)
	pencil(table, function(t, hide)
			t:row()
			t:tableCons(function(i)
				i:left()
				local c = 0
				for _, w in Vars.content:weathers() do
					i:button(bundle(w.name), Styles.flatt, function()
						self.weather = "@" .. w.name
						self.tfield:setText(self.weather)
						hide()
					end)
						:height(40)
						:uniformX()
						:wrapLabel(false)
						:growX()

					c += 1
					if c % 2 == 0 then
						i:row()
					end
				end
			end):left()
		end)
		:size(40)
		:padLeft(-1)
		:color(table.color)
end

-- JumpStatement.addOp, with its two sides by their fields' names.
local function addOp(self: Statement, t: any, op: any, getter: (any) -> (), comp0: string, comp1: string)
	local w = if not isCompact() then 180 else 140

	if op ~= ConditionOp.always then
		field(self, t, comp0):width(w)
	end

	t:buttonCons(function(b)
		b:add(LStatement.selectTranslate(op.symbol))
		b:clicked(function()
			self:showSelect(b, ConditionOp.all, op, getter, 3, wide(95))
		end)
	end, Styles.logict, NOTHING)
		:size(if op == ConditionOp.always then 90 else 48, 40)
		:pad(4)
		:color(t.color)

	if op ~= ConditionOp.always then
		field(self, t, comp1):width(w)
	end
end

-- JumpStatement's static color.
local last: any = nil

-- Layer's fields, in upstream's order.
local LAYERS = {
	"min",
	"background",
	"floor",
	"scorch",
	"debris",
	"blockUnder",
	"block",
	"blockCracks",
	"blockAfterCracks",
	"blockAdditive",
	"blockProp",
	"blockOver",
	"blockBuilding",
	"turret",
	"turretHeat",
	"groundUnit",
	"power",
	"legUnit",
	"darkness",
	"plans",
	"flyingUnitLow",
	"bullet",
	"effect",
	"flyingUnit",
	"overlayUI",
	"buildBeam",
	"shields",
	"weather",
	"light",
	"playerName",
	"fogOfWar",
	"space",
	"end",
	"endPixeled",
	"max",
}

local TEAM_RULES = {
	[LogicRule.buildSpeed] = true,
	[LogicRule.unitHealth] = true,
	[LogicRule.unitBuildSpeed] = true,
	[LogicRule.unitMineSpeed] = true,
	[LogicRule.unitCost] = true,
	[LogicRule.unitDamage] = true,
	[LogicRule.blockHealth] = true,
	[LogicRule.blockDamage] = true,
	[LogicRule.rtsMinSquad] = true,
	[LogicRule.rtsMinWeight] = true,
}

-- Broken upstream, so it is not registered.
local CommentStatement = statement("CommentStatement", LStatement)

function CommentStatement.new(): Statement
	local self: any = setmetatable({}, CommentStatement)
	self.comment = ""
	return self
end

function CommentStatement.buildTable(self: Statement, table: any)
	table
		:area(self.comment, Styles.nodeArea, set(self, "comment"))
		:growX()
		:height(90)
		:padLeft(2)
		:padRight(6)
		:color(table.color)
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

function InvalidStatement.buildTable(_self: Statement, _table: any) end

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

function ReadStatement.buildTable(self: Statement, table: any)
	table:add(bundle("read")):padLeft(3)

	field(self, table, "output")

	table:add(" = ")

	field(self, table, "target")

	table:add(bundle("at"))

	field(self, table, "address")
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

function WriteStatement.buildTable(self: Statement, table: any)
	table:add(bundle("write")):padLeft(3)

	field(self, table, "input")

	table:add(bundle("to"))

	field(self, table, "target")

	table:add(bundle("at"))

	field(self, table, "address")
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

function DrawStatement.buildTable(self: Statement, table: any)
	self:rebuild(table)
end

function DrawStatement.rebuild(self: Statement, table: any)
	table:clearChildren()

	table:left()

	selectButton(self, table, GraphicsType.all, "type", function(t)
			self.type = t
			if self.type == GraphicsType.color then
				self.p2 = "255"
			end

			if self.type == GraphicsType.image then
				self.p1 = "@copper"
				self.p2 = "32"
				self.p3 = "0"
			end

			if self.type == GraphicsType.print then
				self.p1 = "@bottomLeft"
			end

			self:rebuild(table)
		end, 2, sized(120, 50))
		:size(120, 40)
		:color(table.color)
		:left()
		:padLeft(2)

	if isCompact() then
		table:add():width(200)
	end

	local type = self.type
	if type == GraphicsType.clear then
		fields(self, table, "r", "x")
		fields(self, table, "g", "y")
		fields(self, table, "b", "p1")
	elseif type == GraphicsType.color then
		fields(self, table, "r", "x")
		fields(self, table, "g", "y")
		fields(self, table, "b", "p1")
		fields(self, table, "a", "p2")
	elseif type == GraphicsType.col then
		fields(self, table, "color", "x"):width(144)
		self:col(table, self.x, function(res)
			self.x = colorText(res)
			self:buildTable(table)
		end)
	elseif type == GraphicsType.stroke then
		table:add():width(4)
		fields(self, table, nil, "x")
	elseif type == GraphicsType.line then
		fields(self, table, "x", "x")
		fields(self, table, "y", "y")
		fields(self, table, "x2", "p1")
		fields(self, table, "y2", "p2")
	elseif type == GraphicsType.rect or type == GraphicsType.lineRect then
		fields(self, table, "x", "x")
		fields(self, table, "y", "y")
		fields(self, table, "width", "p1")
		fields(self, table, "height", "p2")
	elseif type == GraphicsType.poly or type == GraphicsType.linePoly then
		fields(self, table, "x", "x")
		fields(self, table, "y", "y")
		fields(self, table, "sides", "p1")
		fields(self, table, "radius", "p2")
		fields(self, table, "rotation", "p3")
	elseif type == GraphicsType.triangle then
		fields(self, table, "x", "x")
		fields(self, table, "y", "y")
		fields(self, table, "x2", "p1")
		fields(self, table, "y2", "p2")
		fields(self, table, "x3", "p3")
		fields(self, table, "y3", "p4")
	elseif type == GraphicsType.image then
		fields(self, table, "x", "x")
		fields(self, table, "y", "y")
		fields(self, table, "image", "p1")
		fields(self, table, "size", "p2")
		fields(self, table, "rotation", "p3")
	elseif type == GraphicsType.print then
		fields(self, table, "x", "x")
		fields(self, table, "y", "y")

		fields(self, table, "align", "p1"):width(170)
		alignButton(self, table, true)
	elseif type == GraphicsType.translate or type == GraphicsType.scale then
		fields(self, table, "x", "x")
		fields(self, table, "y", "y")
	elseif type == GraphicsType.rotate then
		fields(self, table, "angle", "p1")
	end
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

function PrintStatement.buildTable(self: Statement, table: any)
	field(self, table, "value"):width(LCanvas().getTargetWidth() - Scl.scl(20)):padRight(3)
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

function PrintCharStatement.buildTable(self: Statement, table: any)
	table:add(bundle("char")):padLeft(3)
	local input = field(self, table, "value"):get()
	pencil(table, function(t, hide)
			t:row()

			t:tableCons(function(i)
				i:left()
				local c = 0
				for chr = 32, 126 do
					i:button(string.char(chr), Styles.flatt, function()
						self.value = Integer.toString(chr)
						input:setText(self.value)
						hide()
					end):size(32)

					c += 1
					if c % 8 == 0 then
						i:row()
					end
				end
			end)
		end)
		:size(40)
		:padLeft(-2)
		:color(table.color)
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

function FormatStatement.buildTable(self: Statement, table: any)
	field(self, table, "value"):width(LCanvas().getTargetWidth() - Scl.scl(20)):padRight(3)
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

function DrawFlushStatement.buildTable(self: Statement, table: any)
	table:add(bundle("to")):padLeft(3)

	field(self, table, "target")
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

function PrintFlushStatement.buildTable(self: Statement, table: any)
	table:add(bundle("to"))

	field(self, table, "target")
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

function GetLinkStatement.buildTable(self: Statement, table: any)
	field(self, table, "output")

	table:add(" = ")

	table:add(bundle("linknum"))

	field(self, table, "address")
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

function ControlStatement.buildTable(self: Statement, table: any)
	self:rebuild(table)
end

function ControlStatement.rebuild(self: Statement, table: any)
	table:clearChildren()

	table:left()

	table:add(bundle("set")):padLeft(3)

	selectButton(
			self,
			table,
			LAccess.controls,
			"type",
			function(t)
				self.type = t
				self:rebuild(table)
			end,
			2,
			sized(110, 50),
			function(label)
				label:labelAlign(Align.center):grow():wrap()
			end
		)
		:size(110, 40)
		:color(table.color)
		:left()
		:padLeft(2)

	table:add(bundle("of")):self(param(self))

	field(self, table, "target")

	--Q: why don't you just use arrays for this?
	--A: arrays aren't as easy to serialize so the code generator doesn't handle them
	for i, name in self.type.params do
		local p = "p" .. i
		self:fields(table, name, #self.type.params > 1 and isCompact(), self[p], set(self, p))
	end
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

function RadarStatement.buildTable(self: Statement, table: any)
	table:defaults():left()

	fields(self, table, nil, "output")

	table:add(" = ")

	if self:buildFrom() then
		fields(self, table, "from", "radar")
	end

	local inner = Table.new()
	inner:setColor(table.color)
	table:add(inner):padLeft(2)

	for i = 1, 3 do
		local target = "target" .. i
		selectButton(self, inner, RadarTarget.all, target, set(self, target), 2, sized(110, 50))
			:size(110, 40)
			:color(table.color)
			:left()
	end

	fields(self, table, "order", "sortOrder")

	table:tableCons(function(t)
		t:setColor(table.color)

		if not isCompact() then
			t:add(bundle("sort")):padRight(4):self(param(self))
		end

		selectButton(self, t, RadarSort.all, "sort", set(self, "sort"), 2, sized(100, 50))
			:size(180, 40)
			:color(table.color)

		if isCompact() then
			t:add(bundle("sort")):padLeft(4):self(param(self))
		end
	end)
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
	self.selected = 0
	return self
end

function SensorStatement.buildTable(self: Statement, table: any)
	field(self, table, "to")

	table:add(" = ")

	self.tfield = field(self, table, "type"):width(if isCompact() then 140 else 180):padRight(0):get()

	pencil(table, function(t, hide)
			local function choose(text: string)
				self:stype(text)
				hide()
			end
			tabs(self, t, {
				--items
				Table.new(nil, function(i)
					i:left()
					icons(i, 0, Vars.content:items(), shownNow, choose)
				end),
				--liquids
				Table.new(nil, function(i)
					i:left()
					icons(i, 0, Vars.content:liquids(), shownNow, choose)
				end),
				Table.new(nil, function(i)
					i:left()
					local c = icons(i, 0, Vars.content:units(), shownNow, choose)
					icons(i, c, Vars.content:blocks(), function(block)
						return block:unlockedNow() and not block:isHidden()
					end, choose)
				end),
				--sensors
				Table.new(nil, function(i)
					local logic = if Vars.ui == nil then nil else Vars.ui.logic
					local currentPrivileged = logic ~= nil and logic:isShown() and logic.privileged
					accesses(i, if currentPrivileged then LAccess.senseablePrivileged else LAccess.senseable, choose)
				end),
			}, { Icon.box, Icon.liquid, Icon.units, Icon.tree })
		end)
		:size(40)
		:padLeft(-1)
		:color(table.color)

	table:add(bundle("in")):padLeft(6):padRight(6):self(param(self))

	field(self, table, "from")
end

SensorStatement.stype = stype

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

function SetStatement.buildTable(self: Statement, table: any)
	field(self, table, "to")

	table:add(" = ")

	field(self, table, "from")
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

function OperationStatement.buildTable(self: Statement, table: any)
	self:rebuild(table)
end

function OperationStatement.rebuild(self: Statement, table: any)
	table:clearChildren()

	field(self, table, "dest")

	table:add(" = ")

	if self.op.unary then
		self:opButton(table, table)

		field(self, table, "a")
	else
		--"function"-type operations have the name at the left and arguments on the right
		if self.op.func then
			self:funcs(table, table)
		else
			field(self, table, "a")

			self:opButton(table, table)

			field(self, table, "b")
		end
	end
end

function OperationStatement.funcs(self: Statement, table: any, parent: any)
	self:opButton(table, parent)

	field(self, table, "a")

	field(self, table, "b")
end

function OperationStatement.opButton(self: Statement, table: any, parent: any)
	table
		:buttonCons(function(b)
			b:label(function()
				return LStatement.selectTranslate(self.op.symbol)
			end)
			b:clicked(function()
				self:showSelect(b, LogicOp.all, self.op, function(o)
					self.op = o
					self:rebuild(parent)
				end, 4, wide(64))
			end)
		end, Styles.logict, NOTHING)
		:size(64, 40)
		:pad(4)
		:color(table.color)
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

function SelectStatement.buildTable(self: Statement, table: any)
	self:rebuild(table)
end

function SelectStatement.rebuild(self: Statement, table: any)
	table:clearChildren()

	table:left()

	field(self, table, "result")

	table:add(" = ")

	table:add(bundle("if"))

	addOp(self, table, self.op, function(o)
		self.op = o
		self:rebuild(table)
	end, "comp0", "comp1")

	table:add(bundle("then"))

	field(self, table, "a"):width(130)

	table:add(bundle("else"))

	field(self, table, "b"):width(130)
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

function WaitStatement.buildTable(self: Statement, table: any)
	field(self, table, "value")
	table:add(bundle("seconds"))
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

function StopStatement.buildTable(_self: Statement, _table: any) end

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

function LookupStatement.buildTable(self: Statement, table: any)
	fields(self, table, nil, "result"):width(120)

	table:add(bundle("-lookup"))

	selectButton(self, table, GlobalVars.lookableContent, "type", set(self, "type"))
		:size(64, 40)
		:pad(4)
		:color(table.color)

	table:add(" # ")

	fields(self, table, nil, "id")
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

function PackColorStatement.buildTable(self: Statement, table: any)
	fields(self, table, nil, "result")

	table:add(" = ")

	table:add(bundle("pack"))

	fields(self, table, nil, "r")
	fields(self, table, nil, "g")
	fields(self, table, nil, "b")
	fields(self, table, nil, "a")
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

function UnpackColorStatement.buildTable(self: Statement, table: any)
	fields(self, table, nil, "r")
	fields(self, table, nil, "g")
	fields(self, table, nil, "b")
	fields(self, table, nil, "a")

	table:add(" = ")

	table:add(bundle("unpack"))

	fields(self, table, nil, "value")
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

function EndStatement.buildTable(_self: Statement, _table: any) end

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

function JumpStatement.buildTable(self: Statement, table: any)
	table:add(bundle("if")):padLeft(4)

	last = table.color
	table:tableCons(function(t)
		self:rebuild(t)
	end)

	table:add():growX()
	table
		:add(LCanvas().JumpButton.new(function()
			return self.dest
		end, set(self, "dest"), self.elem))
		:size(30)
		:right()
		:padRight(-8)

	local name = self:localizedName()

	--hack way of finding the title label...
	Core.app:post(function()
		--must be delayed because parent is added later
		if table.parent ~= nil then
			local title = table.parent:find("statement-name")
			if title ~= nil then
				title:update(function()
					title:setText(if self.dest ~= nil then `{name} -> {self.dest.index}` else name)
				end)
			end
		end
	end)
end

function JumpStatement.rebuild(self: Statement, table: any)
	table:clearChildren()
	table:setColor(last)

	addOp(self, table, self.op, function(o)
		self.op = o
		self:rebuild(table)
	end, "value", "compare")
end

--elements need separate conversion logic
function JumpStatement.setupUI(self: Statement)
	local elem = self.elem
	if elem ~= nil and self.destIndex >= 0 and self.destIndex < elem.parent:getChildren().size then
		self.dest = elem.parent:getChildren():get(self.destIndex)
	end
end

function JumpStatement.saveUI(self: Statement)
	if self.elem ~= nil then
		self.destIndex = if self.dest == nil then -1 else self.dest.parent:getChildren():indexOf(self.dest)
	end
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

function UnitBindStatement.buildTable(self: Statement, table: any)
	table:add(bundle("type")):padLeft(3)

	local input = field(self, table, "type"):get()

	pencil(table, function(t, hide)
			t:row()
			t:tableCons(function(i)
				i:left()
				icons(i, 0, Vars.content:units(), function(item)
					return item:unlockedNow() and not item:isHidden() and item.logicControllable
				end, function(text)
					self.type = text
					input:setText(text)
					hide()
				end)
			end)
				:colspan(3)
				:width(240)
				:left()
		end)
		:size(40)
		:padLeft(-2)
		:color(table.color)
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

function UnitControlStatement.buildTable(self: Statement, table: any)
	table:clearChildren()

	selectButton(
			self,
			table,
			function()
				local values = {}
				for _, t in LUnitControl.all do
					local allowed = if t == LUnitControl.build
						then Vars.state.rules.logicUnitBuild
						elseif t == LUnitControl.deconstruct then Vars.state.rules.logicUnitDeconstruct
						else true
					if allowed then
						values[#values + 1] = t
					end
				end
				return values
			end,
			"type",
			function(t)
				self.type = t
				self:buildTable(table)
			end,
			2,
			sized(120, 50)
		)
		:size(180, 40)
		:color(table.color)
		:left()
		:padLeft(2)

	if isCompact() then
		table:add():width(200)
	end

	--Q: why don't you just use arrays for this?
	--A: arrays aren't as easy to serialize so the code generator doesn't handle them
	for i, name in self.type.params do
		fields(self, table, name, "p" .. i)
	end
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
	--do not build the "from" section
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

function UnitLocateStatement.buildTable(self: Statement, table: any)
	table:clearChildren()

	table:add(bundle("find")):left():self(param(self))

	selectButton(self, table, LLocate.all, "locate", function(t)
			self.locate = t
			self:buildTable(table)
		end, 2, sized(110, 50))
		:size(110, 40)
		:color(table.color)
		:left()
		:padLeft(2)

	if self.locate == LLocate.building then
		table:add(bundle("group")):left():self(param(self))
		selectButton(self, table, BlockFlag.allLogic, "flag", set(self, "flag"), 2, sized(120, 50))
			:size(120, 40)
			:color(table.color)
			:left()
			:padLeft(2)

		fields(self, table, "enemy", "enemy")
	elseif self.locate == LLocate.ore then
		table:tableCons(function(ts)
			ts.color:set(table.color)

			fields(self, ts, "ore", "ore")

			pencil(ts, function(t, hide)
					t:row()
					t:tableCons(function(i)
						i:left()
						icons(i, 0, Vars.content:items(), function(item)
							return item:unlockedNow()
						end, function(text)
							self.ore = text
							self:buildTable(table)
							hide()
						end)
					end)
						:colspan(3)
						:width(240)
						:left()
				end)
				:size(40)
				:padLeft(-2)
				:color(table.color)
		end)
	end

	fields(self, table, "outX", "outX")
	fields(self, table, "outY", "outY")
	fields(self, table, "found", "outFound")

	if self.locate ~= LLocate.ore then
		fields(self, table, "building", "outBuild")
	end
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

function QueryStatement.buildTable(self: Statement, table: any)
	table:clearChildren()

	table
		:button(if self.shape == QueryShape.circle then bundle("circle") else bundle("rect"), Styles.logict, function()
			self.shape = if self.shape == QueryShape.circle then QueryShape.rect else QueryShape.circle
			self:buildTable(table)
		end)
		:size(80, 40)
		:pad(4)
		:color(table.color)

	selectButton(self, table, QueryType.queryable, "type", function(o)
			self.type = o
			self:buildTable(table)
		end, 4, wide(100))
		:size(100, 40)
		:pad(4)
		:color(table.color)

	fields(self, table, "team", "team")
	fields(self, table, "x", "x")
	fields(self, table, "y", "y")

	if self.shape == QueryShape.circle then
		fields(self, table, "radius", "w")
	else
		fields(self, table, "width", "w")
		fields(self, table, "height", "h")
	end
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

function GetBlockStatement.buildTable(self: Statement, table: any)
	self:fields(table, " =", true, self.result, set(self, "result"))

	table:tableCons(function(t)
		selectButton(self, t, TileLayer.all, "layer", set(self, "layer")):size(120, 40):pad(4):color(table.color)
	end)

	fields(self, table, "x", "x")
	fields(self, table, "y", "y")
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

function SetBlockStatement.buildTable(self: Statement, table: any)
	self:rebuild(table)
end

function SetBlockStatement.rebuild(self: Statement, table: any)
	table:clearChildren()

	table:add(bundle("set")):padRight(4):padLeft(6)

	selectButton(self, table, TileLayer.settable, "layer", function(o)
			self.layer = o
			self:rebuild(table)
		end)
		:size(100, 40)
		:pad(4)
		:color(table.color)

	if isCompact() then
		table:add():width(200)
	end

	fields(self, table, "x", "x")
	fields(self, table, "y", "y")
	fields(self, table, "block", "block")

	if self.layer == TileLayer.block then
		fields(self, table, "team", "team")
		fields(self, table, "rotation", "rotation")
	end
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

function SpawnUnitStatement.buildTable(self: Statement, table: any)
	self:fields(table, "-spawn", true, self.result, set(self, "result"))

	fields(self, table, "type", "type")
	fields(self, table, "x", "x")
	fields(self, table, "y", "y")
	fields(self, table, "team", "team")
	fields(self, table, "angle", "rotation")
	fields(self, table, "effect", "effect")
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

function SpawnBulletStatement.buildTable(self: Statement, table: any)
	self:fields(table, "-bullet", true, self.result, set(self, "result"))

	fields(self, table, "from", "from")
	fields(self, table, "index", "index")
	fields(self, table, "x", "x")
	fields(self, table, "y", "y")
	fields(self, table, "rotation", "rotation")
	fields(self, table, "team", "team")
	fields(self, table, "owner", "owner")
	fields(self, table, "damage", "damage")
	fields(self, table, "velocityScl", "velocityScl")
	fields(self, table, "lifeScl", "lifeScl")
	fields(self, table, "aimX", "aimX")
	fields(self, table, "aimY", "aimY")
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

function ApplyStatusStatement.buildTable(self: Statement, table: any)
	table:clearChildren()

	table
		:button(bundle(if self.clear then "clear" else "apply"), Styles.logict, function()
			self.clear = not self.clear
			self:buildTable(table)
		end)
		:size(80, 40)
		:pad(4)
		:color(table.color)

	local input = self:field(table, self.effect, function(str)
		self.effect = str
		self:buildTable(table)
	end)
		:width(240)
		:wrap()
		:get()

	pencil(table, function(t, hide)
			t:left()
			for _, status in Vars.content:statusEffects() do
				if status == StatusEffects.none then
					continue
				end
				t:button(status.localizedName, statusIcon(status), Styles.flatt, ICON_SMALL, function()
					self.effect = "@status-" .. status.name
					self:buildTable(table)
					input:setText(self.effect)
					hide()
				end)
					:size(240, 40)
					:marginLeft(5)
					:padLeft(-1)
					:row()
			end
		end)
		:size(40)
		:padLeft(-2)
		:color(table.color)

	fields(self, table, "target", "unit"):left()

	if not self.clear and not self:isPermanent() then
		fields(self, table, "seconds", "duration"):left()
	end
end

function ApplyStatusStatement.isPermanent(self: Statement): boolean
	if string.sub(self.effect, 1, 8) ~= "@status-" then
		return false
	end
	local status = Vars.content:statusEffect(string.sub(self.effect, 9))
	if status == nil then
		return false
	end
	return status.permanent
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

function WeatherSenseStatement.buildTable(self: Statement, table: any)
	field(self, table, "to")

	table:add(" = ")

	table:add(bundle("weather"))

	self.tfield = field(self, table, "weather"):padRight(0):get()

	weatherButton(self, table)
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

function WeatherSetStatement.buildTable(self: Statement, table: any)
	self.tfield = field(self, table, "weather"):padRight(0):get()

	weatherButton(self, table)

	fields(self, table, "state", "state")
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

function SpawnWaveStatement.buildTable(self: Statement, table: any)
	fields(self, table, "natural", "natural")
	fields(self, table, "x", "x")
	fields(self, table, "y", "y")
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

function SetRuleStatement.buildTable(self: Statement, table: any)
	self:rebuild(table)
end

function SetRuleStatement.rebuild(self: Statement, table: any)
	table:clearChildren()

	selectButton(self, table, LogicRule.all, "rule", function(o)
			self.rule = o
			self:rebuild(table)
		end, 2, wide(150), centered)
		:size(160, 40)
		:margin(5)
		:pad(4)
		:color(table.color)

	local rule = self.rule
	if rule == LogicRule.mapArea then
		table:add(" = ")

		fields(self, table, "x", "p1")
		fields(self, table, "y", "p2")
		fields(self, table, "w", "p3")
		fields(self, table, "h", "p4")
	elseif TEAM_RULES[rule] then
		if self.p1 == "0" then
			self.p1 = "@sharded"
		end

		fields(self, table, "of", "p1")

		table:add(" = ")

		field(self, table, "value")
	elseif rule == LogicRule.ban or rule == LogicRule.unban then
		table:add(bundle("block-unit"))

		fields(self, table, nil, "value")
	else
		table:add(" = ")

		field(self, table, "value")
	end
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

function FlushMessageStatement.buildTable(self: Statement, table: any)
	table:clearChildren()

	selectButton(self, table, MessageType.all, "type", function(o)
			self.type = o
			self:buildTable(table)
		end, 2, wide(150), centered)
		:size(160, 40)
		:padLeft(2)
		:color(table.color)

	if isCompact() then
		table:add():width(200)
	end

	if self.type == MessageType.announce or self.type == MessageType.toast then
		fields(self, table, "duration", "duration")
	end

	fields(self, table, "success", "outSuccess")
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

function CutsceneStatement.buildTable(self: Statement, table: any)
	self:rebuild(table)
end

function CutsceneStatement.rebuild(self: Statement, table: any)
	table:clearChildren()

	selectButton(self, table, CutsceneAction.all, "action", function(o)
			self.action = o
			self:rebuild(table)
		end, 3, sized(120, 40), centered)
		:size(120, 40)
		:padLeft(2)
		:color(table.color)

	if isCompact() then
		table:add():width(200)
	end

	local action = self.action
	if action == CutsceneAction.active or action == CutsceneAction.getHud then
		fields(self, table, "result", "p1")
	elseif action == CutsceneAction.pan then
		fields(self, table, "x", "p1")
		fields(self, table, "y", "p2")
		fields(self, table, "speed", "p3")
	elseif action == CutsceneAction.zoom then
		fields(self, table, "level", "p1")
	elseif action == CutsceneAction.shake then
		fields(self, table, "amount", "p1")
		fields(self, table, "duration", "p2")
	elseif action == CutsceneAction.setHud then
		fields(self, table, "shown", "p1")
	end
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

function EffectStatement.buildTable(self: Statement, table: any)
	table:clearChildren()

	table
		:buttonCons(function(b)
			centered(b:label(function()
				return bundle(self.type)
			end))
			b:clicked(function()
				Vars.ui.effects:showCons(function(entry)
					self.type = entry.nameField
					self:buildTable(table)
				end)
			end)
		end, Styles.logict, NOTHING)
		:size(150, 40)
		:margin(5)
		:pad(4)
		:color(table.color)
		:colspan(2)

	if isCompact() then
		table:add():width(200)
	end

	local entry = LogicFx.get(self.type)

	fields(self, table, "x", "x")
	fields(self, table, "y", "y")

	if entry ~= nil then
		if entry.colorField then
			fields(self, table, "color", "color"):width(120)

			self:colpick(table)
		end

		if entry.sizeField or entry.rotateField then
			fields(self, table, if entry.sizeField then "size" else "rotation", "sizerot")
		end

		if entry.dataField ~= nil then
			fields(self, table, "data", "data")
		end
	end
end

function EffectStatement.colpick(self: Statement, table: any)
	self:col(table, self.color, function(res)
		self.color = colorText(res)
		self:buildTable(table)
	end)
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

function ExplosionStatement.buildTable(self: Statement, table: any)
	fields(self, table, "team", "team")
	fields(self, table, "x", "x")
	fields(self, table, "y", "y")
	fields(self, table, "radius", "radius")
	fields(self, table, "damage", "damage")
	fields(self, table, "air", "air")
	fields(self, table, "ground", "ground")
	fields(self, table, "pierce", "pierce")
	fields(self, table, "effect", "effect")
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

function SetRateStatement.buildTable(self: Statement, table: any)
	fields(self, table, "ipt = ", "amount")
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

function FetchStatement.buildTable(self: Statement, table: any)
	self:rebuild(table)
end

function FetchStatement.rebuild(self: Statement, table: any)
	table:clearChildren()

	fields(self, table, nil, "result")

	table:add(" = ")

	selectButton(self, table, FetchType.all, "type", function(o)
			self.type = o
			self:rebuild(table)
		end, 2, wide(150), centered)
		:size(160, 40)
		:margin(5)
		:pad(4)
		:color(table.color)

	fields(self, table, "team", "team")

	local type = self.type
	if
		type ~= FetchType.coreCount
		and type ~= FetchType.playerCount
		and type ~= FetchType.unitCount
		and type ~= FetchType.buildCount
	then
		fields(self, table, "#", "index")
	end

	if type == FetchType.buildCount or type == FetchType.build then
		fields(self, table, "block", "extra")
	end

	if type == FetchType.unitCount or type == FetchType.unit then
		fields(self, table, "unit", "extra")
	end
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

function SyncStatement.buildTable(self: Statement, table: any)
	fields(self, table, nil, "variable"):width(190)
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

function ClientDataStatement.buildTable(self: Statement, table: any)
	table:add("send ")
	fields(self, table, nil, "value")
	table:add(" on ")
	fields(self, table, nil, "channel")
	table:add(", reliable ")
	fields(self, table, nil, "reliable")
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

function GetFlagStatement.buildTable(self: Statement, table: any)
	local width = if isCompact() then 100 else 190

	fields(self, table, nil, "result"):width(width)

	table:add(" = ")

	table:add(bundle("flag"))

	fields(self, table, nil, "flag"):width(width)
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

function SetFlagStatement.buildTable(self: Statement, table: any)
	local width = if isCompact() then 100 else 190

	fields(self, table, nil, "flag"):width(width)

	table:add(" = ")

	fields(self, table, nil, "value"):width(width)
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
	self.selected = 0
	return self
end

function SetPropStatement.buildTable(self: Statement, table: any)
	table:add(bundle("set")):padLeft(6)

	self.tfield = field(self, table, "type"):padRight(0):get()

	pencil(table, function(t, hide)
			local function choose(text: string)
				self:stype(text)
				hide()
			end
			tabs(self, t, {
				--items
				Table.new(nil, function(i)
					i:left()
					icons(i, 0, Vars.content:items(), function(item)
						return not item.hidden
					end, choose)
				end),
				--liquids
				Table.new(nil, function(i)
					i:left()
					icons(i, 0, Vars.content:liquids(), shownNow, choose)
				end),
				--status effects
				Table.new(nil, function(i)
					i:left()
					for _, status in Vars.content:statusEffects() do
						if not status:unlockedNow() or not status.show or status == StatusEffects.none then
							continue
						end
						i:button(status.localizedName, statusIcon(status), Styles.flatt, ICON_SMALL, function()
							choose("@status-" .. status.name)
						end)
							:size(240, 40)
							:marginLeft(5)
							:row()
					end
				end),
				--sensors
				Table.new(nil, function(i)
					accesses(i, LAccess.settable, choose)
				end),
			}, { Icon.box, Icon.liquid, Icon.effect, Icon.tree })
		end)
		:size(40)
		:padLeft(-1)
		:color(table.color)

	table:add(bundle("of")):self(param(self))

	field(self, table, "of"):width(if isCompact() then 170 else 180)

	table:add(bundle("to"))

	field(self, table, "value"):width(if isCompact() then 170 else 180)
end

SetPropStatement.stype = stype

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

function PlaySoundStatement.buildTable(self: Statement, table: any)
	table:clearChildren()

	table
		:button(bundle(if self.positional then "positional" else "global"), Styles.logict, function()
			self.positional = not self.positional
			self:buildTable(table)
		end)
		:size(160, 40)
		:pad(4)
		:color(table.color)

	table:tableCons(function(t)
		t:setColor(table.color)

		field(self, t, "id"):padRight(0):get()

		t:buttonCons(function(b)
			b:image(Icon.pencilSmall)
			b:clicked(function()
				self:showSoundSelect(b, table)
			end)
		end, Styles.logict, NOTHING)
			:size(40)
			:color(table.color)
			:left()
			:padLeft(-1)
	end)

	fields(self, table, bundle("volume"), "volume")
	fields(self, table, bundle("pitch"), "pitch")

	if self.positional then
		fields(self, table, "x", "x")

		fields(self, table, "y", "y")
	else
		fields(self, table, bundle("pan"), "pan")
	end

	fields(self, table, bundle("limit"), "limit")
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

-- The sound that the list played last, or nil.
PlaySoundStatement.lastPreview = nil :: any

type SoundChoice = { category: string, name: string, sound: any }

-- The folder a sound's file is in, or "data patch" if none.
local function soundCategory(entryName: string): string
	local normalized = string.gsub(entryName, "\\", "/")
	local folders = string.match(normalized, "^(.*)/[^/]*$")
	if folders == nil then
		return "data patch"
	end
	return string.match(folders, "[^/]*$") :: string
end

local function previewSound(sound: any)
	if sound == nil or sound == Sounds.none then
		return
	end

	local lastPreview = PlaySoundStatement.lastPreview
	if lastPreview ~= nil and lastPreview:countPlaying() > 0 and lastPreview ~= Sounds.uiButton then
		lastPreview:stop()
		if lastPreview == sound then
			return --double tap = stop
		end
	end

	PlaySoundStatement.lastPreview = sound
	--don't play the button sound every time
	if sound ~= Sounds.uiButton then
		Sounds.uiButton:stop()
	end

	--play sound on the UI bus as the main one is paused
	sound:playAudioBus(1, 1, 0, false, true, (Vars :: any).control.sound.uiBus)
end

function PlaySoundStatement.showSoundSelect(self: Statement, button: any, table_: any)
	local choices = Seq.new()
	local categories = ObjectMap.new()

	for _, entry in Core.assets:getAllEntries(Sound, Seq.new()) do
		local sound = entry.value
		if sound == Sounds.none or sound == nil or sound.file == nil then
			continue
		end

		local category = soundCategory(entry.key)
		local choice: SoundChoice =
			{ category = category, name = Strings.getFileNameWithoutExtension(entry.key), sound = sound }
		choices:add(choice)
		categories:getProv(category, Seq.new):add(choice)
	end

	if choices:isEmpty() then
		return
	end

	choices:sort(function(a: SoundChoice, b: SoundChoice): number
		local cmp = Obj.compareTo(a.category, b.category)
		return if cmp == 0 then Obj.compareTo(a.name, b.name) else cmp
	end)

	local categoryNames = categories:keys():toSeq():sort()
	categoryNames:insert(0, "all")

	for _, seq in categories:values() do
		seq:sortComparing(function(a: SoundChoice): string
			return a.name
		end)
	end

	local current = if string.sub(self.id, 1, 5) == "@sfx-" then string.sub(self.id, 6) else self.id
	local selected = "all"
	for _, choice in choices do
		if choice.name == current then
			selected = choice.category
			break
		end
	end

	self.showSelectTable(button, function(root, hide)
		root:left():top()

		local soundList = Table.new()
		local tabGroup = ButtonGroup.new()

		local function rebuild()
			soundList:clearChildren()
			soundList:defaults():left():pad(2)
			soundList:top()

			local visible = if selected == "all" then choices else categories:get(selected)
			for _, choice: SoundChoice in visible do
				soundList
					:tableCons(function(row: any)
						row:left():top()
						row:defaults():left()

						row:button(Icon.play, Styles.cleari, 28, function()
							previewSound(choice.sound)
						end)
							:update(function(b)
								local lastPreview = PlaySoundStatement.lastPreview
								b:getStyle().imageUp = if choice.sound == lastPreview
										and choice.sound:countPlaying() > 0
									then Icon.pause
									else Icon.play
							end)
							:size(40)
							:padRight(6)

						local label = if selected == "all"
							then bundle(choice.category) .. "/" .. choice.name
							else choice.name
						row:button(label, Styles.logicTogglet, function()
							self.id = "@sfx-" .. choice.name
							self:buildTable(table_)
							hide()
						end)
							:growX()
							:height(40)
							:left()
							:checked(choice.name == current)
							:with(function(t)
								t:getLabelCell():growX():left():labelAlign(Align.left):padLeft(10)
							end)
							:padRight(4)
					end)
					:growX()
					:height(40)
					:padBottom(3)
					:row()
			end
		end

		root:tableCons(function(tabRow)
			tabRow:left():top()
			tabRow:defaults():size(140, 34):left()

			for _, category in categoryNames do
				tabRow
					:button(bundle(category), Styles.logicTogglet, function()
						selected = category
						rebuild()
						--fixes flickering
						local parent = root.parent.parent
						parent:pack()
						parent:act(0)
					end)
					:checked(selected == category)
					:group(tabGroup)
					:growX()
					:row()
			end
		end)
			:top()
			:left()
			:width(160)

		root:add(soundList):top():width(math.min(f32(f32(Core.graphics:getWidth() / Scl.scl(1)) * f32(0.9)), 450))

		rebuild()
	end, function()
		if PlaySoundStatement.lastPreview ~= nil then
			PlaySoundStatement.lastPreview:stop()
		end
	end)
end

function PlaySoundStatement.category(_self: Statement): any
	return LCategory.world
end

-- `playmusic`
local PlayMusicStatement = statement("PlayMusicStatement", LStatement)

function PlayMusicStatement.new(): Statement
	local self: any = setmetatable({}, PlayMusicStatement)
	self.nameField = '"game1"'
	self.interrupt = "true"
	return self
end

function PlayMusicStatement.buildTable(self: Statement, table: any)
	local width = if isCompact() then 100 else 190

	fields(self, table, "music", "nameField"):width(width)

	fields(self, table, "interrupt", "interrupt"):width(width)
end

function PlayMusicStatement.build(self: Statement, builder: any): any
	return LExecutor.PlayMusicI.new(builder:var(self.nameField), builder:var(self.interrupt))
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

function SetMarkerStatement.buildTable(self: Statement, table: any)
	self:rebuild(table)
end

function SetMarkerStatement.rebuild(self: Statement, table: any)
	table:clearChildren()

	table:add(bundle("set")):padLeft(6)

	selectButton(self, table, LMarkerControl.all, "type", function(t)
			self.type = t
			self:rebuild(table)
		end, 3, sized(140, 50))
		:size(190, 40)
		:color(table.color)
		:left()
		:padLeft(2)

	fields(self, table, bundle("id"), "id")

	--Q: why don't you just use arrays for this?
	--A: arrays aren't as easy to serialize so the code generator doesn't handle them
	local type = self.type
	for f, name in type.params do
		local p = "p" .. f
		fields(self, table, name, p)

		if type == LMarkerControl.color or (type == LMarkerControl.colori and f == 2) then
			self:col(table, self[p], function(res)
				self[p] = colorText(res)
				self:buildTable(table)
			end)
		elseif type == LMarkerControl.drawLayer then
			pencil(table, function(o, hide)
					o:row()
					o:tableCons(function(s)
						s:left()

						for _, layerName in LAYERS do
							local layer = Num.floatToString(Layer[layerName])
							s:button(`{layerName} = {layer}`, Styles.logicTogglet, function()
								self.p1 = layer
								self:rebuild(table)
								hide()
							end)
								:size(240, 40)
								:row()
						end
					end)
						:width(240)
						:left()
				end)
				:size(40)
				:padLeft(-11)
				:color(table.color)
		elseif type == LMarkerControl.textAlign or type == LMarkerControl.lineAlign then
			alignButton(self, table, type ~= LMarkerControl.lineAlign)
		end
	end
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

function MakeMarkerStatement.buildTable(self: Statement, table: any)
	table:clearChildren()

	table
		:buttonCons(function(b)
			b:label(function()
				return bundle(self.type)
			end)

			b:clicked(function()
				local names = (require :: any)("../game/MapObjectives").allMarkerTypeNames
				self:showSelect(
					b,
					names:toArray(),
					self.type,
					function(t)
						self.type = t
						self:buildTable(table)
					end,
					2,
					function(cell)
						cell:size(160, 50)
					end
				)
			end)
		end, Styles.logict, NOTHING)
		:size(180, 40)
		:color(table.color)
		:left()
		:padLeft(2)

	fields(self, table, "id", "id")

	fields(self, table, "x", "x")
	fields(self, table, "y", "y")

	fields(self, table, bundle("replace"), "replace")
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

function LocalePrintStatement.buildTable(self: Statement, table: any)
	field(self, table, "value"):width(LCanvas().getTargetWidth() - Scl.scl(20)):padRight(3)
end

function LocalePrintStatement.build(self: Statement, builder: any): any
	return LExecutor.LocalePrintI.new(builder:var(self.value))
end

LocalePrintStatement.privileged = privileged

function LocalePrintStatement.category(_self: Statement): any
	return LCategory.world
end

return LStatements
