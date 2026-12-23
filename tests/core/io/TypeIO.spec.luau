--!strict
-- Rodustry: original file (GPL-3.0).
-- TypeIO (src/core/io/TypeIO.luau) against what Java's wrote and read (data/upstream/vectors/save-types.json, from
-- tools/extract/VectorsSaves.java's types()). Each row is one call of a write method, with its arguments and the bytes
-- it wrote, or of a read method, with the bytes, its arguments, what it returned and how many bytes it left; or the
-- error, which must be Java's. A value is its type and what it holds, as VectorsSaves.java's value() writes it: floats
-- are bits, content is its type and id. The world is 20 by 20 tiles of air with a battery's building at 5, 6, as Java's.
--
-- save-clients.json is what Java's client made of units' snapshots: those it has, new ones, and ones it was told are gone.
--
-- By hand: JavaNumber's and JavaArray's rules for plain values.

local fs = require("@lune/fs")
local assert = require("../../assert")
local keep = require("../../keep")
local calls = require("../../calls")
local io = require("../../io")
local json = require("../../../tools/json")
local Administration = require("../../../src/core/net/Administration")
local Building = require("../../../src/core/entities/Building")
local BuildPlan = require("../../../src/core/entities/units/BuildPlan")
local ByteArrayInputStream = require("../../../src/core/java/ByteArrayInputStream")
local ByteArrayOutputStream = require("../../../src/core/java/ByteArrayOutputStream")
local ByteBuffer = require("../../../src/core/java/ByteBuffer")
local Color = require("../../../src/core/arc/graphics/Color")
local Content = require("../../../src/core/ctype/Content")
local ContentData = require("../../../src/core/content/ContentData")
local ContentType = require("../../../src/core/ctype/ContentType")
local ControlBlock = require("../../../src/core/world/blocks/ControlBlock")
local Core = require("../../../src/core/arc/Core")
local DataInputStream = require("../../../src/core/java/DataInputStream")
local DataOutputStream = require("../../../src/core/java/DataOutputStream")
local Effect = require("../../../src/core/entities/Effect")
local Groups = require("../../../src/core/gen/Groups")
local EmptyDataAbility = require("../../../src/core/entities/abilities/EmptyDataAbility")
local GroundAI = require("../../../src/core/ai/types/GroundAI")
local IntSeq = require("../../../src/core/arc/struct/IntSeq")
local ItemStack = require("../../../src/core/type/ItemStack")
local JavaArray = require("../../../src/core/java/JavaArray")
local JavaEnum = require("../../../src/core/java/JavaEnum")
local JavaNumber = require("../../../src/core/java/JavaNumber")
local LAccess = require("../../../src/core/logic/LAccess")
local LMarkerControl = require("../../../src/core/logic/LMarkerControl")
local LiquidStack = require("../../../src/core/type/LiquidStack")
local Long = require("../../../src/core/java/Long")
local MenuResult = require("../../../src/core/ui/builder/MenuResult")
local Packets = require("../../../src/core/net/Packets")
local Point2 = require("../../../src/core/arc/math/geom/Point2")
local Queue = require("../../../src/core/arc/struct/Queue")
local Reads = require("../../../src/core/arc/util/io/Reads")
local Seq = require("../../../src/core/arc/struct/Seq")
local StatusEntry = require("../../../src/core/entities/units/StatusEntry")
local Team = require("../../../src/core/game/Team")
local Throwable = require("../../../src/core/java/Throwable")
local Tile = require("../../../src/core/world/Tile")
local TypeIO = require("../../../src/core/io/TypeIO")
local UiBuilder = require("../../../src/core/ui/builder/UiBuilder")
local Vars = require("../../../src/core/Vars")
local Vec2 = require("../../../src/core/arc/math/geom/Vec2")
local World = require("../../../src/core/core/World")
local Writes = require("../../../src/core/arc/util/io/Writes")

local scratch = buffer.create(8)

local function float(bits: number): number
	buffer.writei32(scratch, 0, bits)
	return buffer.readf32(scratch, 0)
end

local function bits(f: number): number
	if f ~= f then
		return 2143289344
	end
	buffer.writef32(scratch, 0, f)
	return buffer.readi32(scratch, 0)
end

local function double(hex: string): number
	local hi, lo = Long.fromHex(hex)
	buffer.writeu32(scratch, 0, lo)
	buffer.writeu32(scratch, 4, hi)
	return buffer.readf64(scratch, 0)
end

local function doubleHex(d: number): string
	if d ~= d then
		return "7ff8000000000000"
	end
	buffer.writef64(scratch, 0, d)
	return Long.toHex(buffer.readu32(scratch, 4), buffer.readu32(scratch, 0))
end

-- Hex with a run of zeros at the end written as "*" and its length.
local function unpackHex(h: string): buffer
	local head, zeros = string.match(h, "^(%x*)%*(%d+)$")
	if head == nil then
		return io.unhex(h)
	end
	local out = buffer.create(#head / 2 + tonumber(zeros) :: number)
	buffer.copy(out, 0, io.unhex(head))
	return out
end

local function content(type: number, id: number): any
	return Vars.content:getByID((ContentType.all :: any)[type + 1], id)
end

local function byID(name: string, id: number): any
	return if id == -1 then nil else Vars.content:getByID((ContentType :: any)[name], id)
end

local STATUS = {
	"time",
	"damageMultiplier",
	"healthMultiplier",
	"speedMultiplier",
	"reloadMultiplier",
	"buildSpeedMultiplier",
	"dragMultiplier",
	"armorOverride",
}

local value: (any) -> any

local function values(list: { any }, kind: string): any
	local out = {}
	for i, v in list do
		out[i] = value(v)
	end
	return JavaArray.of(kind, out, #list)
end

-- The port's value for a row's.
function value(v: any): any
	local t = v[1]
	if t == "null" then
		return nil
	elseif t == "int" or t == "string" or t == "bool" then
		return v[2]
	elseif t == "long" then
		return JavaNumber.long(Long.fromHex(v[2]))
	elseif t == "float" then
		return JavaNumber.float(float(v[2]))
	elseif t == "double" then
		return JavaNumber.double(double(v[2]))
	elseif t == "content" then
		return content(v[2], v[3])
	elseif t == "IntSeq" then
		local seq = IntSeq.new()
		for _, i in v[2] do
			seq:add(i)
		end
		return seq
	elseif t == "Point2" then
		return Point2.new(v[2], v[3])
	elseif t == "TechNode" then
		return content(v[2], v[3]).techNode
	elseif t == "Building" then
		return Vars.world:build(v[2])
	elseif t == "BuildingBox" then
		return TypeIO.BuildingBox.new(v[2])
	elseif t == "UnitBox" then
		return TypeIO.UnitBox.new(v[2])
	elseif t == "Unit" then
		return { components = { UnitComp = true }, id = v[2] }
	elseif t == "BlockUnit" then
		return { components = { UnitComp = true, BlockUnitComp = true }, tile = Vars.world:build(v[2]) }
	elseif t == "Bullet" then
		return { components = { BulletComp = true } }
	elseif t == "LAccess" then
		return LAccess.all[v[2] + 1]
	elseif t == "Vec2" then
		return Vec2.new(float(v[2]), float(v[3]))
	elseif t == "Team" then
		return Team.all[v[2] + 1]
	elseif t == "Tile" then
		return Vars.world:tile(v[2])
	elseif t == "Color" then
		return Color.new(float(v[2]), float(v[3]), float(v[4]), float(v[5]))
	elseif t == "Effect" then
		return ContentData.effects()[v[2] + 1]
	elseif t == "BuildPlan" then
		local plan: any = BuildPlan.new()
		plan.x, plan.y, plan.rotation, plan.breaking = v[2], v[3], v[4], v[6]
		plan.block = byID("block", v[5])
		plan.config = value(v[7])
		return plan
	elseif t == "StatusEntry" then
		local entry: any = StatusEntry.new()
		entry.effect = byID("status", v[2])
		for i, field in STATUS do
			entry[field] = float(v[i + 2])
		end
		return entry
	elseif t == "ItemStack" then
		return ItemStack.new():set(byID("item", v[2]), v[3])
	elseif t == "LiquidStack" then
		local stack: any = LiquidStack.new()
		stack.liquid, stack.amount = byID("liquid", v[2]), float(v[3])
		return stack
	elseif t == "WeaponMount" then
		return { aimX = float(v[2]), aimY = float(v[3]), shoot = v[4], rotate = v[5] }
	elseif t == "Ability" then
		local ability: any = EmptyDataAbility.new()
		ability.data = float(v[2])
		return ability
	elseif t == "Seq" or t == "ClientBuildPlans" then
		local seq = if t == "Seq" then Seq.new() else TypeIO.ClientBuildPlans.new()
		for _, x in v[2] do
			seq:add(value(x))
		end
		return seq
	elseif t == "Queue" then
		local queue = Queue.new()
		for _, x in v[2] do
			queue:add(value(x))
		end
		return queue
	elseif t == "KickReason" then
		return Packets.KickReason.all[v[2] + 1]
	elseif t == "AdminAction" then
		return JavaEnum.values(Packets.AdminAction :: any)[v[2] + 1]
	elseif t == "LMarkerControl" then
		return LMarkerControl.all[v[2] + 1]
	elseif t == "TraceInfo" then
		local fields = {}
		for i = 1, 9 do
			fields[i] = value(v[2][i])
		end
		return (Administration.TraceInfo.new :: any)(table.unpack(fields, 1, 9))
	elseif t == "MenuResult" then
		local result: any = MenuResult.new(value(v[3]))
		result.tokenHi, result.tokenLo = Long.fromHex(v[2])
		for _, entry in v[4] do
			local held = value(entry[2])
			result.values:put(entry[1], if entry[2][1] == "float" then JavaNumber.toDouble(held) else held)
		end
		return result
	elseif t == "NodeBuilder" then
		return UiBuilder.NodeBuilder.read(Reads.new(DataInputStream.new(ByteArrayInputStream.new(io.unhex(v[2])))))
	elseif t == "byte[]" then
		return io.unhex(v[2])
	elseif t == "blank" then
		if v[2] == "byte[]" then
			return buffer.create(v[3])
		end
		local kind = string.sub(v[2], 1, -3)
		local fill: any = if kind == "int" then 0 elseif kind == "boolean" then false else nil
		return JavaArray.of(kind, if fill == nil then {} else table.create(v[3], fill), v[3])
	elseif t == "int[]" or t == "short[]" or t == "boolean[]" then
		return JavaArray.of(string.sub(t, 1, -3), table.clone(v[2]))
	end
	local kind = string.match(t, "^(.*)%[%]$")
	assert.truthy(kind ~= nil, `a value of type {t}`)
	return values(v[2], kind :: string)
end

local function id(c: any): number
	return if c == nil then -1 else c.id
end

-- What the port returned as a row writes it. `want` is Java's, for an array's or a list's name the port doesn't keep.
local function describe(x: any, want: any): any
	local t = if type(want) == "table" then want[1] else "null"
	local function list(kind: string, items: any, count: number): any
		local out = {}
		for i = 1, count do
			out[i] = describe(items[i], if type(want[2]) == "table" then want[2][i] else nil)
		end
		return { kind, out }
	end
	local number = JavaNumber.kind(x)
	if x == nil then
		return { "null" }
	elseif number == "Integer" then
		return { "int", x }
	elseif number == "Long" then
		return { "long", Long.toHex(JavaNumber.toLong(x)) }
	elseif number == "Float" then
		return { "float", bits(JavaNumber.toDouble(x)) }
	elseif number == "Double" then
		return { "double", doubleHex(JavaNumber.toDouble(x)) }
	elseif type(x) == "string" then
		return { "string", x }
	elseif type(x) == "boolean" then
		return { "bool", x } :: any
	elseif type(x) == "buffer" then
		if t == "blank" and io.hex(x) == string.rep("00", buffer.len(x)) then
			return { "blank", "byte[]", buffer.len(x) } :: any
		end
		return { "byte[]", io.hex(x) }
	end
	local mt: any = getmetatable(x)
	if rawequal((Packets.KickReason :: any)[x.name], x) then
		return { "KickReason", x.ordinal }
	elseif rawequal((Packets.AdminAction :: any)[x.name], x) then
		return { "AdminAction", x.ordinal }
	elseif rawequal((LMarkerControl :: any)[x.name], x) then
		return { "LMarkerControl", x.ordinal }
	elseif mt == Administration.TraceInfo then
		local fields = { x.ip, x.uuid, x.locale, x.modded, x.mobile, x.timesJoined, x.timesKicked, x.ips, x.names }
		local held = {}
		for i = 1, 9 do
			held[i] = describe(fields[i], want[2][i])
		end
		return { "TraceInfo", held }
	elseif mt == MenuResult then
		local held = {}
		for _, entry in x.values do
			local v = entry.value
			table.insert(held, { entry.key, if type(v) == "number" then { "float", bits(v) } else describe(v, nil) })
		end
		return { "MenuResult", Long.toHex(x.tokenHi, x.tokenLo), describe(x.result, nil), held } :: any
	elseif UiBuilder.NodeBuilder.instanceOf(x) then
		local out = ByteArrayOutputStream.new()
		x:write(Writes.new(DataOutputStream.new(out)))
		return { "NodeBuilder", io.hex(out:toByteArray()), x:toString() }
	elseif Content.instanceOf(x) then
		return { "content", x:getContentType().ordinal, x.id }
	elseif mt == IntSeq then
		return { "IntSeq", x:toArray() }
	elseif mt == Point2 then
		return { "Point2", x.x, x.y }
	elseif mt == Vec2 then
		return { "Vec2", bits(x.x), bits(x.y) }
	elseif Building.instanceOf(x) then
		return { "Building", x:pos() }
	elseif mt == TypeIO.BuildingBox then
		return { "BuildingBox", x.pos }
	elseif mt == TypeIO.UnitBox then
		return { "UnitBox", x.id }
	elseif rawequal((LAccess :: any)[x.name], x) then
		return { "LAccess", x.ordinal }
	elseif mt == Team then
		return { "Team", x.id }
	elseif mt == Tile then
		return { "Tile", x:pos() }
	elseif mt == Color then
		return { "Color", bits(x.r), bits(x.g), bits(x.b), bits(x.a) }
	elseif mt == Effect then
		return { "Effect", x.id }
	elseif mt == BuildPlan then
		return { "BuildPlan", x.x, x.y, x.rotation, id(x.block), x.breaking, describe(x.config, want[7]) } :: any
	elseif mt == StatusEntry then
		local out: { any } = { "StatusEntry", x.effect.id }
		for _, field in STATUS do
			table.insert(out, bits(x[field]))
		end
		return out
	elseif mt == ItemStack then
		return { "ItemStack", id(x.item), x.amount }
	elseif mt == LiquidStack then
		return { "LiquidStack", id(x.liquid), bits(x.amount) }
	elseif mt == EmptyDataAbility then
		return { "Ability", bits(x.data) }
	elseif mt == Queue then
		local items = {}
		for i = 1, x.size do
			items[i] = x:get(i - 1)
		end
		return list("Queue", items, x.size)
	elseif Seq.instanceOf(x) then
		return list(if mt == TypeIO.ClientBuildPlans then "ClientBuildPlans" else "Seq", x.items, x.size)
	elseif x.aimX ~= nil then
		return { "WeaponMount", bits(x.aimX), bits(x.aimY), x.shoot, x.rotate } :: any
	elseif x.requirements ~= nil and x.content ~= nil then
		return { "TechNode", x.content:getContentType().ordinal, x.content.id }
	end
	local length = JavaArray.length(x)
	-- The arrays the port returns without a type are named by the caller's use of them.
	local kind = if mt ~= nil and mt.javaKind ~= nil then `{mt.javaKind}[]` else t
	if t == "blank" then
		for i = 1, length do
			local blank = x[i] == nil or x[i] == 0 or x[i] == false
			if not blank then
				return { "not blank" }
			end
		end
		return { "blank", kind, length } :: any
	elseif kind == "int[]" or kind == "short[]" or kind == "boolean[]" then
		return { kind, table.move(x, 1, length, 1, {}) }
	end
	return list(kind, x, length)
end

-- Runs the body with the content loaded and the world Java's rows were made in.
local function inWorld(body: () -> ())
	local loaded, world, state = Vars.content, Vars.world, Vars.state
	local ok, err = pcall(function()
		Vars.init()
		Vars.content:createBaseContent()
		Vars.content:init()
		Vars.world = World.new()
		Vars.world:resize(20, 20)
		Vars.world.tiles:fill()
		local tile = Vars.world:tile(5, 6)
		local build: any = Building.new()
		build.tile = tile
		tile.blockField = Vars.content:block("battery")
		tile.build = build
		body()
	end)
	Vars.content, Vars.world, Vars.state = loaded, world, state
	if not ok then
		error(err, 0)
	end
end

local function written(name: string, ...: any): string
	local out = ByteArrayOutputStream.new();
	(TypeIO :: any)[name](Writes.new(DataOutputStream.new(out)), ...)
	return io.hex(out:toByteArray())
end

-- An error as VectorsSaves.java's error() writes it. A NullPointerException is any use of a nil.
local function errorText(err: any): string
	local t = Throwable.of(err)
	local name = Throwable.simpleName(t.className)
	local message = t:getMessage()
	if name == "RuntimeException" and message ~= nil and string.find(message, "attempt to index nil", 1, true) then
		return "NullPointerException"
	end
	return if message == nil then name else `{name}: {message}`
end

return keep({}, {
	["it writes and reads what Java does, and fails as Java does"] = function()
		inWorld(function()
			local rows = json.decode(fs.readFile("data/upstream/vectors/save-types.json"))
			local failures: { string } = {}
			local seen: { [string]: boolean } = {}
			for i, row in rows do
				local name = row.write or row.read
				seen[name] = true
				local args = {}
				for k, arg in row.args do
					args[k] = value(arg)
					if name == "writeObjectDouble" then
						args[k] = JavaNumber.toDouble(args[k])
					end
				end
				local out = ByteArrayOutputStream.new()
				local input = ByteArrayInputStream.new(unpackHex(row.input or ""))
				local over: any = if row.write
					then Writes.new(DataOutputStream.new(out))
					else Reads.new(DataInputStream.new(input))
				local bytes: any = nil
				if string.find(name, "ByteBuffer$") then
					bytes = if row.write
						then ByteBuffer.allocate(row.capacity)
						else ByteBuffer.wrap(unpackHex(row.input))
					over = bytes
				end
				local ok, got = pcall((TypeIO :: any)[name], over, table.unpack(args, 1, #row.args))
				local shown = `row {i}, {name}`
				if row.error ~= nil then
					local text = if ok then "no error" else errorText(got)
					-- Java's message names the class of an object of an unknown type.
					if row.error == "IllegalArgumentException" then
						text = string.gsub(text, ": Unknown object type:.*", "")
					end
					if text ~= row.error then
						table.insert(failures, `{shown}: {text}, Java's {row.error}`)
					end
				elseif not ok then
					table.insert(failures, `{shown}: {errorText(got)}`)
				elseif row.read then
					local ok2, err = pcall(assert.equal, describe(got, row.got), row.got)
					if not ok2 then
						table.insert(failures, `{shown}: {err}`)
					end
				end
				local wrote = if bytes ~= nil then bytes:array() else out:toByteArray()
				local left = if bytes ~= nil then bytes:remaining() else input:available()
				if row.write and io.hex(wrote) ~= io.hex(unpackHex(row.hex)) then
					table.insert(failures, `{shown}: wrote other bytes than {string.sub(row.hex, 1, 80)}`)
				elseif row.left ~= nil and row.left ~= left then
					table.insert(failures, `{shown}: left {left} bytes, Java {row.left}`)
				end
			end
			assert.none(failures, calls.summary(failures))
			assert.truthy(#rows > 1050 and seen.writeObject and seen.readStatus, "the rows are there")
			assert.truthy(
				seen.readMenuResult and seen.readUiBuilder and seen.readStringByteBuffer,
				"the packets' rows are there"
			)
		end)
	end,

	["a menu's strings have a limit together, as Java's have"] = function()
		local rows = json.decode(fs.readFile("data/upstream/vectors/save-menus.json"))
		local failures: { string } = {}
		for i, row in rows do
			local out = ByteArrayOutputStream.new()
			local write = Writes.new(DataOutputStream.new(out))
			local texts = {}
			write:l(0, 3)
			local result = if row.result[1] ~= nil then string.rep(row.result[1], row.result[2]) else nil
			TypeIO.writeString(write, result)
			write:s(#row.values)
			for k, v in row.values do
				local name = string.rep(v[1], v[2])
				texts[k] = { name, if v[3] ~= nil then string.rep(v[3], v[4]) else 1 } :: { any }
				write:str(name)
				write:b(if v[3] == nil then 0 else 2)
				if v[3] == nil then
					write:f(1)
				else
					write:str(texts[k][2])
				end
			end
			local input = ByteArrayInputStream.new(out:toByteArray())
			local ok, got = pcall(TypeIO.readMenuResult, Reads.new(DataInputStream.new(input)))
			local text = if ok then `{got.values.size} values` else errorText(got)
			local want = if row.error ~= nil then row.error else `{row.count} values`
			if text ~= want or input:available() ~= row.left then
				table.insert(failures, `row {i}: {text}, {input:available()} left, Java's {want}, {row.left}`)
			elseif ok then
				assert.equal({ got.tokenHi, got.tokenLo, got.result }, { 0, 3, result } :: { any })
				for _, pair in texts do
					assert.equal(got.values:get(pair[1]), pair[2])
				end
			end
		end
		assert.none(failures, calls.summary(failures))
		assert.equal(#rows, 208)
	end,

	["rules, objectives and markers have a longest length"] = function()
		-- What they read and write is in JsonIO.spec.luau. No byte follows the length, so one that passes runs out.
		local limits = {
			readRules = { 100000, "ArcRuntimeException: Rules too long" },
			readObjectives = { 59999, "RuntimeException: Objectives bytes too long: 60000" },
			readObjectiveMarker = { 40000, "ArcRuntimeException: Objective marker too long" },
		} :: { [string]: { any } }
		for name, limit in limits do
			local function read(length: number): () -> ()
				local bytes = io.unhex(string.format("%08x", length))
				return function()
					(TypeIO :: any)[name](Reads.new(DataInputStream.new(ByteArrayInputStream.new(bytes))))
				end
			end
			assert.errors(read(limit[1]), "EOFException")
			assert.errors(read(limit[1] + 1), limit[2])
		end
	end,

	["an id that nothing has reads as nothing, and a controller that can't be read again as another"] = function()
		local function reads(hex: string): any
			return Reads.new(DataInputStream.new(ByteArrayInputStream.new(io.unhex(hex))))
		end
		-- A snapshot of a unit that isn't there asks the client whether it is gone, and a server has no client.
		assert.errors(function()
			TypeIO.readUnitContainer(reads("7ffffff003"))
		end, "NullPointerException")
		-- An id that no unit, player or entity has.
		assert.equal(TypeIO.readUnit(reads("027ffffff0")), nil)
		assert.equal(TypeIO.readPosEntity(reads("7ffffff0")), nil)
		assert.equal(TypeIO.readEntity(reads("ffffffff")), nil)
		assert.equal(TypeIO.UnitBox.new(0x7ffffff0):unbox(), nil)
		-- A formation's controller is skipped, as a player's who left is, and a player's is written. Any other in the place
		-- of a player's becomes a GroundAI's. tests/core/entities/EntitySaves.spec.luau has every form.
		local prev = {}
		assert.truthy(rawequal(TypeIO.readController(reads("0100000005"), prev), prev))
		assert.truthy(rawequal(TypeIO.readController(reads("007ffffff0"), prev), prev))
		assert.truthy(GroundAI.instanceOf(TypeIO.readController(reads("02"), prev)))
		assert.equal(written("writeController", { components = { PlayerComp = true }, id = 9 }), "0000000009")
	end,

	["a client makes the units it doesn't have, but not one it was told is gone"] = function()
		inWorld(function()
			local rows = json.decode(fs.readFile("data/upstream/vectors/save-clients.json"))
			local client, player, app = Vars.netClient, Vars.player, Core.app;
			-- Without a player, a unit nobody controls counts as the player's own.
			(Vars :: any).player = { components = { PlayerComp = true }, id = 1 }
			-- Without a core, a team may have no units: each new one is dead at once, and would be destroyed after the frame.
			local core: any = Core
			core.app = { post = function() end }
			local ok, err = pcall(function()
				for i, row in rows do
					-- What NetClient keeps: the ids of removed entities.
					local removed: { [number]: boolean } = {}
					local fake: any = {}
					function fake.isEntityUsed(_self: any, entity: number): boolean
						return removed[entity] == true
					end
					function fake.addRemovedEntity(_self: any, entity: number)
						removed[entity] = true
					end
					(Vars :: any).netClient = fake
					if row.kind == 1 then
						fake:addRemovedEntity(row.id)
					end
					for k, want in row.seen do
						TypeIO.readUnitContainer(
							Reads.new(DataInputStream.new(ByteArrayInputStream.new(io.unhex(row.input))))
						)
						local there: any = Groups.unit:getByID(row.id)
						local got: { any } = { false, Groups.unit:size(), fake:isEntityUsed(row.id) } :: { any }
						if there ~= nil then
							local fields = { there.x, there.y, there.rotation, there.health, there.shield }
							for f, x in fields do
								fields[f] = bits(x)
							end
							got =
								table.move({ there.type.id, there.team.id, got[2], got[3] }, 1, 4, 6, fields :: { any })
						end
						assert.equal(got, want, `row {i}, snapshot {k}`)
						if row.kind == 2 and there ~= nil then
							there:remove()
						end
					end
				end
			end);
			(Vars :: any).netClient, (Vars :: any).player = client, player
			core.app = app
			Groups.clear()
			if not ok then
				error(err, 0)
			end
			assert.equal(#rows, 48)
		end)
	end,

	["what only needs its argument's fields is written"] = function()
		assert.equal(
			written("writeTraceInfo", {
				ip = "1",
				uuid = "u",
				locale = nil,
				modded = true,
				mobile = false,
				timesJoined = 3,
				timesKicked = 4,
				ips = { "a" },
				names = table.create(13, "b"),
			}),
			"01000131"
				.. "01000175"
				.. "00"
				.. "0100"
				.. "00000003"
				.. "00000004"
				.. "0101000161"
				.. "0c"
				.. string.rep("01000162", 12)
		)
		local calls2: { string } = {}
		local unit: any = { id = 7 }
		function unit.classId()
			return 0x105
		end
		function unit.beforeWrite()
			table.insert(calls2, "beforeWrite")
		end
		function unit.writeSync(_self: any, write: any)
			table.insert(calls2, "writeSync")
			write:b(1)
		end
		assert.equal(written("writeUnitContainer", { unit = unit }), "000000070501")
		assert.equal(calls2, { "beforeWrite", "writeSync" })
	end,

	["a plain value is written as the Java type it is read as"] = function()
		assert.equal(written("writeObject", 5), "0100000005")
		assert.equal(written("writeObject", 2147483648), "020000000080000000")
		assert.equal(written("writeObject", -0), "0380000000")
		assert.equal(written("writeObject", 0.5), "033f000000")
		assert.equal(written("writeObject", 0.1), "0b3fb999999999999a")
		assert.equal(written("writeObject", { 1, 2 }), "1500020000000100000002")
		assert.equal(written("writeObject", { Point2.new(1, 2) }), "080100010002")
		assert.equal(written("writeObject", { 1, 0.5 } :: { any }), "1600000002" .. "0100000001" .. "033f000000")
		assert.errors(function()
			written("writeObject", {})
		end, "an empty array needs its type")
		assert.errors(function()
			written("writeObject", { a = 1 })
		end, "IllegalArgumentException: Unknown object type")
	end,

	["writeStringData and readStringData hold the UTF-8 bytes, or a length of -1"] = function()
		local function out(s: string?): string
			local bytes = ByteArrayOutputStream.new()
			TypeIO.writeStringData(DataOutputStream.new(bytes), s)
			return io.hex(bytes:toByteArray())
		end
		local function back(hex: string): string?
			return TypeIO.readStringData(DataInputStream.new(ByteArrayInputStream.new(io.unhex(hex))))
		end
		assert.equal(out("é😀"), "0006c3a9f09f9880")
		assert.equal(back("0006c3a9f09f9880"), "é😀")
		assert.equal(out(nil), "ffff")
		assert.equal(back("ffff"), nil)
		assert.equal(back("0002c328"), utf8.char(0xfffd) .. "(")
		assert.errors(function()
			back("fffe")
		end, "NegativeArraySizeException: -2")
	end,

	["a unit of a block is read from a building that can be controlled"] = function()
		inWorld(function()
			local build: any = Vars.world:build(5, 6)
			local unit = {}
			build[ControlBlock] = true
			function build.unit()
				return unit
			end
			local input = ByteArrayInputStream.new(io.unhex("0100050006"))
			assert.truthy(rawequal(TypeIO.readUnit(Reads.new(DataInputStream.new(input))), unit))
			assert.truthy(rawequal(TypeIO.BuildingBox.new(Point2.pack(5, 6)):unbox(), build))
		end)
	end,

	["BuildingBox and UnitBox print as Java's do"] = function()
		assert.equal(tostring(TypeIO.BuildingBox.new(5)), "BuildingBox{pos=5}")
		assert.equal(tostring(TypeIO.UnitBox.new(6)), "UnitBox{id=6}")
	end,
})
