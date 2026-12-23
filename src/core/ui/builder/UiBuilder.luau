--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/ui/builder/UiBuilder.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: prop, str, num and bool take any value or a default; one color method.

-- Builder-style API for building dialogs on servers.
--
-- The translation:
-- - Java's nested classes are UiBuilder.NodeBuilder, UiBuilder.TableBuilder and so on, each with new(), and a subclass's
--   metatable is its parent class. A node is a NodeBuilder of its type (a UiKey) with its entries, a Seq of
--   { key, value }.
-- - An entry's value is a string, a number (Java's Float, rounded to one), a boolean or another NodeBuilder. prop's three
--   overloads are one method, which tells them apart by the value's type; so are color's (a Color or its hex).
-- - str(key), num(key) and bool(key) take an optional default, as Java's two-argument forms do. bool's is false.
-- - Arc's Scaling isn't ported, so scaling takes any enum constant and keeps its name.
local ArcRuntimeException = require("../../arc/util/ArcRuntimeException")
local JavaEnum = require("../../java/JavaEnum")
local Num = require("../../java/Num")
local Obj = require("../../java/Obj")
local Reads = require("../../arc/util/io/Reads")
local Seq = require("../../arc/struct/Seq")
local UiKey = require("./UiKey")
local Writes = require("../../arc/util/io/Writes")

local f32 = Num.f32

local UiBuilder = {}

-- UiDslParser makes these nodes, and UiDslWriter writes them, so each is required on first use.
local function parser(): any
	return (require :: any)("./UiDslParser")
end

local function writer(): any
	return (require :: any)("./UiDslWriter")
end

local Entry = {}
Entry.__index = Entry
UiBuilder.Entry = Entry

export type Entry = typeof(setmetatable({} :: { key: JavaEnum.Value, value: any }, Entry))

function Entry.new(key: JavaEnum.Value, value: any): Entry
	return table.freeze(setmetatable({
		key = key,
		value = if type(value) == "number" then f32(value) else value,
	}, Entry)) :: any
end

function Entry.toString(self: Entry): string
	local value = self.value
	local text = if type(value) == "number" then Num.floatToString(value) else Obj.toString(value)
	return `Entry\{key={self.key.name}, value={text}}`
end

Entry.__tostring = Entry.toString

local NodeBuilder = {}
NodeBuilder.__index = NodeBuilder
UiBuilder.NodeBuilder = NodeBuilder

export type NodeBuilder = typeof(setmetatable({} :: { type: JavaEnum.Value, entries: Seq.Seq }, NodeBuilder))

function NodeBuilder.construct(self: any, nodeType: JavaEnum.Value)
	self.type = nodeType
	self.entries = Seq.new()
end

-- Java's x instanceof NodeBuilder: whether x's class is NodeBuilder or descends from it.
function NodeBuilder.instanceOf(x: any): boolean
	if type(x) ~= "table" then
		return false
	end
	local class = getmetatable(x)
	while class ~= nil do
		if class == NodeBuilder then
			return true
		end
		class = getmetatable(class :: any)
	end
	return false
end

function NodeBuilder.prop(self: any, key: JavaEnum.Value, value: any): any
	self.entries:add(Entry.new(key, value))
	return self
end

function NodeBuilder.id(self: any, id: string): any
	return self:prop(UiKey.id, id)
end

function NodeBuilder.condition(self: any, cond: string): any
	return self:prop(UiKey.condition, cond)
end

function NodeBuilder.grow(self: any): any
	return self:prop(UiKey.grow, true)
end

function NodeBuilder.growX(self: any): any
	return self:prop(UiKey.growX, true)
end

function NodeBuilder.growY(self: any): any
	return self:prop(UiKey.growY, true)
end

function NodeBuilder.fill(self: any): any
	return self:prop(UiKey.fill, true)
end

function NodeBuilder.fillX(self: any): any
	return self:prop(UiKey.fillX, true)
end

function NodeBuilder.fillY(self: any): any
	return self:prop(UiKey.fillY, true)
end

function NodeBuilder.expand(self: any): any
	return self:prop(UiKey.expand, true)
end

function NodeBuilder.expandX(self: any): any
	return self:prop(UiKey.expandX, true)
end

function NodeBuilder.expandY(self: any): any
	return self:prop(UiKey.expandY, true)
end

function NodeBuilder.width(self: any, w: number): any
	return self:prop(UiKey.width, w)
end

function NodeBuilder.height(self: any, h: number): any
	return self:prop(UiKey.height, h)
end

function NodeBuilder.size(self: any, s: number): any
	return self:prop(UiKey.size, s)
end

function NodeBuilder.minWidth(self: any, w: number): any
	return self:prop(UiKey.minWidth, w)
end

function NodeBuilder.maxWidth(self: any, w: number): any
	return self:prop(UiKey.maxWidth, w)
end

function NodeBuilder.minHeight(self: any, h: number): any
	return self:prop(UiKey.minHeight, h)
end

function NodeBuilder.maxHeight(self: any, h: number): any
	return self:prop(UiKey.maxHeight, h)
end

function NodeBuilder.pad(self: any, p: number): any
	return self:prop(UiKey.pad, p)
end

function NodeBuilder.padTop(self: any, p: number): any
	return self:prop(UiKey.padTop, p)
end

function NodeBuilder.padLeft(self: any, p: number): any
	return self:prop(UiKey.padLeft, p)
end

function NodeBuilder.padBottom(self: any, p: number): any
	return self:prop(UiKey.padBottom, p)
end

function NodeBuilder.padRight(self: any, p: number): any
	return self:prop(UiKey.padRight, p)
end

function NodeBuilder.align(self: any, align: string): any
	return self:prop(UiKey.align, align)
end

function NodeBuilder.colspan(self: any, c: number): any
	return self:prop(UiKey.colspan, c)
end

function NodeBuilder.uniform(self: any): any
	return self:prop(UiKey.uniform, true)
end

function NodeBuilder.uniformX(self: any): any
	return self:prop(UiKey.uniformX, true)
end

function NodeBuilder.uniformY(self: any): any
	return self:prop(UiKey.uniformY, true)
end

-- Takes a Color or its hex.
function NodeBuilder.color(self: any, color: any): any
	return self:prop(UiKey.color, if type(color) == "string" then color else color:toString())
end

-- Java's private static writeEntry and readEntry.
local function writeEntry(out: Writes.Writes, e: Entry)
	out:s(e.key.ordinal)
	local value = e.value
	if type(value) == "string" then
		out:b(0)
		out:str(value)
	elseif type(value) == "number" then
		out:b(1)
		out:f(value)
	elseif type(value) == "boolean" then
		out:b(2)
		out:bool(value)
	elseif NodeBuilder.instanceOf(value) then
		out:b(3)
		value:write(out)
	else
		error(ArcRuntimeException.new(`Unsupported entry value type: {Obj.toString(value)}`))
	end
end

-- UiKey.all[ordinal], which throws in Java when there's no such constant.
local function keyAt(ordinal: number): JavaEnum.Value
	local key = UiKey.all[ordinal + 1]
	if key == nil then
		error(`ArrayIndexOutOfBoundsException: Index {ordinal} out of bounds for length {#UiKey.all}`, 0)
	end
	return key
end

local function readEntry(input: Reads.Reads): Entry
	local key = keyAt(input:us())
	local tag = input:ub()
	local value: any
	if tag == 0 then
		value = input:str()
	elseif tag == 1 then
		value = input:f()
	elseif tag == 2 then
		value = input:bool()
	elseif tag == 3 then
		value = NodeBuilder.read(input)
	else
		error(ArcRuntimeException.new(`Unknown entry value tag {tag}`))
	end
	return Entry.new(key, value)
end

function NodeBuilder.write(self: any, out: Writes.Writes)
	out:b(self.type.ordinal)
	NodeBuilder.writeEntries(out, self.entries)
end

function NodeBuilder.writeEntries(out: Writes.Writes, entries: Seq.Seq)
	out:s(entries.size)
	for _, e in entries do
		writeEntry(out, e)
	end
end

function NodeBuilder.read(input: Reads.Reads): any
	local nodeType = keyAt(input:ub())
	local node = NodeBuilder.create(nodeType)
	NodeBuilder.readEntries(input, node.entries)
	return node
end

function NodeBuilder.readEntries(input: Reads.Reads, entries: Seq.Seq)
	local count = input:us()
	for _ = 1, count do
		entries:add(readEntry(input))
	end
end

-- The class of each node type, filled in below.
local classes: { [JavaEnum.Value]: any } = {}

function NodeBuilder.create(nodeType: JavaEnum.Value): any
	local class = classes[nodeType]
	if class == nil then
		error(`Unknown node type {nodeType.name}`, 2)
	end
	return class.new()
end

-- The first value of key that is a string, or def.
function NodeBuilder.str(self: any, key: JavaEnum.Value, def: string?): string?
	for _, e in self.entries do
		if e.key == key and type(e.value) == "string" then
			return e.value
		end
	end
	return def
end

-- The first value of key that is a number, or def.
function NodeBuilder.num(self: any, key: JavaEnum.Value, def: number?): number?
	for _, e in self.entries do
		if e.key == key and type(e.value) == "number" then
			return e.value
		end
	end
	return def
end

-- The first value of key that is a boolean, or def, which is false when there's none.
function NodeBuilder.bool(self: any, key: JavaEnum.Value, def: boolean?): boolean
	for _, e in self.entries do
		if e.key == key and type(e.value) == "boolean" then
			return e.value
		end
	end
	return if def == nil then false else def
end

function NodeBuilder.toString(self: any): string
	return writer().write(self)
end

-- A subclass of parent for nodeType, with Java's constructor as new().
local function nodeClass(parent: any, nodeType: JavaEnum.Value): any
	local class: any = setmetatable({}, parent)
	class.__index = class
	class.__tostring = NodeBuilder.toString
	function class.new(): any
		local self = setmetatable({}, class)
		NodeBuilder.construct(self, nodeType)
		return self
	end
	classes[nodeType] = class
	return class
end

-- Shared behavior for node types that can contain children (table, pane).
local ContainerBuilder: any = setmetatable({}, NodeBuilder)
ContainerBuilder.__index = ContainerBuilder
UiBuilder.ContainerBuilder = ContainerBuilder

function ContainerBuilder.row(self: any): any
	self.entries:add(Entry.new(UiKey.row, true))
	return self
end

-- Generic nesting point - append any already-configured node as a child.
function ContainerBuilder.add(self: any, child: any): any
	self.entries:add(Entry.new(child.type, child))
	return self
end

local StackBuilder = nodeClass(ContainerBuilder, UiKey.stack)
UiBuilder.StackBuilder = StackBuilder

local TableBuilder = nodeClass(ContainerBuilder, UiKey.table)
UiBuilder.TableBuilder = TableBuilder

function TableBuilder.background(self: any, name: string): any
	return self:prop(UiKey.background, name)
end

function TableBuilder.margin(self: any, m: number): any
	return self:prop(UiKey.margin, m)
end

function TableBuilder.wrap(self: any, wrap: boolean): any
	return self:prop(UiKey.wrap, wrap)
end

local PaneBuilder = nodeClass(ContainerBuilder, UiKey.pane)
UiBuilder.PaneBuilder = PaneBuilder

function PaneBuilder.style(self: any, style: string): any
	return self:prop(UiKey.style, style)
end

local LabelBuilder = nodeClass(NodeBuilder, UiKey.label)
UiBuilder.LabelBuilder = LabelBuilder

function LabelBuilder.text(self: any, text: string): any
	return self:prop(UiKey.text, text)
end

function LabelBuilder.wrap(self: any): any
	return self:prop(UiKey.wrap, true)
end

function LabelBuilder.style(self: any, style: string): any
	return self:prop(UiKey.style, style)
end

function LabelBuilder.labelAlign(self: any, align: string): any
	return self:prop(UiKey.labelAlign, align)
end

local ImageBuilder = nodeClass(NodeBuilder, UiKey.image)
UiBuilder.ImageBuilder = ImageBuilder

function ImageBuilder.region(self: any, region: string): any
	return self:prop(UiKey.region, region)
end

function ImageBuilder.placeholder(self: any, placeholder: string): any
	return self:prop(UiKey.placeholder, placeholder)
end

function ImageBuilder.scaling(self: any, scaling: JavaEnum.Value): any
	return self:prop(UiKey.scaling, scaling.name)
end

local ButtonBuilder = nodeClass(NodeBuilder, UiKey.button)
UiBuilder.ButtonBuilder = ButtonBuilder

function ButtonBuilder.text(self: any, text: string): any
	return self:prop(UiKey.text, text)
end

function ButtonBuilder.icon(self: any, icon: string): any
	return self:prop(UiKey.icon, icon)
end

function ButtonBuilder.placeholder(self: any, placeholder: string): any
	return self:prop(UiKey.placeholder, placeholder)
end

function ButtonBuilder.style(self: any, style: string): any
	return self:prop(UiKey.style, style)
end

function ButtonBuilder.clicked(self: any, result: string): any
	return self:prop(UiKey.clicked, result)
end

function ButtonBuilder.disabled(self: any, disabled: boolean): any
	return self:prop(UiKey.disabled, disabled)
end

function ButtonBuilder.group(self: any, group: string): any
	return self:prop(UiKey.group, group)
end

function ButtonBuilder.checked(self: any, checked: boolean): any
	return self:prop(UiKey.checked, checked)
end

local ImageButtonBuilder = nodeClass(NodeBuilder, UiKey.imageButton)
UiBuilder.ImageButtonBuilder = ImageButtonBuilder

function ImageButtonBuilder.icon(self: any, icon: string): any
	return self:prop(UiKey.icon, icon)
end

function ImageButtonBuilder.placeholder(self: any, placeholder: string): any
	return self:prop(UiKey.placeholder, placeholder)
end

function ImageButtonBuilder.style(self: any, style: string): any
	return self:prop(UiKey.style, style)
end

function ImageButtonBuilder.clicked(self: any, result: string): any
	return self:prop(UiKey.clicked, result)
end

function ImageButtonBuilder.disabled(self: any, disabled: boolean): any
	return self:prop(UiKey.disabled, disabled)
end

function ImageButtonBuilder.group(self: any, group: string): any
	return self:prop(UiKey.group, group)
end

function ImageButtonBuilder.checked(self: any, checked: boolean): any
	return self:prop(UiKey.checked, checked)
end

local FieldBuilder = nodeClass(NodeBuilder, UiKey.field)
UiBuilder.FieldBuilder = FieldBuilder

function FieldBuilder.text(self: any, text: string): any
	return self:prop(UiKey.text, text)
end

function FieldBuilder.hint(self: any, hint: string): any
	return self:prop(UiKey.hint, hint)
end

function FieldBuilder.maxLength(self: any, length: number): any
	return self:prop(UiKey.maxLength, length)
end

function FieldBuilder.style(self: any, style: string): any
	return self:prop(UiKey.style, style)
end

function FieldBuilder.enter(self: any, result: string): any
	return self:prop(UiKey.enter, result)
end

function FieldBuilder.disabled(self: any, disabled: boolean): any
	return self:prop(UiKey.disabled, disabled)
end

local CheckBuilder = nodeClass(NodeBuilder, UiKey.check)
UiBuilder.CheckBuilder = CheckBuilder

function CheckBuilder.text(self: any, text: string): any
	return self:prop(UiKey.text, text)
end

function CheckBuilder.checked(self: any, checked: boolean): any
	return self:prop(UiKey.checked, checked)
end

function CheckBuilder.style(self: any, style: string): any
	return self:prop(UiKey.style, style)
end

function CheckBuilder.disabled(self: any, disabled: boolean): any
	return self:prop(UiKey.disabled, disabled)
end

function CheckBuilder.group(self: any, group: string): any
	return self:prop(UiKey.group, group)
end

local SliderBuilder = nodeClass(NodeBuilder, UiKey.slider)
UiBuilder.SliderBuilder = SliderBuilder

function SliderBuilder.min(self: any, min: number): any
	return self:prop(UiKey.min, min)
end

function SliderBuilder.max(self: any, max: number): any
	return self:prop(UiKey.max, max)
end

function SliderBuilder.step(self: any, step: number): any
	return self:prop(UiKey.step, step)
end

function SliderBuilder.defaultValue(self: any, value: number): any
	return self:prop(UiKey.defaultValue, value)
end

function SliderBuilder.style(self: any, style: string): any
	return self:prop(UiKey.style, style)
end

function SliderBuilder.disabled(self: any, disabled: boolean): any
	return self:prop(UiKey.disabled, disabled)
end

local SpaceBuilder = nodeClass(NodeBuilder, UiKey.space)
UiBuilder.SpaceBuilder = SpaceBuilder

local DefaultsBuilder = nodeClass(NodeBuilder, UiKey.defaults)
UiBuilder.DefaultsBuilder = DefaultsBuilder

local ButtonTableBuilder = nodeClass(ContainerBuilder, UiKey.buttonTable)
UiBuilder.ButtonTableBuilder = ButtonTableBuilder

function ButtonTableBuilder.style(self: any, style: string): any
	return self:prop(UiKey.style, style)
end

function ButtonTableBuilder.clicked(self: any, result: string): any
	return self:prop(UiKey.clicked, result)
end

function ButtonTableBuilder.margin(self: any, m: number): any
	return self:prop(UiKey.margin, m)
end

function ButtonTableBuilder.disabled(self: any, disabled: boolean): any
	return self:prop(UiKey.disabled, disabled)
end

function ButtonTableBuilder.group(self: any, group: string): any
	return self:prop(UiKey.group, group)
end

function ButtonTableBuilder.checked(self: any, checked: boolean): any
	return self:prop(UiKey.checked, checked)
end

-- Java's static factories, meant to be imported.
function UiBuilder.parse(source: string): any
	return parser().parse(source)
end

function UiBuilder.table(): any
	return TableBuilder.new()
end

function UiBuilder.stack(): any
	return StackBuilder.new()
end

function UiBuilder.pane(): any
	return PaneBuilder.new()
end

function UiBuilder.label(text: string): any
	return LabelBuilder.new():text(text)
end

function UiBuilder.image(region: string?): any
	local builder = ImageBuilder.new()
	return if region == nil then builder else builder:region(region)
end

function UiBuilder.button(text: string): any
	return ButtonBuilder.new():text(text)
end

function UiBuilder.imageButton(icon: string): any
	return ImageButtonBuilder.new():icon(icon)
end

function UiBuilder.field(text: string): any
	return FieldBuilder.new():text(text)
end

function UiBuilder.check(text: string?): any
	local builder = CheckBuilder.new()
	return if text == nil then builder else builder:text(text)
end

function UiBuilder.slider(min: number, max: number, step: number): any
	return SliderBuilder.new():min(min):max(max):step(step)
end

function UiBuilder.space(): any
	return SpaceBuilder.new()
end

function UiBuilder.defaults(): any
	return DefaultsBuilder.new()
end

function UiBuilder.buttonTable(): any
	return ButtonTableBuilder.new()
end

return UiBuilder
