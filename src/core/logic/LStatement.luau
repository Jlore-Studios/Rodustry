--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/logic/LStatement.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: build(Table) is buildTable.

-- A statement is an intermediate representation of an instruction, to be used mostly in UI. Contains all relevant
-- variable information. Its kinds are in LStatements.
--
-- The translation:
-- - build(Table) is buildTable, and build(LAssembler) keeps its name. A class's simpleName field is Java's
--   getClass().getSimpleName().
-- - bundle(String) keeps its name, and bundle(Enum) is bundleEnum. fields is one function: a text is described when desc
--   isn't nil, and its nameAfterField is nil for the canvas's own choice.
-- - self:name() isn't called on a statement whose class has a field of that name: LStatement.name(self).
local Actions = require("../arc/scene/actions/Actions")
local Align = require("../arc/util/Align")
local ButtonGroup = require("../arc/scene/ui/ButtonGroup")
local Character = require("../java/Character")
local Color = require("../arc/graphics/Color")
local Core = require("../arc/Core")
local Element = require("../arc/scene/Element")
local Icon = require("../gen/Icon") :: any
local IntMap = require("../arc/struct/IntMap")
local Interp = require("../arc/math/Interp")
local JavaString = require("../java/JavaString")
local LCategory = require("./LCategory")
local Num = require("../java/Num")
local ObjectMap = require("../arc/struct/ObjectMap")
local Pal = require("../graphics/Pal")
local StringBuilder = require("../java/StringBuilder")
local Strings = require("../arc/util/Strings")
local Styles = require("../ui/Styles") :: any
local Table = require("../arc/scene/ui/layout/Table")
local Tex = require("../gen/Tex") :: any
local Tmp = require("../arc/util/Tmp")
local Vars = require("../Vars")

local f32 = Num.f32

local LStatement: { [string]: any } = { simpleName = "LStatement" }
LStatement.__index = LStatement

export type LStatement = any

-- What a button does that has its own listener: () -> {}.
local function NOTHING() end

local canvasModuleModule: any = nil
-- LCanvas, which uses the statements.
local function canvasModule(): any
	if canvasModuleModule == nil then
		canvasModuleModule = (require :: any)("./LCanvas")
	end
	return canvasModuleModule
end

LStatement.aligns = table.freeze({
	"topLeft",
	"top",
	"topRight",
	"left",
	"center",
	"right",
	"bottomLeft",
	"bottom",
	"bottomRight",
})
LStatement.nameToAlign = ObjectMap.of(
	"center",
	Align.center,
	"top",
	Align.top,
	"bottom",
	Align.bottom,
	"left",
	Align.left,
	"right",
	Align.right,
	"topLeft",
	Align.topLeft,
	"topRight",
	Align.topRight,
	"bottomLeft",
	Align.bottomLeft,
	"bottomRight",
	Align.bottomRight
)
LStatement.alignToName = IntMap.new()

LStatement.nameToAlign:each(function(k, v)
	LStatement.alignToName:put(v, k)
end)

function LStatement.buildTable(self: LStatement, _table: any)
	error(`AbstractMethodError: {self.simpleName}.buildTable`, 2)
end

function LStatement.build(self: LStatement, _builder: any): any
	error(`AbstractMethodError: {self.simpleName}.build`, 2)
end

function LStatement.category(_self: LStatement): any
	return LCategory.unknown
end

function LStatement.copy(self: LStatement): LStatement?
	local build = StringBuilder.new()
	self:write(build)
	--assume privileged when copying, because there's no way privileged instructions can appear here anyway, and the instructions get validated on load anyway
	local LAssembler = (require :: any)("./LAssembler")
	local read = LAssembler.read(build:toString(), true)
	return if read.size == 0 then nil else read:first()
end

function LStatement.useWrapping(_self: LStatement): boolean
	return true
end

function LStatement.hidden(_self: LStatement): boolean
	return false
end

-- Privileged instructions are only allowed in world processors.
function LStatement.privileged(_self: LStatement): boolean
	return false
end

-- If true, this statement is considered useless with privileged processors and is not allowed in them.
function LStatement.nonPrivileged(_self: LStatement): boolean
	return false
end

--protected methods are only for internal UI layout utilities

function LStatement.param(self: LStatement, label: any)
	local text = LStatement.name(self) .. "." .. (string.match(label:get():getText(), "^%s*(.-)%s*$") :: string)
	canvasModule().tooltip(label, text)
end

local NEWLINE, TAB, SPACE, QUOTE, HASH, SEMICOLON, BACKSLASH = 10, 9, 32, 34, 35, 59, 92
local LOWER_N, LOWER_U, LOWER_S, UNDERSCORE, APOSTROPHE = 110, 117, 115, 95, 39

-- True if the 4 characters at value[from..from+3] are all hex digits.
local function isHex(chars: buffer, from: number): boolean
	for i = from, from + 3 do
		if Character.digit(buffer.readu16(chars, 2 * i), 16) == -1 then
			return false
		end
	end
	return true
end

-- Sanitizes variable input strings from text fields into values that will not break logic parsing.
function LStatement.sanitize(value: string): string
	local chars, length = JavaString.toChars(value)
	local function at(i: number): number
		return buffer.readu16(chars, 2 * i)
	end
	if length == 0 then
		return "null"
	elseif length == 1 then
		local c = at(0)
		if c == QUOTE or c == SEMICOLON or c == SPACE or c == NEWLINE or c == TAB or c == HASH then
			return "invalid"
		end
		return value
	end

	local res = StringBuilder.new(length)
	if at(0) == QUOTE and at(length - 1) == QUOTE then
		res:appendChar(QUOTE)
		--escape characters that would otherwise break out of the string or corrupt it.
		local i = 1
		while i < length - 1 do
			local c = at(i)
			--exception: allow escape sequences in strings: \n, \", \\, uXXXX
			if c == BACKSLASH and i + 1 < length - 1 then
				local next = at(i + 1)
				if next == QUOTE or next == BACKSLASH or next == LOWER_N then
					res:appendChar(c):appendChar(next)
					i += 2 --consumed the escape target too
					continue
				elseif next == LOWER_U and i + 5 < length - 1 and isHex(chars, i + 2) then
					res:append(value, i, i + 6)
					i += 6 --consumed u and the 4 hex digits too
					continue
				end
			end
			if c == QUOTE then
				res:append('\\"')
			elseif c == BACKSLASH then
				res:append("\\\\")
			elseif c == NEWLINE then
				res:append("\\n")
			else
				res:appendChar(c)
			end
			i += 1
		end
		res:appendChar(QUOTE)
	else
		--otherwise, strip out/replace anything the tokenizer would treat as a delimiter or
		--comment start for an unquoted token: semicolons, spaces, quotes, tabs, newlines and '#'
		for i = 0, length - 1 do
			local c = at(i)
			if c == SEMICOLON then
				c = LOWER_S
			elseif c == QUOTE then
				c = APOSTROPHE
			elseif c == SPACE or c == TAB or c == NEWLINE or c == HASH then
				c = UNDERSCORE
			end
			res:appendChar(c)
		end
	end
	return res:toString()
end

local function logicLocalization(): boolean
	return Core.settings == nil or Core.settings:getBool("logiclocalization", true)
end

function LStatement.bundle(key: string): string
	if not logicLocalization() then
		return key
	end
	return Core.bundle:get("name.token." .. key, key)
end

local bundle = LStatement.bundle

local TRANSLATED = {
	["not"] = true,
	["and"] = true,
	["or"] = true,
	["b-and"] = true,
	xor = true,
	flip = true,
	always = true,
}

function LStatement.selectTranslate(text: string): string
	if TRANSLATED[text] and logicLocalization() then
		return bundle(text)
	end
	return text
end

-- The enums the editor offers, by upstream's class name.
local enumNames: { [any]: string }? = nil

-- Java's value.getClass().getSimpleName().toLowerCase() of an enum's constant.
function LStatement.enumName(value: any): string
	local names: { [any]: string } = enumNames or {}
	if enumNames == nil then
		local lazy: any = require
		local enums: { [string]: any } = {
			blockflag = lazy("../world/meta/BlockFlag"),
			conditionop = lazy("./ConditionOp"),
			contenttype = lazy("../ctype/ContentType"),
			cutsceneaction = lazy("./CutsceneAction"),
			fetchtype = lazy("./FetchType"),
			graphicstype = lazy("../world/blocks/logic/LogicDisplay").GraphicsType,
			laccess = lazy("./LAccess"),
			llocate = lazy("./LLocate"),
			lmarkercontrol = lazy("./LMarkerControl"),
			logicop = lazy("./LogicOp"),
			logicrule = lazy("./LogicRule"),
			lunitcontrol = lazy("./LUnitControl"),
			messagetype = lazy("./MessageType"),
			radarsort = lazy("./RadarSort"),
			radartarget = lazy("./RadarTarget"),
			tilelayer = lazy("./TileLayer"),
			querytype = { all = lazy("./QueryType").queryable },
		}
		for name, enum in enums do
			for _, constant in enum.all do
				names[constant] = name
			end
		end
		enumNames = names
	end
	return names[value] or error(`no editor enum has the constant {value.name}`, 2)
end

function LStatement.bundleEnum(value: any): string
	local class = LStatement.enumName(value)
	if class == "logicop" or class == "conditionop" then
		return LStatement.selectTranslate(value.symbol)
	end
	local labelKey = class .. ".label." .. string.lower(value.name)
	if logicLocalization() and Core.bundle:has(labelKey) then
		return Core.bundle:get(labelKey)
	end
	return value.name
end

function LStatement.field(_self: LStatement, table: any, value: string, setter: (string) -> ()): any
	return table
		:field(value, Styles.nodeField, function(s)
			setter(LStatement.sanitize(s))
		end)
		:size(180, 40)
		:pad(2)
		:color(table.color)
end

function LStatement.fields(
	self: LStatement,
	table: any,
	desc: string?,
	nameAfterField: boolean?,
	value: string,
	setter: (string) -> ()
): any
	if desc == nil then
		return self:field(table, value, setter):width(180)
	end
	if nameAfterField == nil then
		nameAfterField = canvasModule().isCompact()
	end

	local sub = Table.new()
	sub:setColor(table.color)
	table:add(sub)
	local width = 180
	local text = bundle(desc)
	local function param(label: any)
		self:param(label)
	end

	if nameAfterField then
		local result = self:field(sub, value, setter):width(width):padRight(4):left()
		sub:add(text):padRight(12):self(param)
		return result
	else
		sub:add(text):padLeft(10):self(param)
		return self:field(sub, value, setter):width(width):padRight(10):left()
	end
end

-- Adds color edit button
function LStatement.col(_self: LStatement, table: any, value: string, setter: (any) -> ()): any
	return table
		:buttonCons(function(b)
			b:image(Icon.pencilSmall)
			b:clicked(function()
				local current = Pal.accent:cpy()
				if string.sub(value, 1, 1) == "%" then
					local ok, parsed = pcall(Color.valueOf, string.sub(value, 2))
					if ok then
						current = parsed
					end
				end

				Vars.ui.picker:showColor(current, setter)
			end)
		end, Styles.logict, NOTHING)
		:size(40)
		:padLeft(-11)
		:color(table.color)
end

-- values are an enum's constants, or strings.
function LStatement.showSelect(
	_self: LStatement,
	b: any,
	values: { any },
	current: any,
	getter: (any) -> (),
	cols: number?,
	sizer: ((any) -> ())?
)
	local columns = cols or 4
	LStatement.showSelectTable(b, function(t, hide)
		local group = ButtonGroup.new()
		t:defaults():size(60, 38)

		for i, p in values do
			local isEnum = type(p) ~= "string"
			local cell = t:button(
				if isEnum then LStatement.bundleEnum(p) else bundle(p),
				Styles.logicTogglet,
				function()
					getter(p)
					hide()
				end
			)
			if isEnum then
				canvasModule().tooltipEnum(cell, p)
			end
			cell:checked(current == p):group(group)
			if sizer ~= nil then
				sizer(cell)
			end

			if i % columns == 0 then
				t:row()
			end
		end
	end)
end

function LStatement.fieldAlignSelect(
	_self: LStatement,
	t: any,
	get: () -> string,
	set: (string) -> (),
	hor: boolean,
	ver: boolean
)
	t:buttonCons(function(b)
		b:image(Icon.pencilSmall)
		b:clicked(function()
			local current = get()
			local align = if string.sub(current, 1, 1) == "@"
				then LStatement.nameToAlign:get(string.sub(current, 2), -1)
				else -1
			LStatement.showAlignSelect(b, align, function(chosen)
				set("@" .. LStatement.alignToName:get(chosen))
			end, hor, ver)
		end)
	end, Styles.logict, NOTHING)
		:size(40)
		:color(t.color)
		:left()
		:padLeft(-10)
end

function LStatement.showAlignSelect(b: any, current: number, setter: (number) -> (), hor: boolean, ver: boolean)
	LStatement.showSelectTable(b, function(t, hide)
		t:defaults():size(150, 40)

		local i = 0
		for _, align in LStatement.aligns do
			local val = LStatement.nameToAlign:get(align)
			if not hor and not Align.isCenterHorizontal(val) then
				continue
			end
			if not ver and not Align.isCenterVertical(val) then
				continue
			end
			t:button(bundle(align), Styles.logicTogglet, function()
				setter(val)
				hide()
			end)
				:checked(current == val)
				:grow()

			i += 1
			if i % 3 == 0 then
				t:row()
			end
		end
	end)
end

-- showSelectTable's table: no larger than the screen. Where the scene has a margin at its top or bottom (Roblox's top bar,
-- whose touches the game never hears), it stays out of that too.
local function shownHeight(): number
	local scene = Core.scene :: any
	return f32(Core.graphics:getHeight() - scene.marginTop - scene.marginBottom)
end

local SelectTable: any = setmetatable({}, Table)
SelectTable.__index = SelectTable
SelectTable.__newindex = (Element :: any).__newindex

function SelectTable.getPrefHeight(self: any): number
	return Num.min(Table.getPrefHeight(self), shownHeight())
end

function SelectTable.getPrefWidth(self: any): number
	return Num.min(Table.getPrefWidth(self), Core.graphics:getWidth())
end

function LStatement.showSelectTable(b: any, hideCons: (any, () -> ()) -> (), hideCallback: (() -> ())?)
	local t: any = setmetatable({}, SelectTable)
	Table.construct(t, Tex.paneSolid)
	t:margin(4)

	--triggers events behind the element to simulate deselection
	local hitter = Element.new()

	local function hide()
		Core.app:post(function()
			hitter:remove()
		end)
		t:actions({ Actions.fadeOut(f32(0.3), Interp.fade), Actions.remove() })
		if hideCallback ~= nil then
			hideCallback()
		end
	end

	hitter.fillParent = true
	hitter:tapped(hide)

	local scene = Core.scene :: any
	scene:add(hitter)
	scene:add(t)

	t:update(function()
		if b.parent == nil or not b:isDescendantOf(scene.root) then
			Core.app:post(function()
				hitter:remove()
				t:remove()
				if hideCallback ~= nil then
					hideCallback()
				end
			end)
			return
		end

		local at = b:localToStageCoordinates(Tmp.v1:set(f32(b:getWidth() / 2), f32(b:getHeight() / 2)))
		t:setPosition(at.x, at.y, Align.center)
		if t:getWidth() > scene:getWidth() then
			t:setWidth(Core.graphics:getWidth())
		end
		if t:getHeight() > shownHeight() then
			t:setHeight(shownHeight())
		end
		t:keepInStage()
		if t:getY(Align.top) > scene:getHeight() - scene.marginTop then
			t:setPosition(t:getX(Align.top), f32(scene:getHeight() - scene.marginTop), Align.top)
		elseif t:getY(Align.bottom) < scene.marginBottom then
			t:setPosition(t:getX(Align.bottom), scene.marginBottom, Align.bottom)
		end
		t:invalidateHierarchy()
		t:pack()
	end)
	t:actions({ Actions.alpha(0), Actions.fadeIn(f32(0.3), Interp.fade) })

	t:top()
		:paneCons(function(inner)
			inner:top()
			hideCons(inner, hide)
		end)
		:pad(0)
		:top()
		:scrollX(false)

	t:pack()
end

function LStatement.afterRead(_self: LStatement) end

local logicIOModule: any = nil

function LStatement.write(self: LStatement, builder: StringBuilder.StringBuilder)
	if logicIOModule == nil then
		logicIOModule = (require :: any)("./LogicIO")
	end
	local LogicIO = logicIOModule
	LogicIO.write(self, builder)
end

function LStatement.setupUI(_self: LStatement) end

function LStatement.saveUI(_self: LStatement) end

-- The class names are ASCII, so Java's toLowerCase(Locale.ROOT) of one is string.lower.
function LStatement.typeName(self: LStatement): string
	return (string.gsub(self.simpleName, "Statement", ""))
end

function LStatement.statementKey(self: LStatement): string
	return string.lower(self:typeName())
end

function LStatement.localizedName(self: LStatement): string
	local name = LStatement.name(self)
	if logicLocalization() then
		return Core.bundle:get("instruction." .. self:statementKey(), name)
	end
	return name
end

function LStatement.name(self: LStatement): string
	return Strings.insertSpaces(self:typeName())
end

return LStatement
