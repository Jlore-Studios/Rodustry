--!strict
-- Rodustry: original file (GPL-3.0).
-- The menu builders (src/core/ui/builder): UiKey, UiBuilder, UiDslParser, UiDslWriter, MenuResult and MenuBuilder,
-- against what Java gave (data/upstream/vectors/uibuilder.json, from tools/extract/VectorsUi.java): about a thousand
-- sources parsed, written back as text and as bytes, or refused with a message; every method of every builder; the
-- bytes a node reader refuses; and menu results.

local fs = require("@lune/fs")
local assert = require("../../../assert")
local json = require("../../../../tools/json")
local ByteArrayInputStream = require("../../../../src/core/java/ByteArrayInputStream")
local ByteArrayOutputStream = require("../../../../src/core/java/ByteArrayOutputStream")
local Color = require("../../../../src/core/arc/graphics/Color")
local DataInputStream = require("../../../../src/core/java/DataInputStream")
local DataOutputStream = require("../../../../src/core/java/DataOutputStream")
local Long = require("../../../../src/core/java/Long")
local MenuBuilder = require("../../../../src/core/ui/builder/MenuBuilder")
local MenuResult = require("../../../../src/core/ui/builder/MenuResult")
local Num = require("../../../../src/core/java/Num")
local Reads = require("../../../../src/core/arc/util/io/Reads")
local SerializationException = require("../../../../src/core/arc/util/serialization/SerializationException")
local UiBuilder: any = require("../../../../src/core/ui/builder/UiBuilder")
local UiDslParser = require("../../../../src/core/ui/builder/UiDslParser")
local UiKey = require("../../../../src/core/ui/builder/UiKey")
local Vars = require("../../../../src/core/Vars")
local Writes = require("../../../../src/core/arc/util/io/Writes")

local vectors = json.decode(fs.readFile("data/upstream/vectors/uibuilder.json"))
local NodeBuilder = UiBuilder.NodeBuilder

local function toHex(node: any): string
	local out = ByteArrayOutputStream.new()
	node:write(Writes.new(DataOutputStream.new(out)))
	local bytes = buffer.tostring(out:toByteArray())
	return (string.gsub(bytes, ".", function(c)
		return string.format("%02x", string.byte(c))
	end))
end

local function read(hex: string): any
	local bytes = string.gsub(hex, "%x%x", function(x)
		return string.char(tonumber(x, 16) :: number)
	end)
	return NodeBuilder.read(Reads.new(DataInputStream.new(ByteArrayInputStream.new(buffer.fromstring(bytes)))))
end

-- An argument or a value as the vectors write it.
local function decode(value: any): any
	if type(value) ~= "table" then
		return value
	elseif value.float then
		return Num.intBitsToFloat(value.float)
	elseif value.color then
		local c = value.color
		local f = Num.intBitsToFloat
		return Color.new(f(c[1]), f(c[2]), f(c[3]), f(c[4]))
	elseif value.enum then
		return { name = value.enum, ordinal = value.ordinal }
	end
	return read(value.node)
end

local MADE: { [string]: { any } } = {
	label = { "made" },
	button = { "made" },
	imageButton = { "made" },
	field = { "made" },
	slider = { 0, 1, 0.1 },
}

return {
	["UiKey has Java's constants in Java's order"] = function()
		assert.equal(#UiKey.all, #vectors.keys)
		for i, name in vectors.keys do
			assert.equal(UiKey.all[i].name, name)
			assert.equal(UiKey.all[i].ordinal, i - 1)
			assert.truthy(UiKey.valueOf(name) == UiKey.all[i], name)
		end
		assert.equal(UiKey.valueOf("all"), nil)
		assert.equal(UiKey.valueOf("valueOf"), nil)
	end,

	["every source parses, or fails, as Java's does"] = function()
		local failures: { string } = {}
		local parsed, refused = 0, 0
		for _, want in vectors.parses do
			local ok, result: any = pcall(UiDslParser.parse, want.source)
			if want.error then
				refused += 1
				if ok then
					table.insert(failures, `{want.source}: parsed, but Java throws {want.message}`)
				elseif type(result) ~= "table" or result.className ~= SerializationException.className then
					table.insert(failures, `{want.source}: {tostring(result)}`)
				elseif result:getMessage() ~= want.message then
					table.insert(failures, `{want.source}: {result:getMessage()}, not {want.message}`)
				end
				continue
			end
			parsed += 1
			if not ok then
				table.insert(failures, `{want.source}: {tostring(result)}`)
			elseif result:toString() ~= want.text then
				table.insert(failures, `{want.source}: writes {result:toString()}, not {want.text}`)
			elseif toHex(result) ~= want.bytes then
				table.insert(failures, `{want.source}: bytes {toHex(result)}, not {want.bytes}`)
			elseif toHex(read(want.bytes)) ~= want.bytes then
				table.insert(failures, `{want.source}: its bytes don't read back`)
			end
		end
		assert.none(failures, "sources")
		assert.truthy(parsed > 100 and refused > 100, `{parsed} parsed, {refused} refused`)
	end,

	["every builder method adds what Java's does"] = function()
		local failures: { string } = {}
		for _, want in vectors.calls do
			local node = UiBuilder[want.factory](table.unpack(MADE[want.factory] or {}))
			local args = {}
			for i, arg in want.args do
				args[i] = decode(arg)
			end
			local label = `{want.factory}.{want.method}`
			local method = node[want.method]
			if method == nil then
				table.insert(failures, `{label}: missing`)
				continue
			end
			local result = method(node, table.unpack(args))
			if result ~= node then
				table.insert(failures, `{label}: doesn't return its node`)
			elseif node:toString() ~= want.text then
				table.insert(failures, `{label}: writes {node:toString()}, not {want.text}`)
			elseif toHex(node) ~= want.bytes then
				table.insert(failures, `{label}: bytes {toHex(node)}, not {want.bytes}`)
			end
		end
		assert.none(failures, "calls")
	end,

	["the factories with arguments make Java's nodes"] = function()
		assert.equal(toHex(UiBuilder.image("cat")), vectors.makes[1])
		assert.equal(toHex(UiBuilder.check("box")), vectors.makes[2])
		assert.equal(toHex(UiBuilder.slider(0.1, 7, 1 / 3)), vectors.makes[3])
		assert.equal(toHex(UiBuilder.parse("label: a row")), vectors.makes[4])
	end,

	["a reader refuses the bytes Java's refuses"] = function()
		for _, want in vectors.reads do
			local ok, result = pcall(read, want.bytes)
			assert.equal(ok, want.error == nil, `{want.bytes}: {tostring(result)}`)
			if ok then
				assert.equal(result:toString(), want.text, want.bytes)
			end
		end
	end,

	["a string, a number and a boolean are found by key and type"] = function()
		local node = UiBuilder.table():width(3):prop(UiKey.width, "wide"):width(4):prop(UiKey.width, true)
		assert.equal(node:num(UiKey.width), 3)
		assert.equal(node:str(UiKey.width), "wide")
		assert.equal(node:bool(UiKey.width), true)
		assert.equal(node:num(UiKey.height), nil)
		assert.equal(node:num(UiKey.height, 7), 7)
		assert.equal(node:str(UiKey.height), nil)
		assert.equal(node:str(UiKey.height, "x"), "x")
		assert.equal(node:bool(UiKey.height), false)
		assert.equal(node:bool(UiKey.height, true), true)
	end,

	["an entry prints as Java's, and only a node is a NodeBuilder"] = function()
		local root = UiBuilder.parse("width: 5 height: 0.5 grow: true id: name row label: x")
		assert.equal(root.entries.size, #vectors.entries)
		for i, text in vectors.entries do
			assert.equal(root.entries:get(i - 1):toString(), text)
		end
		assert.truthy(NodeBuilder.instanceOf(root) and NodeBuilder.instanceOf(UiBuilder.space()))
		for _, other in { root.entries, root.entries:get(0), {}, "table", 5 } :: { any } do
			assert.equal(NodeBuilder.instanceOf(other), false)
		end
	end,

	["MenuResult's limits are Java's"] = function()
		assert.equal(MenuResult.maxResultLen, vectors.limits[1])
		assert.equal(MenuResult.maxValueLen, vectors.limits[2])
		assert.equal(MenuResult.maxTotalStringLen, vectors.limits[3])
		assert.equal(MenuResult.maxTotalValues, vectors.limits[4])
		local result = MenuResult.new()
		assert.equal(result.tokenHi, 0)
		assert.equal(result.tokenLo, 0)
	end,

	["a menu's results read and print as Java's"] = function()
		for i, want in vectors.results do
			local result = MenuResult.new(want.result)
			result.tokenHi, result.tokenLo = Long.fromHex(want.token)
			for _, put in want.puts do
				result.values:put(put[1], decode(put[2]))
			end
			assert.equal(result:wasCancelled(), want.cancelled, `{i} wasCancelled`)
			assert.equal(result:is("ok"), want.ok, `{i} is ok`)
			assert.equal(result:is(nil), want.null, `{i} is null`)
			for k, id in vectors.ids do
				local get = want.gets[k]
				local label = `{i} {id}`
				-- A null in the vectors' array reads as nil.
				assert.equal(result:getString(id), get[1], label)
				assert.equal(result:getString(id, "def"), get[2], label)
				assert.equal(result:getFloat(id), Num.intBitsToFloat(get[3]), label)
				assert.equal(result:getFloat(id, 5.5), Num.intBitsToFloat(get[4]), label)
				assert.equal(result:getBool(id), get[5], label)
				assert.equal(result:getBool(id, true), get[6], label)
			end
			assert.equal(result:toString(), want.text, `{i} toString`)
		end
	end,

	["MenuBuilder keeps what it's given, and sends it"] = function()
		local menu = MenuBuilder.of("label: hi")
		assert.equal(menu.ui:toString(), "label: hi\n")
		assert.equal(menu.titleField, nil)
		assert.truthy(menu.hideOnClickField and menu.hideExistingField and menu.fillScreenField)
		assert.equal(menu.idField, 0)
		assert.equal(menu.tokenHi, 0)
		assert.equal(menu.tokenLo, 0)
		local same = menu:title("Title"):hideOnClick(false):hideExisting(false):fillScreen(false):token(1, 2):id(9)
		assert.truthy(same == menu)
		assert.equal(menu.titleField, "Title")
		assert.truthy(not (menu.hideOnClickField or menu.hideExistingField or menu.fillScreenField))
		assert.equal(menu.tokenHi, 1)
		assert.equal(menu.tokenLo, 2)
		assert.equal(menu.idField, 9)
		local ui = UiBuilder.table()
		assert.truthy(MenuBuilder.of(ui).ui == ui)

		local net, sent = Vars.net, {}
		local server = false
		local function hear(who: string)
			return function(_: any, packet: any, reliable: boolean)
				table.insert(sent, { who, packet, reliable } :: { any })
			end
		end
		Vars.net = {
			server = function()
				return server
			end,
			client = function()
				return false
			end,
			send = hear("all"),
		} :: any
		local con = { sendStreamAsync = true, send = hear("one") }
		local ok, e = pcall(function()
			-- only a server sends
			menu:show({ con = con })
			menu:show({})
			menu:showAll()
			menu:update({}, "id")
			assert.equal(#sent, 0)
			server = true
			menu:show({ con = con })
			menu:showAll()
			menu:update({ con = con }, "part")
			assert.errors(function()
				menu:show({})
			end, "")
		end)
		Vars.net = net
		if not ok then
			error(e, 0)
		end
		assert.equal(#sent, 3)
		for i, who in { "one", "all" } do
			local to, packet, reliable = table.unpack(sent[i])
			assert.equal(to, who)
			assert.equal(reliable, true)
			assert.equal(packet.call, "menuBuilder")
			assert.equal({ packet.id, packet.token[1], packet.token[2] }, { 9, 1, 2 })
			assert.equal(packet.title, "Title")
			assert.equal({ packet.hideOnClick, packet.hidePrevious, packet.fillScreen }, { false, false, false })
			assert.truthy(packet.builder == menu.ui)
		end
		local to, packet = table.unpack(sent[3])
		assert.equal(
			{ to, packet.call, packet.id, packet.tableId } :: { any },
			{ "one", "menuBuilderUpdate", 9, "part" }
		)
		assert.truthy(packet.builder == menu.ui)
	end,
}
