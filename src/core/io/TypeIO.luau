--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/io/TypeIO.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: overloads are renamed, and a number's Java type is JavaNumber's; see below.

-- Reads and writes each type that saves and packets hold. Entity I/O (data/upstream/entity-io.json) names these methods.
--
-- The translation:
-- - A null is nil. A byte[] is a buffer. An int[], a short[] and the arrays of objects are Luau arrays. Those that
--   writeObject takes carry their type (src/core/java/JavaArray.luau), and so does what readObject returns. An array that
--   can hold nulls (readStrings', readPlans') has a JavaArray length.
-- - writeObject asks which number a Number is of JavaNumber: a plain int is an Integer. readObject returns a Long, a
--   Float and a Double boxed, so that what was read is written back the same; JavaNumber.toDouble reads any Number.
--   writeObject(Writes, double), the overload that writes a Double without boxing, is writeObjectDouble.
-- - readObject's overloads are one: readObject(read, box?, mapper?, safe?, allowArrays?, type?), allowArrays true unless
--   it is given. A ContentMapper is a function(type, id).
-- - Overloads that differ in a last argument are one method with an optional one: readMounts(read, mounts?),
--   readAbilities(read, abilities?), readVec2(read, base?), readItems(read, stack?), readColor(read, color?) and
--   writeStrings(write, strings, maxLen?).
-- - writeString and readString of a ByteBuffer (src/core/java/ByteBuffer.luau) are writeStringByteBuffer and
--   readStringByteBuffer.
-- - A MenuResult's values are strings, booleans and plain numbers, which are Java's Floats. Any other can't be written.
-- - x instanceof Unit, Player, Bullet or BlockUnitc is a look at its components (docs/ENTITY_COMPONENTS.md).
--
-- readUnitContainer, for a unit the client doesn't have, needs Vars.netClient, as Java's does.
local ByteBuffer = require("../java/ByteBuffer")
local Class = require("../java/Class")
local Color = require("../arc/graphics/Color")
local ContentType = require("../ctype/ContentType")
local IntSeq = require("../arc/struct/IntSeq")
local JavaArray = require("../java/JavaArray")
local JavaEnum = require("../java/JavaEnum")
local JavaNumber = require("../java/JavaNumber")
local JavaString = require("../java/JavaString")
local JsonIO = require("./JsonIO")
local LAccess = require("../logic/LAccess")
local LMarkerControl = require("../logic/LMarkerControl")
local MenuResult = require("../ui/builder/MenuResult")
local Obj = require("../java/Obj")
local Point2 = require("../arc/math/geom/Point2")
local Queue = require("../arc/struct/Queue")
local Seq = require("../arc/struct/Seq")
local Sounds = require("../gen/Sounds")
local Team = require("../game/Team")
local Vars = require("../Vars")
local lazy = require("../java/lazy")
local Vec2 = require("../arc/math/geom/Vec2")

type ContentMapper = (type: any, id: number) -> any

local TypeIO = {
	-- Possible types of written objects.
	nullType = 0,
	integerType = 1,
	longType = 2,
	floatType = 3,
	stringType = 4,
	contentType = 5,
	intSeqType = 6,
	point2Type = 7,
	point2ArrayType = 8,
	techNodeType = 9,
	booleanType = 10,
	doubleType = 11,
	buildingType = 12,
	lAccessType = 13,
	byteArrayType = 14,
	legacyType = 15,
	booleanArrayType = 16,
	unitType = 17,
	vec2ArrayType = 18,
	vec2Type = 19,
	teamType = 20,
	intArrayType = 21,
	objectArrayType = 22,
	unitCommandType = 23,
}

local RULES = Class.forName("mindustry.game.Rules")
local MAP_OBJECTIVES = Class.forName("mindustry.game.MapObjectives")
local OBJECTIVE_MARKER = Class.forName("mindustry.game.MapObjectives$ObjectiveMarker")

local MAX_ARRAY_SIZE, MAX_BYTE_ARRAY_SIZE, MAX_SYNCED_PLANS = 1000, 40000, 20

local function runtime(message: string): never
	error(`RuntimeException: {message}`, 0)
end

local function arcRuntime(message: string): never
	error(`ArcRuntimeException: {message}`, 0)
end

-- These load blocks, units or items, which load modules that use this one: on first use.
local function buildPlan(): any
	return (require :: any)("../entities/units/BuildPlan")
end

local function building(): any
	return (require :: any)("../entities/Building")
end

local function packets(): any
	return (require :: any)("../net/Packets")
end

-- x instanceof class, for a class whose table is its instances' metatable, or a superclass's.
local function isA(x: any, class: any): boolean
	local at: any = getmetatable(x)
	while type(at) == "table" do
		if rawequal(at, class) then
			return true
		end
		at = getmetatable(at)
	end
	return false
end

-- Whether x is an entity made of a component: `is(x, "UnitComp")` is x instanceof Unitc.
local function is(x: any, comp: string): boolean
	if type(x) ~= "table" then
		return false
	end
	local components = x.components
	return type(components) == "table" and components[comp] ~= nil
end

-- Java's array[i], which throws past either end.
local function at(array: { any }, i: number): any
	if i < 0 or i >= #array then
		error(`ArrayIndexOutOfBoundsException: Index {i} out of bounds for length {#array}`, 0)
	end
	return array[i + 1]
end

-- A length to make an array of: Java's new int[length] throws below 0.
local function newLength(length: number): number
	if length < 0 then
		error(`NegativeArraySizeException: {length}`, 0)
	end
	return length
end

-- content.getByID(ContentType.all[type], id), both read here.
local function readTyped(read: any): any
	local type = at(ContentType.all :: any, read:b())
	return Vars.content:getByID(type, read:s())
end

-- Groups.unit.getByID(id) and its kin.
local groups = lazy(function(): any
	return (require :: any)("../gen/Groups")
end)

local function unitByID(id: number): any
	return groups().unit:getByID(id)
end

-- The unit controllers, which load units.
local controllers = lazy(function(): any
	return {
		AIController = (require :: any)("../entities/units/AIController"),
		AssemblerAI = (require :: any)("../ai/types/AssemblerAI"),
		CommandAI = (require :: any)("../ai/types/CommandAI"),
		GroundAI = (require :: any)("../ai/types/GroundAI"),
		LogicAI = (require :: any)("../ai/types/LogicAI"),
		UnitCommand = (require :: any)("../ai/UnitCommand"),
	}
end)

-- Represents a building that has not been resolved yet.
local BuildingBox = {}
BuildingBox.__index = BuildingBox
TypeIO.BuildingBox = BuildingBox

export type BuildingBox = typeof(setmetatable({} :: { pos: number }, BuildingBox))

function BuildingBox.new(pos: number): BuildingBox
	return setmetatable({ pos = pos }, BuildingBox)
end

function BuildingBox.unbox(self: BuildingBox): any
	return Vars.world:build(self.pos)
end

function BuildingBox.toString(self: BuildingBox): string
	return `BuildingBox\{pos={self.pos}\}`
end

BuildingBox.__tostring = BuildingBox.toString

-- Represents a unit that has not been resolved yet.
local UnitBox = {}
UnitBox.__index = UnitBox
TypeIO.UnitBox = UnitBox

export type UnitBox = typeof(setmetatable({} :: { id: number }, UnitBox))

function UnitBox.new(id: number): UnitBox
	return setmetatable({ id = id }, UnitBox)
end

function UnitBox.unbox(self: UnitBox): any
	return unitByID(self.id)
end

function UnitBox.toString(self: UnitBox): string
	return `UnitBox\{id={self.id}\}`
end

UnitBox.__tostring = UnitBox.toString

-- Wrapper for custom sync code: a Seq of BuildPlans.
local ClientBuildPlans = setmetatable({}, Seq)
ClientBuildPlans.__index = ClientBuildPlans
ClientBuildPlans.__iter = Seq.__iter
ClientBuildPlans.__tostring = Seq.__tostring
TypeIO.ClientBuildPlans = ClientBuildPlans

function ClientBuildPlans.new(capacity: number?): any
	local self: any = if capacity == nil then Seq.new() else Seq.new(true, capacity)
	return setmetatable(self, ClientBuildPlans)
end

local function arraySize(length: number, max: number)
	if length > max then
		arcRuntime(`Array size too large: {length}`)
	end
end

-- An array of one of the types writeObject knows, by its elements.
local function writeArray(write: any, object: any, kind: string)
	local length = JavaArray.length(object)
	if kind == "Point2" then
		-- 255 is the limit here, because it's a byte for some reason
		arraySize(length, 255)
		write:b(TypeIO.point2ArrayType)
		write:b(length)
		for _, point2 in object do
			write:i(point2:pack())
		end
	elseif kind == "boolean" then
		arraySize(length, MAX_ARRAY_SIZE)
		write:b(TypeIO.booleanArrayType)
		write:i(length)
		for _, bool in object do
			write:bool(bool)
		end
	elseif kind == "Vec2" then
		arraySize(length, MAX_ARRAY_SIZE)
		write:b(TypeIO.vec2ArrayType)
		write:s(length)
		for _, v in object do
			write:f(v.x)
			write:f(v.y)
		end
	elseif kind == "int" then
		arraySize(length, MAX_ARRAY_SIZE)
		write:b(TypeIO.intArrayType)
		TypeIO.writeInts(write, object)
	else
		arraySize(length, MAX_ARRAY_SIZE)
		write:b(TypeIO.objectArrayType)
		write:i(length)
		for i = 1, length do
			TypeIO.writeObject(write, object[i])
		end
	end
end

-- The arrays that writeObject doesn't know, since Java's aren't Object[]s, by what Java's class names call them.
local PRIMITIVE_ARRAYS: { [string]: string } = { short = "S", long = "J", float = "F", double = "D", char = "C" }

local function unknownObject(class: string): string
	return `IllegalArgumentException: Unknown object type: {class}`
end

-- What Java's getClass() reads as, or the object's own text where upstream has no such class.
local function className(object: any): string
	local class = (require :: any)("../java/Class").of(object)
	return if class ~= nil then class:toString() else tostring(Obj.toString(object))
end

-- Writes an object, prepending its type.
function TypeIO.writeObject(write: any, object: any)
	local number = JavaNumber.kind(object)
	if object == nil then
		write:b(TypeIO.nullType)
	elseif number == "Integer" then
		write:b(TypeIO.integerType)
		write:i(object)
	elseif number == "Long" then
		write:b(TypeIO.longType)
		write:l(JavaNumber.toLong(object))
	elseif number == "Float" then
		write:b(TypeIO.floatType)
		write:f(JavaNumber.toDouble(object))
	elseif number == "Double" then
		TypeIO.writeObjectDouble(write, JavaNumber.toDouble(object))
	elseif type(object) == "string" then
		write:b(TypeIO.stringType)
		TypeIO.writeString(write, object)
	elseif type(object) == "boolean" then
		write:b(TypeIO.booleanType)
		write:bool(object)
	elseif type(object) == "buffer" then
		arraySize(buffer.len(object), MAX_BYTE_ARRAY_SIZE)
		write:b(TypeIO.byteArrayType)
		write:i(buffer.len(object))
		write:b(object)
	elseif type(object) ~= "table" then
		error(unknownObject(className(object)), 0)
	elseif isA(object, require("../ctype/Content")) then
		-- A UnitCommand is Content too, so nothing is written as a unitCommandType, in Java either.
		write:b(TypeIO.contentType)
		write:b(object:getContentType().ordinal)
		write:s(object.id)
	elseif isA(object, IntSeq) then
		arraySize(object.size, MAX_ARRAY_SIZE)
		write:b(TypeIO.intSeqType)
		write:s(object.size)
		for i = 1, object.size do
			write:i(object.items[i])
		end
	elseif isA(object, Point2) then
		write:b(TypeIO.point2Type)
		write:i(object.x)
		write:i(object.y)
	elseif isA(object, (require :: any)("../content/TechTree").TechNode) then
		write:b(TypeIO.techNodeType)
		write:b(object.content:getContentType().ordinal)
		write:s(object.content.id)
	elseif building().instanceOf(object) then
		write:b(TypeIO.buildingType)
		write:i(object:pos())
	elseif isA(object, BuildingBox) then
		write:b(TypeIO.buildingType)
		write:i(object.pos)
	elseif type(object.name) == "string" and rawequal((LAccess :: any)[object.name], object) then
		write:b(TypeIO.lAccessType)
		write:s(object.ordinal)
	elseif is(object, "UnitComp") or isA(object, UnitBox) then
		write:b(TypeIO.unitType)
		write:i(object.id)
	elseif isA(object, Vec2) then
		write:b(TypeIO.vec2Type)
		write:f(object.x)
		write:f(object.y)
	elseif isA(object, Team) then
		write:b(TypeIO.teamType)
		write:b(object.id)
	elseif is(object, "BulletComp") or Seq.instanceOf(object) then
		-- write bullets as null
		write:b(0)
	else
		local kind = JavaArray.kind(object)
		if kind == nil then
			error(unknownObject(className(object)), 0)
		end
		local primitive = PRIMITIVE_ARRAYS[kind]
		if primitive ~= nil then
			error(unknownObject("class [" .. primitive), 0)
		end
		writeArray(write, object, kind)
	end
end

-- writeObject(Writes, double): writes a Double, whatever the number.
function TypeIO.writeObjectDouble(write: any, object: number)
	write:b(TypeIO.doubleType)
	write:d(object)
end

-- Reads an object, but optionally boxes buildings.
function TypeIO.readObjectBoxed(read: any, box: boolean): any
	return TypeIO.readObject(read, box)
end

function TypeIO.readObjectSafe(read: any): any
	return TypeIO.readObject(read, false, nil, true)
end

local readers: { [number]: (read: any, box: boolean, mapper: ContentMapper?, safe: boolean) -> any } = {}

-- The types that hold more than one value, which an Object[] can't hold.
local nested = {
	[TypeIO.intSeqType] = true,
	[TypeIO.point2ArrayType] = true,
	[TypeIO.byteArrayType] = true,
	[TypeIO.booleanArrayType] = true,
	[TypeIO.vec2ArrayType] = true,
	[TypeIO.objectArrayType] = true,
}

function TypeIO.readObject(
	read: any,
	box: boolean?,
	mapper: ContentMapper?,
	safe: boolean?,
	allowArrays: boolean?,
	type: number?
): any
	local t = type or read:b()
	local reader = readers[t]
	if reader == nil then
		error(`IllegalArgumentException: Unknown object type: {t}`, 0)
	end
	if allowArrays == false and nested[t] then
		runtime("Nested arrays are not allowed")
	end
	return reader(read, box == true, mapper, safe == true)
end

-- Checks an array's length: a much lower limit unless safe.
local function checkLength(length: number, safe: boolean): number
	if length > (if safe then MAX_ARRAY_SIZE else 200) then
		runtime(`Invalid array size: {length}`)
	end
	return newLength(length)
end

readers[TypeIO.nullType] = function()
	return nil
end
readers[TypeIO.integerType] = function(read)
	return read:i()
end
readers[TypeIO.longType] = function(read)
	return JavaNumber.long(read:l())
end
readers[TypeIO.floatType] = function(read)
	return JavaNumber.float(read:f())
end
readers[TypeIO.stringType] = function(read, _box, _mapper, safe)
	if read:b() ~= 0 then
		-- in a safe context, strings can only be 1200 chars
		return read:str(if safe then 1200 else 0)
	end
	return nil
end
readers[TypeIO.contentType] = function(read, _box, mapper)
	if mapper == nil then
		return readTyped(read)
	end
	local contentType = at(ContentType.all :: any, read:b())
	return mapper(contentType, read:s())
end
readers[TypeIO.intSeqType] = function(read, _box, _mapper, safe)
	local len = checkLength(read:s(), safe)
	local arr = IntSeq.new(len)
	for _ = 1, len do
		arr:add(read:i())
	end
	return arr
end
readers[TypeIO.point2Type] = function(read)
	local x = read:i()
	return Point2.new(x, read:i())
end
readers[TypeIO.point2ArrayType] = function(read)
	local out = {}
	for i = 1, read:ub() do
		out[i] = Point2.unpack(read:i())
	end
	return JavaArray.of("Point2", out)
end
readers[TypeIO.techNodeType] = function(read)
	return readTyped(read).techNode
end
readers[TypeIO.booleanType] = function(read)
	return read:bool()
end
readers[TypeIO.doubleType] = function(read)
	return JavaNumber.double(read:d())
end
readers[TypeIO.buildingType] = function(read, box)
	return if box then BuildingBox.new(read:i()) else Vars.world:build(read:i())
end
readers[TypeIO.lAccessType] = function(read)
	return at(LAccess.all :: any, read:s())
end
readers[TypeIO.byteArrayType] = function(read)
	local len = read:i()
	if len > MAX_BYTE_ARRAY_SIZE then
		runtime(`Invalid array size: {len}`)
	end
	return read:b(newLength(len))
end
-- unit command
readers[TypeIO.legacyType] = function(read)
	read:b()
	return nil
end
readers[TypeIO.booleanArrayType] = function(read, _box, _mapper, safe)
	local bools = {}
	for i = 1, checkLength(read:i(), safe) do
		bools[i] = read:bool()
	end
	return JavaArray.of("boolean", bools)
end
readers[TypeIO.unitType] = function(read, box)
	local id = read:i()
	return if box then UnitBox.new(id) else unitByID(id)
end
readers[TypeIO.vec2ArrayType] = function(read, _box, _mapper, safe)
	local out = {}
	for i = 1, checkLength(read:s(), safe) do
		out[i] = (TypeIO :: any).readVec2(read)
	end
	return JavaArray.of("Vec2", out)
end
readers[TypeIO.vec2Type] = function(read)
	return (TypeIO :: any).readVec2(read)
end
readers[TypeIO.teamType] = function(read)
	return Team.all[read:ub() + 1]
end
readers[TypeIO.intArrayType] = function(read)
	return (TypeIO :: any).readInts(read)
end
readers[TypeIO.objectArrayType] = function(read, box, mapper, safe)
	local len = checkLength(read:i(), safe)
	local objs = {}
	for i = 1, len do
		objs[i] = TypeIO.readObject(read, box, mapper, safe, false)
	end
	return JavaArray.of("Object", objs, len)
end
readers[TypeIO.unitCommandType] = function(read)
	return Vars.content:getByID(ContentType.unitCommand, read:us())
end

function TypeIO.writeUiBuilder(writes: any, node: any)
	node:write(writes)
end

function TypeIO.readUiBuilder(reads: any): any
	return (require :: any)("../ui/builder/UiBuilder").NodeBuilder.read(reads)
end

function TypeIO.writeMenuResult(writes: any, result: any)
	writes:l(result.tokenHi, result.tokenLo)

	TypeIO.writeString(writes, result.result)

	writes:s(math.min(MenuResult.maxTotalValues, result.values.size))
	local i = 0
	for _, entry in result.values do
		i += 1
		if i > MenuResult.maxTotalValues then
			break
		end

		writes:str(entry.key)
		local value = entry.value
		if type(value) == "number" then
			writes:b(0)
			writes:f(value)
		elseif type(value) == "boolean" then
			writes:b(1)
			writes:bool(value)
		elseif type(value) == "string" then
			writes:b(2)
			writes:str(value)
		else
			arcRuntime(`Unknown object type: {Obj.toString(value)}`)
		end
	end
end

function TypeIO.readMenuResult(read: any): any
	local result = MenuResult.new()

	result.tokenHi, result.tokenLo = read:l()

	-- would be nice to count bytes but sadly that's not really viable here
	local remainingChars = MenuResult.maxTotalStringLen

	local exists = read:b()
	if exists ~= 0 then
		local text = read:str(MenuResult.maxResultLen)
		result.result = text
		remainingChars -= JavaString.length(text)
	end -- else, no result, remains null

	local entries = read:us()
	if entries > MenuResult.maxTotalValues then
		arcRuntime(`UI result entry count exceeds max entries: {entries}`)
	end

	for _ = 1, entries do
		if remainingChars <= 0 then
			arcRuntime("Too many long strings in MenuResult, reduce your amount of elements/IDs.")
		end
		local key = read:str(math.min(remainingChars, MenuResult.maxValueLen))
		remainingChars -= JavaString.length(key)

		local kind = read:b()

		if kind == 0 then
			result.values:put(key, read:f())
		elseif kind == 1 then
			result.values:put(key, read:bool())
		elseif kind == 2 then
			if remainingChars <= 0 then
				arcRuntime("Too many long strings in MenuResult, reduce your amount of elements/IDs.")
			end
			local value = read:str(math.min(remainingChars, MenuResult.maxValueLen))
			remainingChars -= JavaString.length(value)
			result.values:put(key, value)
		else
			arcRuntime(`Unknown UI entry type: {kind}`)
		end
	end
	return result
end

function TypeIO.writePayload(writes: any, payload: any)
	(require :: any)("../world/blocks/payloads/Payload").write(payload, writes)
end

function TypeIO.readPayload(read: any): any
	return (require :: any)("../world/blocks/payloads/Payload").read(read)
end

function TypeIO.writeMounts(writes: any, mounts: { any })
	writes:b(#mounts)
	for _, m in mounts do
		writes:b((if m.shoot then 1 else 0) + (if m.rotate then 2 else 0))
		writes:f(m.aimX)
		writes:f(m.aimY)
	end
end

-- this is irrelevant.
local noMounts = table.freeze({})

function TypeIO.readMounts(read: any, mounts: { any }?): { any }
	if mounts == nil then
		read:skip(read:b() * (1 + 4 + 4))
		return noMounts
	end
	for i = 1, read:b() do
		local state = read:b()
		local ax = read:f()
		local ay = read:f()
		local m = mounts[i]
		if m ~= nil then
			m.aimX = ax
			m.aimY = ay
			m.shoot = bit32.band(state, 1) ~= 0
			m.rotate = bit32.band(state, 2) ~= 0
		end
	end
	return mounts
end

local noAbilities = table.freeze({})

function TypeIO.readAbilities(read: any, abilities: { any }?): { any }
	if abilities == nil then
		read:skip(read:b())
		return noAbilities
	end
	local len = read:b()
	if len ~= #abilities then
		local EmptyDataAbility = (require :: any)("../entities/abilities/EmptyDataAbility")
		abilities = table.create(newLength(len))
		for i = 1, len do
			(abilities :: any)[i] = EmptyDataAbility.new()
		end
	end
	for i = 1, len do
		(abilities :: any)[i].data = read:f()
	end
	return abilities :: any
end

function TypeIO.writeAbilities(write: any, abilities: { any })
	write:b(#abilities)
	for _, a in abilities do
		write:f(a.data)
	end
end

function TypeIO.writeUnitContainer(write: any, cont: any)
	write:i(cont.unit.id)
	write:b(cont.unit:classId())
	cont.unit:beforeWrite()
	cont.unit:writeSync(write)
end

function TypeIO.readUnitContainer(read: any): any
	local id = read:i()
	local typeID = read:ub()

	local entity = unitByID(id)
	local add, created = false, false
	if entity == nil then
		local netClient = (Vars :: any).netClient
		if netClient == nil then
			error("NullPointerException: netClient is null", 0)
		end
		entity = (require :: any)("../gen/EntityMapping").mapInt(typeID)()
		entity.id = id
		if not netClient:isEntityUsed(id) then
			add = true
		end
		created = true
	end

	-- read the entity
	entity:readSync(read)

	if created then
		-- snap initial starting position
		entity:snapSync()
	end

	if add then
		entity:add();
		(Vars :: any).netClient:addRemovedEntity(entity.id)
	end

	return nil --no need to actually return anything
end

function TypeIO.writeUnit(write: any, unit: any)
	-- block units are special
	if unit == nil then
		write:b(0)
		write:i(0)
	elseif is(unit, "BlockUnitComp") then
		write:b(1)
		write:i(unit.tile:pos())
	else
		write:b(2)
		write:i(unit.id)
	end
end

function TypeIO.readUnit(read: any): any
	local type = read:b()
	local id = read:i()
	if type == 2 then --standard unit
		return unitByID(id)
	elseif type == 1 then --block
		local tile: any = Vars.world:build(id)
		local ControlBlock = (require :: any)("../world/blocks/ControlBlock")
		return if tile ~= nil and tile[ControlBlock] == true then tile:unit() else nil
	end
	-- nothing
	return nil
end

function TypeIO.writeCommand(write: any, command: any)
	write:b(if command == nil then 255 else command.id)
end

function TypeIO.readCommand(read: any): any
	local val = read:ub()
	return if val == 255 then nil else Vars.content:getByID(ContentType.unitCommand, val)
end

function TypeIO.writeStance(write: any, stance: any)
	write:b(if stance == nil then 255 else stance.id)
end

function TypeIO.readStance(read: any): any
	local val = read:ub()
	-- never returns null
	if val == 255 or val >= Vars.content:getBy(ContentType.unitStance).size then
		return (require :: any)("../ai/UnitStance").stop
	end
	return Vars.content:getByID(ContentType.unitStance, val)
end

function TypeIO.writePosEntity(write: any, entity: any)
	write:i(if entity == nil then -1 else entity.id)
end

function TypeIO.readPosEntity(read: any): any
	return groups().sync:getByID(read:i())
end

function TypeIO.writeEntity(write: any, entity: any)
	write:i(if entity == nil then -1 else entity.id)
end

function TypeIO.readEntity(read: any): any
	return groups().sync:getByID(read:i())
end

function TypeIO.writeBuilding(write: any, tile: any)
	write:i(if tile == nil then -1 else tile:pos())
end

function TypeIO.readBuilding(read: any): any
	return Vars.world:build(read:i())
end

function TypeIO.writeTile(write: any, tile: any)
	write:i(if tile == nil then Point2.pack(-1, -1) else tile:pos())
end

function TypeIO.readTile(read: any): any
	return Vars.world:tile(read:i())
end

function TypeIO.writeBlock(write: any, block: any)
	write:s(if block == nil then -1 else block.id)
end

function TypeIO.readBlock(read: any): any
	local id = read:s()
	return if id == -1 then nil else Vars.content:block(id)
end

-- Returns the maximum acceptable amount of plans to send over the network.
function TypeIO.getMaxPlans(plans: any): number
	-- limit to prevent buffer overflows
	local used = math.min(plans.size, MAX_SYNCED_PLANS)
	local totalLength = 0

	-- prevent buffer overflow by checking config length
	for i = 0, used - 1 do
		local config = plans:get(i).config
		if type(config) == "buffer" then
			totalLength += buffer.len(config)
		elseif type(config) == "string" then
			totalLength += JavaString.length(config)
		end

		if totalLength > 500 then
			return i + 1
		end
	end
	return used
end

-- on the network, plans must be capped by size
function TypeIO.writePlansQueueNet(write: any, plans: any)
	if plans == nil then
		write:i(-1)
		return
	end

	local used = TypeIO.getMaxPlans(plans)
	write:i(used)
	for i = 0, used - 1 do
		TypeIO.writePlan(write, plans:get(i))
	end
end

local function readQueue(read: any, used: number): any
	local out = Queue.new()
	for _ = 1, used do
		out:add(TypeIO.readPlan(read))
	end
	return out
end

function TypeIO.readPlansQueueNet(read: any): any
	local used = read:i()
	if used == -1 then
		return nil
	end
	if used > MAX_SYNCED_PLANS then
		runtime(`Queue too long: {used}`)
	end
	return readQueue(read, used)
end

function TypeIO.readPlansQueue(read: any): any
	local used = read:i()
	if used == -1 then
		return nil
	end
	-- this is ONLY used in saves, so don't enforce a max size, it can be anything.
	return readQueue(read, used)
end

function TypeIO.writePlan(write: any, plan: any)
	write:b(if plan.breaking then 1 else 0)
	write:i(Point2.pack(plan.x, plan.y))
	if not plan.breaking then
		write:s(plan.block.id)
		write:b(plan.rotation)
		write:b(1) --always has config
		TypeIO.writeObject(write, plan.config)
	end
end

function TypeIO.readPlan(read: any): any
	local type = read:b()
	local position = read:i()

	if Vars.world:tile(position) == nil then
		return nil
	end

	if type == 1 then --remove
		return buildPlan().new(Point2.x(position), Point2.y(position))
	end
	--place
	local block = read:s()
	local rotation = read:b()
	local hasConfig = read:b() == 1
	local config = TypeIO.readObjectSafe(read)
	local current = buildPlan().new(Point2.x(position), Point2.y(position), rotation, Vars.content:block(block))
	-- should always happen, but is kept for legacy reasons just in case
	if hasConfig then
		current.config = config
	end
	return current
end

function TypeIO.writePlans(write: any, plans: { any }?)
	if plans == nil then
		write:s(-1)
		return
	end
	write:s(#plans)
	for _, plan in plans do
		TypeIO.writePlan(write, plan)
	end
end

function TypeIO.readPlans(read: any): { any }?
	local reqamount = read:s()
	if reqamount == -1 then
		return nil
	end

	local reqs = {}
	for i = 1, newLength(reqamount) do
		reqs[i] = TypeIO.readPlan(read)
	end
	return JavaArray.of("BuildPlan", reqs, reqamount)
end

-- for client plans, most configs aren't necessary (links are intentionally not displayed/sent)
local function validClientPlanConfig(o: any): boolean
	return o == nil or JavaNumber.instanceOf(o) or type(o) == "boolean" or isA(o, require("../ctype/Content"))
end

function TypeIO.writeClientPlans(write: any, plans: any)
	if plans == nil then
		write:s(0)
		return
	end
	write:s(plans.size)
	-- each plan should be ~7-12 bytes
	for _, plan in plans do
		if plan.breaking then
			runtime("Breaking plans should not be sent.")
		end
		write:i(Point2.pack(plan.x, plan.y))

		write:s(plan.block.id)
		if plan.block.rotate then --no need to write rotation for blocks that don't use it
			write:b(plan.rotation)
		end
		TypeIO.writeObject(write, if validClientPlanConfig(plan.config) then plan.config else nil)
	end
end

local clientPlanTypes = {
	[TypeIO.nullType] = true,
	[TypeIO.integerType] = true,
	[TypeIO.longType] = true,
	[TypeIO.floatType] = true,
	[TypeIO.contentType] = true,
	[TypeIO.booleanType] = true,
	[TypeIO.doubleType] = true,
}

local function readClientPlanConfig(read: any): any
	local type = read:b()
	if not clientPlanTypes[type] then
		error(`IllegalArgumentException: Unknown plan config object type: {type}`, 0)
	end
	return TypeIO.readObject(read, false, nil, false, true, type)
end

function TypeIO.readClientPlans(read: any): any
	local amount = read:s()

	if amount == 0 then
		return nil
	end
	if amount > Vars.maxPlayerPreviewPlans then
		runtime(`Too many plans: {amount}`)
	end

	local result = ClientBuildPlans.new()
	result:ensureCapacity(math.min(amount, Vars.maxPlayerPreviewPlans))
	for _ = 1, amount do
		local x = read:us()
		local y = read:us()
		local block = Vars.content:block(read:us())
		if block == nil then
			arcRuntime("Invalid block ID in block plans! Client is likely using an incorrectly configured mod.")
		end
		local rotation = if block.rotate then read:b() else 0
		local config = readClientPlanConfig(read)
		result:add(buildPlan().new(x, y, rotation, block, config))
	end
	return result
end

function TypeIO.writeController(write: any, control: any)
	-- no real unit controller state is written, only the type
	if is(control, "PlayerComp") then
		write:b(0)
		write:i(control.id)
		return
	end
	local ais = controllers()
	if ais.LogicAI.instanceOf(control) and control.controller ~= nil then
		write:b(3)
		write:i(control.controller:pos())
	elseif ais.CommandAI.instanceOf(control) then
		local target, targetPos = control.attackTarget, control.targetPos
		write:b(9)
		write:bool(target ~= nil)
		write:bool(targetPos ~= nil)

		if targetPos ~= nil then
			write:f(targetPos.x)
			write:f(targetPos.y)
		end
		if target ~= nil then
			if building().instanceOf(target) then
				write:b(1)
				write:i(target:pos())
			else
				write:b(0)
				write:i(target.id)
			end
		end
		write:b(if control.commandField == nil then -1 else control.commandField.id)

		write:b(control.commandQueueField.size)
		for _, pos in control.commandQueueField do
			if building().instanceOf(pos) then
				write:b(0)
				write:i(pos:pos())
			elseif is(pos, "UnitComp") then
				write:b(1)
				write:i(pos.id)
			elseif getmetatable(pos) == Vec2 then
				write:b(2)
				write:f(pos.x)
				write:f(pos.y)
			else
				-- who put garbage in the command queue??
				write:b(3)
			end
		end

		local held = {}
		-- most have none, and there are some thirty to ask for
		if not control.stances:isEmpty() then
			for _, stance in Vars.content:unitStances() do
				if control:hasStance(stance) then
					table.insert(held, stance)
				end
			end
		end
		write:b(#held)
		for _, stance in held do
			TypeIO.writeStance(write, stance)
		end
	elseif ais.AssemblerAI.instanceOf(control) then --hate
		write:b(5)
	else
		write:b(2)
	end
end

-- Types 4 and 6 to 9: 4 is the old CommandAI with no commandIndex, 6 has the index as a single byte, 7 the command queue, 8
-- adds a stance and 9 several.
local function readCommandAI(read: any, prev: any, type: number): any
	local ais = controllers()
	local ai: any = if ais.CommandAI.instanceOf(prev) then prev else ais.CommandAI.new()

	local hasAttack = read:bool()
	local hasPos = read:bool()
	if hasPos then
		if ai.targetPos == nil then
			ai.targetPos = Vec2.new()
		end
		local x = read:f()
		ai.targetPos:set(x, read:f())
	else
		ai.targetPos = nil
	end
	ai:setupLastPos()
	ai.readAttackTarget = -1

	if hasAttack then
		local entityType = read:b()
		if entityType == 1 then
			ai.attackTarget = Vars.world:build(read:i())
		else
			ai.readAttackTarget = read:i()
			ai.attackTarget = unitByID(ai.readAttackTarget)
		end
	else
		ai.attackTarget = nil
	end

	if type >= 6 then
		local id = read:b()
		ai.commandField = if id < 0 then nil else Vars.content:unitCommand(id)
		if ai.commandField == nil then
			ai.commandField = ais.UnitCommand.moveCommand
		end
	end

	-- command queue only in type 7/8
	if type >= 7 then
		ai.commandQueueField:clear()
		for _ = 1, read:ub() do
			local commandType = read:b()
			local entry: any = nil
			if commandType == 0 then
				entry = Vars.world:build(read:i())
			elseif commandType == 1 then
				entry = unitByID(read:i())
			elseif commandType == 2 then
				local x = read:f()
				entry = Vec2.new(x, read:f())
			end
			-- otherwise disregard
			if entry ~= nil then
				ai.commandQueueField:add(entry)
			end
		end
	end

	if type == 8 then
		ai:setStance(TypeIO.readStance(read))
	elseif type == 9 then
		for _ = 1, read:ub() do
			ai:setStance(TypeIO.readStance(read))
		end
	end

	return ai
end

function TypeIO.readController(read: any, prev: any): any
	local type = read:b()
	if type == 0 then --is player
		-- make sure player exists
		local player = groups().player:getByID(read:i())
		return if player == nil then prev else player
	elseif type == 1 then --formation controller (ignored)
		read:i()
		return prev
	end
	local ais = controllers()
	if type == 3 then
		local pos = read:i()
		if ais.LogicAI.instanceOf(prev) then
			prev.controller = Vars.world:build(pos)
			return prev
		end
		-- create new AI for assignment
		local out: any = ais.LogicAI.new()
		-- instantly time out when updated.
		out.controlTimer = ais.LogicAI.logicControlTimeout
		out.controller = Vars.world:build(pos)
		return out
	elseif type == 4 or (type >= 6 and type <= 9) then
		return readCommandAI(read, prev, type)
	elseif type == 5 then
		-- augh
		return if ais.AssemblerAI.instanceOf(prev) then prev else ais.AssemblerAI.new()
	end
	-- there are two cases here:
	-- 1: prev controller was not a player, carry on
	-- 2: prev controller was a player, so replace this controller with *anything else*
	-- ...since AI doesn't update clientside it doesn't matter
	return if not ais.AIController.instanceOf(prev) or ais.LogicAI.instanceOf(prev) then ais.GroundAI.new() else prev
end

function TypeIO.writeKick(write: any, reason: any)
	write:b(reason.ordinal)
end

function TypeIO.readKick(read: any): any
	return at(packets().KickReason.all, read:b())
end

function TypeIO.writeMarkerControl(write: any, reason: any)
	write:b(reason.ordinal)
end

function TypeIO.readMarkerControl(read: any): any
	return at(LMarkerControl.all, read:ub())
end

-- The JSON of what these write and read, as its length and its UTF-8 bytes.
local function writeText(write: any, text: string)
	local bytes = buffer.fromstring(JavaString.getBytes(text))
	write:i(buffer.len(bytes))
	write:b(bytes)
end

local function readText(read: any, length: number): string
	return JavaString.fromBytes(buffer.tostring(read:b(buffer.create(newLength(length)))))
end

function TypeIO.writeRules(write: any, rules: any)
	writeText(write, JsonIO.write(rules))
end

function TypeIO.readRules(read: any): any
	local length = read:i()
	-- this is only called clientside, but the byte limit is reasonable either way...
	if length > 100000 then
		arcRuntime("Rules too long")
	end
	return JsonIO.read(RULES, readText(read, length))
end

function TypeIO.writeObjectives(write: any, executor: any)
	writeText(write, JsonIO.write(executor))
end

function TypeIO.readObjectives(read: any): any
	local length = read:i()
	if length >= 60000 then
		runtime(`Objectives bytes too long: {length}`)
	end
	return JsonIO.read(MAP_OBJECTIVES, readText(read, length))
end

function TypeIO.writeObjectiveMarker(write: any, marker: any)
	writeText(write, JsonIO.json:toJson(marker, OBJECTIVE_MARKER))
end

function TypeIO.readObjectiveMarker(read: any): any
	local length = read:i()
	if length > MAX_BYTE_ARRAY_SIZE then
		arcRuntime("Objective marker too long")
	end
	return JsonIO.read(OBJECTIVE_MARKER, readText(read, length))
end

function TypeIO.writeVecNullable(write: any, v: any)
	if v == nil then
		write:f(0 / 0)
		write:f(0 / 0)
	else
		write:f(v.x)
		write:f(v.y)
	end
end

function TypeIO.readVecNullable(read: any): any
	local x = read:f()
	local y = read:f()
	return if x ~= x or y ~= y then nil else Vec2.new(x, y)
end

function TypeIO.writeVec2(write: any, v: any)
	if v == nil then
		write:f(0)
		write:f(0)
	else
		write:f(v.x)
		write:f(v.y)
	end
end

function TypeIO.readVec2(read: any, base: any): any
	local x = read:f()
	local y = read:f()
	return if base ~= nil then base:set(x, y) else Vec2.new(x, y)
end

-- A status entry's dynamic fields, by the bit that says each is written.
local statusFields = {
	"damageMultiplier",
	"healthMultiplier",
	"speedMultiplier",
	"reloadMultiplier",
	"buildSpeedMultiplier",
	"dragMultiplier",
	"armorOverride",
}

-- Whether a dynamic field is used: a multiplier that isn't 1, an armor override from 0.
local function statusUsed(entry: any, field: string): boolean
	if field == "armorOverride" then
		return entry.armorOverride >= 0
	end
	return entry[field] ~= 1
end

function TypeIO.writeStatus(write: any, entry: any)
	write:s(entry.effect.id)
	write:f(entry.time)

	-- write dynamic fields
	if entry.effect.dynamic then
		-- write a byte with bits set based on which field is actually used
		local flags = 0
		for i, field in statusFields do
			if statusUsed(entry, field) then
				flags += bit32.lshift(1, i - 1)
			end
		end
		write:b(flags)
		for _, field in statusFields do
			if statusUsed(entry, field) then
				write:f(entry[field])
			end
		end
	end
end

function TypeIO.readStatus(read: any): any
	local id = read:s()
	local duration = read:f()

	local StatusEntry = require("../entities/units/StatusEntry")
	local result: any = StatusEntry.new():set(Vars.content:getByID(ContentType.status, id), duration)

	if result.effect.dynamic then
		-- read flags that store which fields are set
		local flags = read:ub()
		for i, field in statusFields do
			if bit32.btest(flags, bit32.lshift(1, i - 1)) then
				result[field] = read:f()
			end
		end
	end
	return result
end

function TypeIO.writeItems(write: any, stack: any)
	TypeIO.writeItem(write, stack.item)
	write:i(stack.amount)
end

function TypeIO.readItems(read: any, stack: any): any
	local item = TypeIO.readItem(read)
	local amount = read:i()
	if stack ~= nil then
		return stack:set(item, amount)
	end
	-- ItemStack.new(nil, amount) would take the default item, where Java's ItemStack(null, amount) has none.
	return (require :: any)("../type/ItemStack").new():set(item, amount)
end

function TypeIO.writeItemStacks(write: any, stacks: { any })
	write:s(#stacks)
	for _, stack in stacks do
		TypeIO.writeItems(write, stack)
	end
end

function TypeIO.readItemStacks(read: any): { any }
	local stacks = {}
	for i = 1, newLength(read:s()) do
		stacks[i] = TypeIO.readItems(read)
	end
	return stacks
end

function TypeIO.writeLiquidStacks(write: any, stacks: { any })
	write:s(#stacks)
	for _, stack in stacks do
		TypeIO.writeLiquid(write, stack.liquid)
		write:f(stack.amount)
	end
end

function TypeIO.readLiquidStacks(read: any): { any }
	local LiquidStack = (require :: any)("../type/LiquidStack")
	local stacks = {}
	for i = 1, newLength(read:s()) do
		local liquid = TypeIO.readLiquid(read)
		local stack = LiquidStack.new()
		stack.liquid = liquid
		stack.amount = read:f()
		stacks[i] = stack
	end
	return stacks
end

function TypeIO.writeTeam(write: any, team: any)
	write:b(if team == nil then 0 else team.id)
end

function TypeIO.readTeam(read: any): any
	return Team.get(read:b())
end

function TypeIO.writeAction(write: any, reason: any)
	write:b(reason.ordinal)
end

function TypeIO.readAction(read: any): any
	return at(JavaEnum.values(packets().AdminAction), read:b())
end

function TypeIO.writeUnitType(write: any, effect: any)
	write:s(effect.id)
end

function TypeIO.readUnitType(read: any): any
	return Vars.content:getByID(ContentType.unit, read:s())
end

function TypeIO.writeEffect(write: any, effect: any)
	write:s(effect.id)
end

function TypeIO.readEffect(read: any): any
	return (require :: any)("../entities/Effect").get(read:us())
end

function TypeIO.writeColor(write: any, color: any)
	write:i(color:rgba())
end

function TypeIO.readColor(read: any, color: any): any
	local rgba = read:i()
	return if color ~= nil then color:setInt(rgba) else Color.new(rgba)
end

function TypeIO.writeIntSeq(write: any, seq: any)
	write:i(seq.size)
	for i = 1, seq.size do
		write:i(seq.items[i])
	end
end

function TypeIO.readIntSeq(read: any): any
	local size = newLength(read:i())
	local result = IntSeq.new(size)
	for i = 1, size do
		result.items[i] = read:i()
	end
	result.size = size
	return result
end

function TypeIO.writeContent(write: any, cont: any)
	write:b(cont:getContentType().ordinal)
	write:s(cont.id)
end

function TypeIO.readContent(read: any): any
	return readTyped(read)
end

function TypeIO.writeLiquid(write: any, liquid: any)
	write:s(if liquid == nil then -1 else liquid.id)
end

function TypeIO.readLiquid(read: any): any
	local id = read:s()
	return if id == -1 then nil else Vars.content:liquid(id)
end

function TypeIO.writeBulletType(write: any, type: any)
	write:s(type.id)
end

function TypeIO.readBulletType(read: any): any
	return Vars.content:getByID(ContentType.bullet, read:s())
end

function TypeIO.writeItem(write: any, item: any)
	write:s(if item == nil then -1 else item.id)
end

function TypeIO.readItem(read: any): any
	local id = read:s()
	return if id == -1 then nil else Vars.content:item(id)
end

function TypeIO.writeSound(write: any, sound: any)
	write:s(Sounds.getSoundId(sound))
end

function TypeIO.readSound(read: any): any
	return Sounds.getSound(read:s())
end

function TypeIO.writeWeather(write: any, item: any)
	write:s(if item == nil then -1 else item.id)
end

function TypeIO.readWeather(read: any): any
	local id = read:s()
	return if id == -1 then nil else Vars.content:getByID(ContentType.weather, id)
end

function TypeIO.writeString(write: any, string: string?)
	if string ~= nil then
		write:b(1)
		write:str(string)
	else
		write:b(0)
	end
end

function TypeIO.readString(read: any): string?
	return if read:b() ~= 0 then read:str() else nil
end

function TypeIO.writeStringByteBuffer(write: ByteBuffer.ByteBuffer, string: string?)
	if string ~= nil then
		local bytes = buffer.fromstring(JavaString.getBytes(string))
		write:putShort(buffer.len(bytes))
		write:put(bytes)
	else
		write:putShort(-1)
	end
end

function TypeIO.readStringByteBuffer(read: ByteBuffer.ByteBuffer): string?
	local slength = read:getShort()
	if slength ~= -1 then
		local bytes = buffer.create(newLength(slength))
		read:get(bytes)
		return JavaString.fromBytes(buffer.tostring(bytes))
	else
		return nil
	end
end

function TypeIO.writeBytes(write: any, bytes: buffer)
	write:s(buffer.len(bytes))
	write:b(bytes)
end

function TypeIO.readBytes(read: any): buffer
	return read:b(newLength(read:s()))
end

function TypeIO.writeInts(write: any, ints: { number })
	write:s(#ints)
	for _, i in ints do
		write:i(i)
	end
end

function TypeIO.readInts(read: any): { number }
	local out = {}
	for i = 1, newLength(read:s()) do
		out[i] = read:i()
	end
	return JavaArray.of("int", out)
end

function TypeIO.writeShorts(write: any, ints: { number })
	write:s(#ints)
	for _, i in ints do
		write:s(i)
	end
end

function TypeIO.readShorts(read: any): { number }
	local out = {}
	for i = 1, newLength(read:s()) do
		out[i] = read:s()
	end
	return JavaArray.of("short", out)
end

function TypeIO.writeTraceInfo(write: any, trace: any)
	TypeIO.writeString(write, trace.ip)
	TypeIO.writeString(write, trace.uuid)
	TypeIO.writeString(write, trace.locale)
	write:b(if trace.modded then 1 else 0)
	write:b(if trace.mobile then 1 else 0)
	write:i(trace.timesJoined)
	write:i(trace.timesKicked)
	-- there is a cap to prevent TCP packet size overrun
	TypeIO.writeStrings(write, trace.ips, 12)
	TypeIO.writeStrings(write, trace.names, 12)
end

function TypeIO.readTraceInfo(read: any): any
	local TraceInfo = (require :: any)("../net/Administration").TraceInfo
	-- Luau evaluates arguments left to right, as Java does.
	return TraceInfo.new(
		TypeIO.readString(read),
		TypeIO.readString(read),
		TypeIO.readString(read),
		read:b() == 1,
		read:b() == 1,
		read:i(),
		read:i(),
		TypeIO.readStrings(read),
		TypeIO.readStrings(read)
	)
end

function TypeIO.writeStrings(write: any, strings: { any }, maxLen: number?)
	local length = JavaArray.length(strings)
	if maxLen ~= nil then
		length = math.min(length, maxLen)
	end
	write:b(length)
	for i = 1, length do
		TypeIO.writeString(write, strings[i])
	end
end

function TypeIO.readStrings(read: any): { any }
	local length = read:ub()
	local result = {}
	for j = 1, length do
		result[j] = TypeIO.readString(read)
	end
	return JavaArray.of("String", result, length)
end

function TypeIO.writeStringArray(write: any, strings: { { any } })
	write:b(#strings)
	for _, row in strings do
		TypeIO.writeStrings(write, row)
	end
end

function TypeIO.readStringArray(read: any): { { any } }
	local strings = {}
	for i = 1, read:ub() do
		strings[i] = TypeIO.readStrings(read)
	end
	return strings
end

-- Writes a string to a DataOutput, as its UTF-8 bytes.
function TypeIO.writeStringData(output: any, string: string?)
	if string ~= nil then
		local bytes = buffer.fromstring(JavaString.getBytes(string))
		output:writeShort(buffer.len(bytes))
		output:write(bytes)
	else
		output:writeShort(-1)
	end
end

function TypeIO.readStringData(input: any): string?
	local slength = input:readShort()
	if slength == -1 then
		return nil
	end
	local bytes = buffer.create(newLength(slength))
	input:readFully(bytes)
	return JavaString.fromBytes(buffer.tostring(bytes))
end

return TypeIO
