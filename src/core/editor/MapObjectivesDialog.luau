--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/editor/MapObjectivesDialog.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: reflection is Class's, with the fields' annotations in a table here.

-- Edits a map's objectives, on a MapObjectivesCanvas. What an objective or a marker is set to is asked for by its fields:
-- an interpreter for each type adds what shows and sets a value to a table, and a provider makes a new value.
--
-- The translation:
-- - A class is a java/Class, and a FieldInterpreter and a FieldProvider are functions. An annotation is its name, and the
--   one that stands for none, Override, is nil here: hasInterpreter(type) and hasInterpreter(anno, type) are one.
-- - ANNOTATIONS has what the fields of MapObjectives' classes are annotated with, which ClassData doesn't.
-- - TypeInfo.new takes a Field, a Class, or a Class and the TypeInfo of its elements. What a generic type's parameters
--   are is the Field's to say, so getParam and raw(Type) have no counterpart.
-- - show(Seq, Cons) is showObjectives, as Dialog's show also takes two arguments. name(...) is addName, as name is an
--   element's field.
-- - LStatement's showAlignSelect fills the logic editor's own tables, so the one here fills the scene's.
local Align = require("../arc/util/Align")
local Actions = require("../arc/scene/actions/Actions")
local BaseDialog: any = require("../ui/dialogs/BaseDialog")
local Blocks: any = require("../content/Blocks")
local Class = require("../java/Class")
local Color = require("../arc/graphics/Color")
local ContentType = require("../ctype/ContentType")
local Core = require("../arc/Core")
local Element: any = require("../arc/scene/Element")
local HandCursorListener = require("../arc/scene/event/HandCursorListener")
local Icon = require("../gen/Icon")
local Image = require("../arc/scene/ui/Image")
local Interp = require("../arc/math/Interp")
local Items: any = require("../content/Items")
local JsonIO = require("../io/JsonIO")
local KeyCode = require("../arc/input/KeyCode")
local LStatement = require("../logic/LStatement")
local Log = require("../arc/util/Log")
local MapObjectives: any = require("../game/MapObjectives")
local MapObjectivesCanvas = require("./MapObjectivesCanvas")
local Mathf = require("../arc/math/Mathf")
local Num = require("../java/Num")
local Obj = require("../java/Obj")
local Pal = require("../graphics/Pal")
local Point2 = require("../arc/math/geom/Point2")
local Scaling = require("../arc/util/Scaling")
local Seq = require("../arc/struct/Seq")
local Strings = require("../arc/util/Strings")
local Styles = require("../ui/Styles")
local Table: any = require("../arc/scene/ui/layout/Table")
local Team = require("../game/Team")
local Tex = require("../gen/Tex")
local TextField = require("../arc/scene/ui/TextField")
local Throwable = require("../java/Throwable")
local Tmp = require("../arc/util/Tmp")
local UnitTypes: any = require("../content/UnitTypes")
local Vars = require("../Vars")
local Vec2 = require("../arc/math/geom/Vec2")

local f32 = Num.f32
local idiv = Num.idiv
local toInt = Num.toInt
local TextFieldFilter = TextField.TextFieldFilter

local OBJ_WIDTH, OBJ_HEIGHT, BOUNDS =
	MapObjectivesCanvas.objWidth, MapObjectivesCanvas.objHeight, MapObjectivesCanvas.bounds

local MapObjectivesDialog: any = setmetatable({}, BaseDialog)
MapObjectivesDialog.__index = MapObjectivesDialog
MapObjectivesDialog.__newindex = BaseDialog.__newindex

export type MapObjectivesDialog = any

type Class = any
type Field = any
type Cons = (any) -> ()
-- Builds the interpreter for (not-necessarily) a possibly annotated field. Implementations must add exactly 2 columns to
-- the table. name may be empty. If remover isn't nil, this interpreter should add a button that invokes it to signal
-- element removal. If indexer isn't nil, this interpreter should add 2 buttons that invoke it to signal element
-- rearrangement: true swaps the element with the previous index, false with the next.
export type FieldInterpreter = (
	cont: any,
	name: string,
	type: any,
	field: Field?,
	remover: (() -> ())?,
	indexer: ((boolean) -> ())?,
	get: () -> any,
	set: Cons
) -> ()
export type FieldProvider = (type: any, cons: Cons) -> ()

-- Each field's runtime annotations that MapObjectives has, in order, by the class that declares it. Alignment's hor() and
-- ver() are what follows its name.
local ANNOTATIONS: { [string]: { [string]: { string } } } = {
	MapObjective = {
		details = { "Multiline" },
		completionLogicCode = { "LogicCode" },
		flagsAdded = { "Unordered" },
		flagsRemoved = { "Unordered" },
	},
	ResearchObjective = { content = { "Researchable" } },
	ProduceObjective = { content = { "Researchable" } },
	BuildCountObjective = { block = { "Synthetic" } },
	TimerObjective = { text = { "Multiline" }, duration = { "Second" } },
	DestroyBlockObjective = { block = { "Synthetic" } },
	DestroyBlocksObjective = { positions = { "Unordered" }, block = { "Synthetic" } },
	FlagObjective = { text = { "Multiline" } },
	ObjectiveMarker = { world = { "IndexBool" }, minimap = { "IndexBool" }, light = { "IndexBool" } },
	PosMarker = { pos = { "TilePos" } },
	ShapeTextMarker = {
		text = { "Multiline" },
		flags = { "LabelFlag" },
		textAlign = { "Alignment" },
		lineAlign = { "Alignment" },
	},
	TextMarker = {
		text = { "Multiline" },
		flags = { "LabelFlag" },
		textAlign = { "Alignment" },
		lineAlign = { "Alignment" },
	},
	LineMarker = { endPos = { "TilePos" } },
	QuadMarker = { vertices = { "Vertices" } },
}

-- Alignment's ver() is false on these fields, and true on the rest, as hor() is on all.
local NOT_VERTICAL = { lineAlign = true }

local NONE: { string } = {}

-- Field.getDeclaredAnnotations: the names of what the field is annotated with, of what MapObjectives has.
function MapObjectivesDialog.getAnnotations(field: Field): { string }
	local simpleName = string.match(field.declaringClass.name, "^mindustry%.game%.MapObjectives%$(.+)$")
	local fields = if simpleName ~= nil then ANNOTATIONS[simpleName] else nil
	return if fields ~= nil then fields[field.name] or NONE else NONE
end

-- Alignment.ver() of a field that has one. hor() is true on each.
function MapObjectivesDialog.isVertical(field: Field): boolean
	return not NOT_VERTICAL[field.name]
end

-- Field.isAnnotationPresent.
local function isAnnotationPresent(field: any, anno: string): boolean
	return table.find(MapObjectivesDialog.getAnnotations(field), anno) ~= nil
end

-- What Java's catch holds, but for "not yet ported", which is raised again.
local function caught(thrown: any): any
	local e = Throwable.of(thrown)
	if string.find(e:printStackTrace(), "[Nn]ot yet ported") then
		error(thrown, 0)
	end
	return e
end

local INT, FLOAT, BOOLEAN, BYTE =
	Class.forName("int"), Class.forName("float"), Class.forName("boolean"), Class.forName("byte")
local SEQ, OBJECT_MAP = Class.forName("arc.struct.Seq"), Class.forName("arc.struct.ObjectMap")
local OBJECT, OBJECTS = Class.forName("java.lang.Object"), Class.forName("[Ljava.lang.Object;")

local OVERRIDE = "Override"

-- Defines default value providers.
local providers: { [Class]: FieldProvider } = {}
-- Maps annotation type with its field parsers. Non-annotated fields are mapped with Override.
local interpreters: { [string]: { [Class]: FieldInterpreter } } = {}

local PRIMITIVES = {
	Boolean = "boolean",
	Byte = "byte",
	Character = "char",
	Short = "short",
	Integer = "int",
	Long = "long",
	Float = "float",
	Double = "double",
}

function MapObjectivesDialog.unbox(boxed: Class): Class
	local primitive = PRIMITIVES[boxed:getSimpleName()]
	return if primitive ~= nil then Class.forName(primitive) else boxed
end
local unbox = MapObjectivesDialog.unbox

-- TypeInfo ----------------------------------------------------------------------------------------------------------

-- Stores parameterized or array type information for convenience.
-- For A[]: raw is A[], element is A, key is nil. For Seq<A>: raw is Seq, element is A, key is nil. For ObjectMap<A, B>:
-- raw is ObjectMap, element is B, key is A.
local TypeInfo = {}
TypeInfo.__index = TypeInfo
MapObjectivesDialog.TypeInfo = TypeInfo

-- new(field), new(raw), and new(raw, element), to be used with care.
function TypeInfo.new(a: any, element: any): any
	local self: any = setmetatable({}, TypeInfo)
	if element ~= nil then
		self.raw = unbox(a)
		self.element = element
		return self
	end
	local isClass = Class.isInstanceOfClass(a)
	local raw = if isClass then a else a:getType()
	self.raw = unbox(raw)
	if raw:isArray() then
		self.element = TypeInfo.new(raw:getComponentType())
	elseif SEQ:isAssignableFrom(raw) then
		self.element = TypeInfo.new(if isClass then OBJECT else a.elementType or OBJECT)
	elseif OBJECT_MAP:isAssignableFrom(raw) then
		self.key = TypeInfo.new(if isClass then OBJECT else a.keyType or OBJECT)
		self.element = TypeInfo.new(if isClass then OBJECT else a.elementType or OBJECT)
	end
	return self
end

-- The registry ------------------------------------------------------------------------------------------------------

-- setInterpreter(type, interpreter), and setInterpreter(anno, type, interpreter).
function MapObjectivesDialog.setInterpreter(a: any, b: any, c: any)
	local anno, type, interpreter = a, b, c
	if c == nil then
		anno, type, interpreter = OVERRIDE, a, b
	end
	local parsers = interpreters[anno]
	if parsers == nil then
		parsers = {}
		interpreters[anno] = parsers
	end
	parsers[type] = interpreter
end
local setInterpreter = MapObjectivesDialog.setInterpreter

-- hasInterpreter(type), and hasInterpreter(anno, type).
function MapObjectivesDialog.hasInterpreter(a: any, b: any): boolean
	local anno, type = a, b
	if b == nil then
		anno, type = OVERRIDE, a
	end
	local parsers = interpreters[anno]
	return parsers ~= nil and parsers[unbox(type)] ~= nil
end
local hasInterpreter = MapObjectivesDialog.hasInterpreter

-- getInterpreter(type), and getInterpreter(anno, type).
function MapObjectivesDialog.getInterpreter(a: any, b: any): FieldInterpreter
	local anno, type = a, b
	if b == nil then
		anno, type = OVERRIDE, a
	end
	if hasInterpreter(anno, type) then
		return interpreters[anno][unbox(type)]
	elseif hasInterpreter(OVERRIDE, type) then
		return interpreters[OVERRIDE][unbox(type)]
	elseif type:isArray() and not type:getComponentType():isPrimitive() then
		return if hasInterpreter(anno, OBJECTS) then interpreters[anno][OBJECTS] else interpreters[OVERRIDE][OBJECTS]
	else
		error(`IllegalArgumentException: Interpreter for type {type:toString()} not set up yet.`, 0)
	end
end
local getInterpreter = MapObjectivesDialog.getInterpreter

function MapObjectivesDialog.setProvider(type: Class, provider: FieldProvider)
	providers[unbox(type)] = provider
end
local setProvider = MapObjectivesDialog.setProvider

function MapObjectivesDialog.hasProvider(type: Class): boolean
	return providers[unbox(type)] ~= nil
end

function MapObjectivesDialog.getProvider(type: Class): FieldProvider
	return providers[unbox(type)]
		or error(`IllegalArgumentException: Provider for type {type:toString()} not set up yet.`, 0)
end
local getProvider = MapObjectivesDialog.getProvider

-- What interpreters are made of -------------------------------------------------------------------------------------

-- The buttons that remove a value from a list and move it in it. last: whether the last button is padded too.
local function listButtons(t: any, remover: (() -> ())?, indexer: ((boolean) -> ())?)
	if remover ~= nil then
		t:button(Icon.trash, Styles.emptyi, remover):fill():padRight(4)
	end
	if indexer ~= nil then
		t:button(Icon.upOpen, Styles.emptyi, function()
			indexer(true)
		end)
			:fill()
			:padRight(4)
		t:button(Icon.downOpen, Styles.emptyi, function()
			indexer(false)
		end)
			:fill()
			:padRight(4)
	end
end

function MapObjectivesDialog.addName(cont: any, name: string, remover: (() -> ())?, indexer: ((boolean) -> ())?)
	if indexer ~= nil or remover ~= nil then
		cont:tableCons(function(t)
			listButtons(t, remover, indexer)
		end):fill()
	else
		cont:add(name .. ": ")
	end
end
local addName = MapObjectivesDialog.addName

function MapObjectivesDialog.defaultInterpreter(): FieldInterpreter
	return function(cont, name: string, type, _field, remover, indexer, get, _set)
		cont:tableCons(function(main)
			main:margin(0, 10, 0, 10)
			local header = main:table(Tex.button, function(t: any)
				t:left()
				t:margin(10)

				if #name > 0 then
					t:add(name):color(Pal.accent)
				end
				t:add():growX()

				local remove: any = nil
				if remover ~= nil then
					remove = t:button(Icon.trash, Styles.emptyi, remover):fill()
				end
				if indexer ~= nil then
					if remove ~= nil then
						remove:padRight(4)
					end
					t:button(Icon.upOpen, Styles.emptyi, function()
						indexer(true)
					end)
						:fill()
						:padRight(4)
					t:button(Icon.downOpen, Styles.emptyi, function()
						indexer(false)
					end):fill()
				end
			end)
				:growX()
				:height(46)
				:pad(0, -10, -0, -10)
				:get()

			main:row()
				:table(Tex.button, function(t: any)
					t:left()
					t:top():margin(10):marginTop(20)

					t:defaults():minHeight(40):left()
					local obj = get()

					local i = 0
					for _, e in JsonIO.json:getFields(type.raw):values() do
						if i > 0 then
							t:row()
						end
						i += 1

						local f = e.field
						local ft = f:getType()

						if
							f.access ~= "public "
							or (f.final and (ft.name == "java.lang.String" or unbox(ft):isPrimitive()))
						then
							continue
						end

						local anno: string? = nil
						for _, a in MapObjectivesDialog.getAnnotations(f) do
							if hasInterpreter(a, ft) then
								anno = a
								break
							end
						end
						getInterpreter(anno or OVERRIDE, ft)(
							t,
							f:getName(),
							TypeInfo.new(f),
							f,
							nil,
							nil,
							function()
								return f:get(obj)
							end,
							if f.final
								then function() end
								else function(res)
									f:set(obj, res)
								end
						)
					end
				end)
				:padTop(-10)
				:growX()
				:fillY()

			header:toFront()
		end)
			:growX()
			:fillY()
			:pad(4)
			:colspan(2)
	end
end

-- type: a ContentType, or nil for all of them that can be unlocked.
function MapObjectivesDialog.showContentSelect(type: any, cons: Cons, check: (any) -> boolean)
	local dialog = BaseDialog.new("")
	dialog.cont
		:paneCons(Styles.noBarPane, function(t)
			local i = 0
			local content = Vars.content
			for _, c in
				if type == nil
					then content
						:blocks()
						:copy()
						:addAll(content:items())
						:addAll(content:liquids())
						:addAll(content:units())
					else content:getBy(type)
			do
				if c:isHidden() or not check(c) then
					continue
				end
				t:image(if c == Blocks.air then Icon.none:getRegion() else c.uiIcon)
					:size(Vars.iconMed)
					:pad(3)
					:scaling(Scaling.fit)
					:with(function(b)
						b:addListener(HandCursorListener.new())
					end)
					:tooltip(c.localizedName)
					:get()
					:clicked(function()
						cons(c)
						dialog:hide()
					end)

				i += 1
				if i % 10 == 0 then
					t:row()
				end
			end
		end)
		:fill()

	dialog:closeOnBack()
	dialog:show()
end
local showContentSelect = MapObjectivesDialog.showContentSelect

-- showTeamSelect(cons), and showTeamSelect(allowNull, cons).
function MapObjectivesDialog.showTeamSelect(a: any, b: Cons?)
	local allowNull = b ~= nil and a
	local cons: Cons = if b == nil then a else b
	local dialog = BaseDialog.new("")

	dialog.cont:defaults():size(40):pad(4)

	if allowNull then
		dialog.cont
			:button(Icon.cancel, Styles.emptyi, function()
				cons(nil)
				dialog:hide()
			end)
			:tooltip("@none")
	end

	for _, team in Team.baseTeams do
		dialog.cont
			:image(Tex.whiteui)
			:color(team.color)
			:with(function(i)
				i:addListener(HandCursorListener.new())
			end)
			:tooltip(team:localized())
			:get()
			:clicked(function()
				cons(team)
				dialog:hide()
			end)
	end

	dialog:closeOnBack()
	dialog:show()
end
local showTeamSelect = MapObjectivesDialog.showTeamSelect

-- LStatement.showSelectTable's table: no larger than the screen.
local SelectTable: any = setmetatable({}, Table)
SelectTable.__index = SelectTable
SelectTable.__newindex = Element.__newindex

function SelectTable.getPrefHeight(self: any): number
	return math.min(Table.getPrefHeight(self), Core.graphics:getHeight())
end

function SelectTable.getPrefWidth(self: any): number
	return math.min(Table.getPrefWidth(self), Core.graphics:getWidth())
end

-- LStatement.showSelectTable.
local function showSelectTable(b: any, hideCons: (any, () -> ()) -> ())
	local t = setmetatable({}, SelectTable) :: any
	Table.construct(t, Tex.paneSolid)
	t:margin(4)

	-- triggers events behind the element to simulate deselection
	local hitter = Element.new()

	local function hide()
		Core.app:post(function()
			hitter:remove()
		end)
		t:actions({ Actions.fadeOut(f32(0.3), Interp.fade), Actions.remove() })
	end

	hitter.fillParent = true
	hitter:tapped(hide)

	Core.scene:add(hitter)
	Core.scene:add(t)

	t:update(function()
		if b.parent == nil or not b:isDescendantOf(Core.scene.root) then
			Core.app:post(function()
				hitter:remove()
				t:remove()
			end)
			return
		end

		local at = Tmp.v1
		b:localToStageCoordinates(at:set(f32(b:getWidth() / 2), f32(b:getHeight() / 2)))
		t:setPosition(at.x, at.y, Align.center)
		if t:getWidth() > Core.scene:getWidth() then
			t:setWidth(Core.graphics:getWidth())
		end
		if t:getHeight() > Core.scene:getHeight() then
			t:setHeight(Core.graphics:getHeight())
		end
		t:keepInStage()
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

-- LStatement.showAlignSelect.
local function showAlignSelect(b: any, current: number, setter: (number) -> (), hor: boolean, ver: boolean)
	showSelectTable(b, function(t, hide)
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
			t:button(LStatement.bundle(align), Styles.logicTogglet, function()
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

-- The interpreters --------------------------------------------------------------------------------------------------

local function objective(name: string): Class
	return Class.forName(`mindustry.game.MapObjectives${name}`)
end

-- Default un-annotated field interpreters.
local STRING = Class.forName("java.lang.String")
setProvider(STRING, function(_type, cons)
	cons("")
end)
setInterpreter(STRING, function(cont, name, _type, field, remover, indexer, get, set)
	addName(cont, name, remover, indexer)

	if field ~= nil and isAnnotationPresent(field, "Multiline") then
		cont:area(get(), set):height(100):growX()
	elseif field ~= nil and isAnnotationPresent(field, "LogicCode") then
		cont:buttonCons(function(b)
			b:image(Icon.pencil):size(Vars.iconSmall)
		end, function()
			Vars.ui.logic:show(get(), nil, true, set)
		end):pad(4)
	else
		cont:field(get(), set):growX()
	end
end)

setProvider(BOOLEAN, function(_type, cons)
	cons(false)
end)
setInterpreter(BOOLEAN, function(cont, name, _type, _field, remover, indexer, get, set)
	addName(cont, name, remover, indexer)
	cont:check("", get(), set):growX():fillY():get():getLabelCell():growX()
end)

setProvider(BYTE, function(_type, cons)
	cons(0)
end)
setInterpreter(BYTE, function(cont, name, _type, _field, remover, indexer, get, set)
	addName(cont, name, remover, indexer)
	cont:field(tostring(get()), function(str)
		set(Num.int8(Strings.parseInt(str)))
	end)
		:growX()
		:fillY()
		:valid(Strings.canParseInt)
		:get()
		:setFilter(TextFieldFilter.digitsOnly)
end)

setProvider(INT, function(_type, cons)
	cons(0)
end)
setInterpreter(INT, function(cont, name, _type, _field, remover, indexer, get, set)
	addName(cont, name, remover, indexer)
	cont:field(tostring(get()), function(str)
		set(Strings.parseInt(str))
	end)
		:growX()
		:fillY()
		:valid(Strings.canParseInt)
		:get()
		:setFilter(TextFieldFilter.digitsOnly)
end)

setProvider(FLOAT, function(_type, cons)
	cons(0)
end)
setInterpreter(FLOAT, function(cont, name, _type, field, remover, indexer, get: () -> number, set)
	local mult = 1
	if field ~= nil then
		if isAnnotationPresent(field, "Second") then
			mult = 60
		elseif isAnnotationPresent(field, "TilePos") then
			mult = 8
		end
	end

	addName(cont, name, remover, indexer)
	cont:field(Num.floatToString(f32(get() / mult)), function(str)
		set(f32(Strings.parseFloat(str) * mult))
	end)
		:growX()
		:fillY()
		:valid(Strings.canParseFloat)
		:get()
		:setFilter(TextFieldFilter.floatsOnly)
end)

-- A button with the content's icon, that asks for another. pick: opens what asks.
local function contentButton(cont: any, get: () -> any, fit: boolean, pick: () -> ())
	cont:tableCons(function(t)
		t:left()
			:buttonCons(function(b)
				local cell = b:image():size(Vars.iconSmall)
				if fit then
					cell:scaling(Scaling.fit)
				end
				cell:update(function(i)
					i:setDrawable(get().uiIcon)
				end)
			end, pick)
			:fill()
			:pad(4)
	end)
		:growX()
		:fillY()
end

local function always(_content: any): boolean
	return true
end

local UNLOCKABLE = Class.forName("mindustry.ctype.UnlockableContent")
setProvider(UNLOCKABLE, function(_type, cons)
	cons(Blocks.coreShard)
end)
setInterpreter(UNLOCKABLE, function(cont, name, _type, field, remover, indexer, get, set)
	addName(cont, name, remover, indexer)
	contentButton(cont, get, true, function()
		showContentSelect(nil, set, function(b)
			return (field ~= nil and not isAnnotationPresent(field, "Researchable")) or b.techNode ~= nil
		end)
	end)
end)

local BLOCK = Class.forName("mindustry.world.Block")
setProvider(BLOCK, function(_type, cons)
	cons(Blocks.copperWall)
end)
setInterpreter(BLOCK, function(cont, name, _type, field, remover, indexer, get, set)
	addName(cont, name, remover, indexer)
	contentButton(cont, get, false, function()
		showContentSelect(ContentType.block, set, function(b)
			return (field ~= nil and not isAnnotationPresent(field, "Synthetic")) or b:synthetic()
		end)
	end)
end)

local ITEM = Class.forName("mindustry.type.Item")
setProvider(ITEM, function(_type, cons)
	cons(Items.copper)
end)
setInterpreter(ITEM, function(cont, name, _type, _field, remover, indexer, get, set)
	addName(cont, name, remover, indexer)
	contentButton(cont, get, false, function()
		showContentSelect(ContentType.item, set, always)
	end)
end)

local UNIT_TYPE = Class.forName("mindustry.type.UnitType")
setProvider(UNIT_TYPE, function(_type, cons)
	cons(UnitTypes.dagger)
end)
setInterpreter(UNIT_TYPE, function(cont, name, _type, _field, remover, indexer, get, set)
	addName(cont, name, remover, indexer)
	contentButton(cont, get, false, function()
		showContentSelect(ContentType.unit, set, always)
	end)
end)

local TEAM = Class.forName("mindustry.game.Team")
setProvider(TEAM, function(_type, cons)
	cons(Team.sharded)
end)
setInterpreter(TEAM, function(cont, name, _type, _field, remover, indexer, get, set)
	addName(cont, name, remover, indexer)
	cont:tableCons(function(t)
		t:left()
			:buttonCons(
				function(b)
					b:image(Tex.whiteui):size(Vars.iconSmall):update(function(i)
						i:setColor(get().color)
					end)
				end,
				Styles.squarei,
				function()
					showTeamSelect(set)
				end
			)
			:fill()
			:pad(4)
	end)
		:growX()
		:fillY()
end)

local COLOR = Class.forName("arc.graphics.Color")
setProvider(COLOR, function(_type, cons)
	cons(Pal.accent:cpy())
end)
setInterpreter(COLOR, function(cont, name, _type, _field, remover, indexer, get, set)
	local out = get()

	addName(cont, name, remover, indexer)
	cont:tableCons(function(t)
		t:left()
			:buttonCons(
				function(b)
					local shown = Image.new(Tex.whiteui)
					shown:update(function()
						shown:setColor(out)
					end)
					b:stack({ Image.new(Tex.alphaBg), shown }):grow()
				end,
				Styles.squarei,
				function()
					Vars.ui.picker:showColor(out, function(res)
						set(out:set(res))
					end)
				end
			)
			:margin(4)
			:pad(4)
			:size(50)
	end)
		:growX()
		:fillY()
end)

local VEC2 = Class.forName("arc.math.geom.Vec2")
setProvider(VEC2, function(_type, cons)
	cons(Vec2.new())
end)
setInterpreter(VEC2, function(cont, name, type, field, remover, indexer, get, set)
	local obj = get()

	addName(cont, name, remover, indexer)
	cont:tableCons(function(t)
		local isInt = type.raw == INT
		local number = if isInt then INT else FLOAT
		local build = getInterpreter(number)

		build(
			t,
			"x",
			TypeInfo.new(number),
			field,
			nil,
			nil,
			if isInt
				then function()
					return toInt(obj.x)
				end
				else function()
					return obj.x
				end,
			function(res)
				obj.x = f32(res)
				set(obj)
			end
		)

		build(
			t:row(),
			"y",
			TypeInfo.new(number),
			field,
			nil,
			nil,
			if isInt
				then function()
					return toInt(obj.y)
				end
				else function()
					return obj.y
				end,
			function(res)
				obj.y = f32(res)
				set(obj)
			end
		)
	end)
		:growX()
		:fillY()
end)

local POINT2 = Class.forName("arc.math.geom.Point2")
setProvider(POINT2, function(_type, cons)
	cons(Point2.new())
end)
setInterpreter(POINT2, function(cont, name, _type, field, remover, indexer, get, set)
	local obj = get()
	local vec = Vec2.new(obj.x, obj.y)
	getInterpreter(VEC2)(cont, name, TypeInfo.new(INT), field, remover, indexer, function()
		return vec
	end, function(res)
		vec:set(res)
		set(obj:set(toInt(vec.x), toInt(vec.y)))
	end)
end)

-- A dialog that adds one of the types, each of which has a typeName(), made anew to be picked.
local function typeProvider(types: any): FieldProvider
	return function(_type, cons)
		local dialog = BaseDialog.new("@add")
		dialog.cont
			:paneCons(function(p)
				p:background(Tex.button)
				p:marginRight(14)
				p:defaults():size(195, 56)

				local i = 0
				for _, gen in types do
					local obj = gen.new()
					p:button(obj:typeName(), Styles.flatt, function()
						cons(obj)
						dialog:hide()
					end)
						:with(Table.left)
						:get()
						:getLabelCell()
						:growX()
						:left()
						:padLeft(5)
						:labelAlign(Align.left)

					i += 1
					if i % 3 == 0 then
						p:row()
					end
				end
			end)
			:scrollX(false)

		dialog:addCloseButton()
		dialog:show()
	end
end

-- Types that have a provider, but delegate to the default interpreter.
local MAP_OBJECTIVE = objective("MapObjective")
setProvider(MAP_OBJECTIVE, typeProvider(MapObjectives.allObjectiveTypes))
setProvider(objective("ObjectiveMarker"), typeProvider(MapObjectives.allMarkerTypes))

local VERTEX = { "x", "y", "color", "u", "v" }

setInterpreter("Vertices", Class.forName("[F"), function(cont, name, _type, _field, remover, indexer, get, _set)
	cont:tableCons(function(_main)
		local data = get()

		addName(cont, name, remover, indexer)
		cont:tableCons(function(t)
			t:left():defaults():left()

			local stride = 6
			local vertices = idiv(#data, stride)

			for i = 0, vertices - 1 do
				local offset = i * stride

				t:tableCons(function(row)
					for j, part in VERTEX do
						-- Java's index and one: data is from 1.
						local index = offset + j

						if part == "color" then
							getInterpreter(COLOR)(row, part, TypeInfo.new(COLOR), nil, nil, nil, function()
								return Color.new():abgr8888(data[index])
							end, function(value)
								data[index] = value:toFloatBits()
							end)
						else
							local scale = if j <= 2 then Vars.tilesize else 1
							getInterpreter(FLOAT)(row, part, TypeInfo.new(FLOAT), nil, nil, nil, function()
								return f32(data[index] / scale)
							end, function(value: number)
								data[index] = f32(value * scale)
							end)
						end

						row:add():pad(4)
					end
				end):row()
			end
		end)
	end)
end)

setInterpreter("Alignment", INT, function(cont, name, _type, field, remover, indexer, get, set)
	local ver = MapObjectivesDialog.isVertical(field)
	addName(cont, name, remover, indexer)
	cont:buttonCons(function(b)
		b:label(function()
			return LStatement.alignToName:get(get(), "center")
		end)
		b:clicked(function()
			showAlignSelect(b, get(), set, true, ver)
		end)
	end, function() end)
end)

setInterpreter(objective("TextureHolder"), function(cont, name, _type, _field, remover, indexer, get, _set)
	addName(cont, name, remover, indexer)
	cont:field(Obj.toString(get().value), function(s)
		get().value = s
	end):growX()
end)

-- The class of an objective or a marker, by its class table.
local function classOf(type: any): Class
	local class = Class.find(`mindustry.game.MapObjectives${type.simpleName}`)
	return if class ~= nil and class:findModule() == type then class else Class.ofModule(type) :: Class
end

-- Types that use the default interpreter. It would be nice if all types could use it, but I don't know how to reliably
-- prevent classes like [? extends Content] from using it.
for _, obj in MapObjectives.allObjectiveTypes do
	setInterpreter(classOf(obj), MapObjectivesDialog.defaultInterpreter())
end
for _, mark in MapObjectives.allMarkerTypes do
	setInterpreter(classOf(mark), MapObjectivesDialog.defaultInterpreter())
end

-- WorldLabel's flags.
local FLAG_BACKGROUND, FLAG_OUTLINE = 1, 2

-- Annotated field interpreters.
setInterpreter("LabelFlag", BYTE, function(cont, name, _type, _field, remover, indexer, get, set)
	addName(cont, name, remover, indexer)
	cont:tableCons(function(t)
		t:left():defaults():left()
		local value = get()

		local function check(text: string, flag: number): any
			return t:check(text, bit32.band(value, flag) == flag, function(res)
				set(Num.int8(if res then bit32.bor(value, flag) else bit32.band(value, bit32.bnot(flag))))
			end)
				:growX()
				:fillY()
		end

		check("@marker.background", FLAG_BACKGROUND):padTop(4):padBottom(4):get():getLabelCell():growX()

		t:row()
		check("@marker.outline", FLAG_OUTLINE):get():getLabelCell():growX()
	end)
		:growX()
		:fillY()
end)

setInterpreter("IndexBool", INT, function(cont, name, type, field, remover, indexer, get, set)
	getInterpreter(BOOLEAN)(cont, name, type, field, remover, indexer, function()
		return get() ~= -1
	end, function(v)
		set(if v then 1 else -1)
	end)
end)

-- Special data structure interpreters.
-- Instantiate default Seqs with a reflectively allocated array.
setProvider(SEQ, function(_type, cons)
	cons(Seq.new())
end)
setInterpreter(SEQ, function(cont, name: string, type, field, remover, indexer, get, set)
	cont:tableCons(function(main)
		local rebuild: () -> ()
		local arr = get()

		main:margin(0, 10, 0, 10)
		local header = main:table(Tex.button, function(t: any)
			t:left()
			t:margin(10)

			if #name > 0 then
				t:add(name .. ":"):color(Pal.accent)
			end
			t:add():growX()

			listButtons(t, remover, indexer)

			if not isAnnotationPresent(field, "Immutable") then
				t:button(Icon.add, Styles.emptyi, function()
					getProvider(type.element.raw)(type.element, function(res)
						arr:add(res)
						rebuild()
					end)
				end):fill()
			end
		end)
			:growX()
			:height(46)
			:pad(0, -10, 0, -10)
			:get()

		main:row()
			:table(Tex.button, function(t: any)
				function rebuild()
					t:clear()
					t:top()

					if arr:isEmpty() then
						t:background(Tex.clear):margin(0):setSize(0)
					else
						t:background(Tex.button):margin(10):marginTop(20)
					end

					local len: number = arr.size
					for index = 0, len - 1 do
						if index > 0 then
							t:row()
						end

						local class = Class.of(arr:get(index)) :: Class
						getInterpreter(class)(
							t,
							"",
							TypeInfo.new(class),
							field,
							if field == nil or not isAnnotationPresent(field, "Immutable")
								then function()
									arr:removeInt(index)
									rebuild()
								end
								else nil,
							if field == nil or not isAnnotationPresent(field, "Unordered")
								then function(before: boolean)
									if before and index > 0 then
										arr:swap(index, index - 1)
										rebuild()
									elseif not before and index < len - 1 then
										arr:swap(index, index + 1)
										rebuild()
									end
								end
								else nil,
							function()
								return arr:get(index)
							end,
							function(res)
								arr:set(index, res)
								set(arr)
							end
						)
					end

					set(arr)
				end
			end)
			:padTop(-10)
			:growX()
			:fillY()
		rebuild()

		header:toFront()
	end)
		:growX()
		:fillY()
		:pad(4)
		:colspan(2)
end)

-- Reserved for array types that are not explicitly handled. Essentially handles it the same way as Seq.
setProvider(OBJECTS, function(_type, cons)
	cons({})
end)
setInterpreter(OBJECTS, function(cont, name, type, field, remover, indexer, get, set)
	local arr = Seq.with(table.unpack(get()))
	getInterpreter(SEQ)(cont, name, TypeInfo.new(SEQ, type.element), field, remover, indexer, function()
		return arr
	end, function(_res)
		set(arr:toArray())
	end)
end)

-- The dialog --------------------------------------------------------------------------------------------------------

-- The tile that the mouse is over the middle of.
local function mouseTile(self: any): (number, number)
	local unitSize = self.canvas.unitSize
	local pos = self:screenToLocalCoordinates(Core.input:mouse())
	return Mathf.round(f32(f32(pos.x - f32(f32(OBJ_WIDTH * unitSize) / 2)) / unitSize)),
		Mathf.floor(f32(f32(pos.y - unitSize) / unitSize))
end

local function doInput(self: any)
	local canvas = self.canvas
	if Core.input:ctrl() and Core.input:keyTap(KeyCode.c) then
		local pasteX, pasteY = mouseTile(self)
		Tmp.r1:set(pasteX, pasteY, 1, 1):grow(f32(-0.001))
		for _, obj in canvas.objectives do
			if Tmp.r2:set(obj.editorX - 2, obj.editorY - 1, OBJ_WIDTH, OBJ_HEIGHT):overlaps(Tmp.r1) then
				Core.app:setClipboardText(JsonIO.json:toJson(obj, OBJECT))
				break
			end
		end
	end

	if Core.input:ctrl() and Core.input:keyTap(KeyCode.v) then
		local text = Core.app:getClipboardText()
		if text == nil then
			return
		end

		-- in case serialization fails
		local ok, e = pcall(function()
			local obj = JsonIO.read(MAP_OBJECTIVE, text)
			if obj ~= nil and not Obj.instanceOf(obj, MapObjectives.MapObjective) then
				error("ClassCastException: not a MapObjective", 0)
			end
			local tx, ty = mouseTile(self)
			if obj ~= nil and canvas.tilemap:validPlace(tx, ty, nil) then
				obj.editorX = tx
				obj.editorY = ty
				canvas.tilemap:createTileAt(tx, ty, obj, true)
				canvas.objectives:add(obj)
			end
		end)
		if not ok then
			caught(e)
		end
	end
end

local function noOut(_objectives: any) end

-- The menu that copies, loads and clears the objectives.
local function showMenu(self: any)
	local canvas = self.canvas
	local dialog = BaseDialog.new("@edit.menu")
	dialog:addCloseButton()
	dialog:setFillParent(false)
	dialog.cont:table(Tex.button, function(t: any)
		local style = Styles.cleart
		t:defaults():size(280, 64):pad(2)

		t:button("@copy.clipboard", Icon.copy, style, function()
			Vars.ui:showInfoFade("@copied")
			Core.app:setClipboardText(JsonIO.write(MapObjectives.new(canvas.objectives)))
			dialog:hide()
		end)
			:disabledBoolf(function(_b)
				return canvas.objectives:isEmpty()
			end)
			:marginLeft(12)
			:row()

		local text = Core.app:getClipboardText()
		t:button("@load.clipboard", Icon.download, style, function()
			local ok, e = pcall(function()
				local read = JsonIO.read(Class.forName("mindustry.game.MapObjectives"), Core.app:getClipboardText())
				self:rebuildObjectives(Seq.new(read.all))
			end)
			if not ok then
				Log.errThrowable(caught(e))
				Vars.ui:showErrorMessage("@waves.invalid")
			end
			dialog:hide()
		end)
			:disabled(text == nil or string.sub(text, 1, 1) ~= "[")
			:marginLeft(12)
			:row()

		t:button("@clear", Icon.none, style, function()
			Vars.ui:showConfirm("@confirm", "@settings.clear.confirm", function()
				self:rebuildObjectives(Seq.new())
				dialog:hide()
			end)
		end)
			:marginLeft(12)
			:row()
	end)

	dialog:show()
end

function MapObjectivesDialog.construct(self: any)
	BaseDialog.construct(self, "@editor.objectives")
	-- Protected.
	self.out = noOut
	self:clear()
	self:margin(0)

	local canvas = MapObjectivesCanvas.new()
	self.canvas = canvas
	local over = Table.new()
	local buttons = self.buttons
	buttons:defaults():size(160, 64):pad(2)
	buttons:button("@back", Icon.left, function()
		self:hide()
	end)
	buttons:button("@add", Icon.add, function()
		getProvider(MAP_OBJECTIVE)(TypeInfo.new(MAP_OBJECTIVE), function(obj)
			canvas:query(obj)
		end)
	end)
	buttons:button("@edit.menu", Icon.edit, function()
		showMenu(self)
	end)

	if Vars.mobile then
		local function querying(): boolean
			return canvas:isQuerying()
		end
		buttons
			:button("@cancel", Icon.cancel, function()
				canvas:stopQuery()
			end)
			:visibleBoolp(querying)
		buttons
			:button("@ok", Icon.ok, function()
				canvas:placeQuery()
			end)
			:visibleBoolp(querying)
	end

	over:setFillParent(true)
	over:margin(3)

	over:add(self.titleTable):growX():fillY()
	over:row():add():grow()
	over:row():add(buttons):fill()
	self:addCloseListener()

	self:stack({ Image.new(Styles.black5), canvas, over }):grow():pad(0):margin(0)

	self:hidden(function()
		self.out(canvas.objectives)
		self.out = noOut
	end)

	self:update(function()
		if self:hasKeyboard() then
			doInput(self)
		end
	end)
end

function MapObjectivesDialog.new(): MapObjectivesDialog
	local self = setmetatable({}, MapObjectivesDialog)
	MapObjectivesDialog.construct(self)
	return self
end

function MapObjectivesDialog.showObjectives(self: MapObjectivesDialog, objectives: any, out: (any) -> ())
	self.out = out

	self:rebuildObjectives(objectives)
	self:show()
end

function MapObjectivesDialog.rebuildObjectives(self: MapObjectivesDialog, objectives: any)
	local canvas = self.canvas
	canvas:clearObjectives()
	objectives:each(function(o)
		o:validate()
	end)

	if
		objectives:any()
		-- If the objectives were previously programmatically made...
		and objectives:containsBoolf(function(obj): boolean
			return obj.editorX == -999 or obj.editorY == -999
		end)
	then
		-- ... then rebuild the structure.
		canvas:clearObjectives()

		-- This is definitely NOT a good way to do it, but only insane people or people from the distant past would
		-- actually encounter this anyway.
		local w = OBJ_WIDTH + 2
		local len = objectives.size * w
		local columns = objectives.size
		local rows = 1

		if len > BOUNDS then
			rows = idiv(len, BOUNDS)
			columns = idiv(BOUNDS, w)
		end

		local i = 0
		for y = 0, rows - 1 do
			for x = 0, columns - 1 do
				if canvas.tilemap:createTileAt(x * w, y, objectives:get(i)) then
					i += 1
				end
				if i >= objectives.size then
					break
				end
			end
			if i >= objectives.size then
				break
			end
		end
	else
		objectives:each(function(o)
			canvas.tilemap:createTileAt(o.editorX, o.editorY, o, true)
		end)
	end

	canvas.objectives:set(objectives)
end

Class.define(MapObjectivesDialog, {
	name = "mindustry.editor.MapObjectivesDialog",
	kind = "class",
	super = "mindustry.ui.dialogs.BaseDialog",
	opaque = true,
})

return table.freeze(MapObjectivesDialog) :: any
