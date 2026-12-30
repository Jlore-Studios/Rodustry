--!strict
-- Rodustry: original file (GPL-3.0).
-- JsonIO, and what reads and writes through it (Rules, SpawnGroup, Maps' filters and waves, TypeIO's rules), against Java
-- (data/upstream/vectors/save-json.json, by tools/extract/VectorsSaves.java's json()). Each row is a kind, a Java class,
-- the text read, what Java then wrote, and the exceptions it threw instead.
local fs = require("@lune/fs")
local assert = require("../../assert")
local json = require("../../../tools/json")
local ByteArrayInputStream = require("../../../src/core/java/ByteArrayInputStream")
local ByteArrayOutputStream = require("../../../src/core/java/ByteArrayOutputStream")
local Class = require("../../../src/core/java/Class")
local DataInputStream = require("../../../src/core/java/DataInputStream")
local DataOutputStream = require("../../../src/core/java/DataOutputStream")
local JsonIO = require("../../../src/core/io/JsonIO")
local MapMarkers = require("../../../src/core/game/MapMarkers")
local MapObjectives = require("../../../src/core/game/MapObjectives")
local Maps = require("../../../src/core/maps/Maps")
local Reads = require("../../../src/core/arc/util/io/Reads")
local Rules = require("../../../src/core/game/Rules")
local Threads = require("../../../src/core/arc/util/Threads")
local Throwable = require("../../../src/core/java/Throwable")
local TypeIO = require("../../../src/core/io/TypeIO")
local Vars = require("../../../src/core/Vars")
local Writes = require("../../../src/core/arc/util/io/Writes")

local null = {}
local rows = json.decode(fs.readFile("data/upstream/vectors/save-json.json"), { null = null })

-- The game the rows are read in: another spec in this process may have started one since.
local content: any = nil
local function inGame()
	if content == nil or Vars.content ~= content then
		Vars.init()
		Vars.content:createBaseContent()
		Vars.content:init()
		content = Vars.content
	end
end
-- Without new(), which listens for events: what the specs ask of it needs none of its fields.
local maps: any = setmetatable({}, Maps)

local function hex(bytes: buffer): string
	local out = table.create(buffer.len(bytes))
	for i = 0, buffer.len(bytes) - 1 do
		out[i + 1] = string.format("%02x", buffer.readu8(bytes, i))
	end
	return table.concat(out)
end

local function written(value: any, class: any): string
	return if value == nil then "null" else JsonIO.write(value, if class:isArray() then class else nil)
end

local function bytesOf(value: any, class: any): buffer
	local out = ByteArrayOutputStream.new()
	JsonIO.writeBytes(value, nil, DataOutputStream.new(out), if class:isArray() then class else nil)
	return out:toByteArray()
end

local MARKER = Class.forName("mindustry.game.MapObjectives$ObjectiveMarker")

local function readsOf(out: any): any
	return Reads.new(DataInputStream.new(ByteArrayInputStream.new(out:toByteArray())))
end

local kinds: { [string]: (class: any, text: any) -> any } = {
	read = function(class, text)
		return written(JsonIO.read(class, text), class)
	end,
	bytes = function(class, text)
		return hex(bytesOf(JsonIO.read(class, text), class))
	end,
	unbytes = function(class, text)
		return written(
			JsonIO.readBytes(
				class,
				nil,
				DataInputStream.new(ByteArrayInputStream.new(bytesOf(JsonIO.read(class, text), class)))
			),
			class
		)
	end,
	tag = function(class)
		return JsonIO.json:getTag(class)
	end,
	filters = function(_, text)
		return JsonIO.write(maps:readFilters(text))
	end,
	waves = function(_, text)
		local groups = maps:readWaves(text)
		return if text == nil
			then maps:writeWaves(nil) .. tostring(groups):gsub("nil", "null")
			else maps:writeWaves(groups)
	end,
	print = function(_, text)
		return JsonIO.print(text)
	end,
	copy = function(_, text)
		return JsonIO.write(JsonIO.read(Rules, text):copy())
	end,
	base = function(_, text)
		local base = Rules.new()
		base.waves = true
		base.fog = true
		base.winWave = 77
		return JsonIO.write(JsonIO.readBase(base, text))
	end,
	into = function(_, text)
		return JsonIO.write(JsonIO.copy(JsonIO.read(Rules, text), Rules.new()))
	end,
	packet = function(_, text)
		local out = ByteArrayOutputStream.new()
		TypeIO.writeRules(Writes.new(DataOutputStream.new(out)), JsonIO.read(Rules, text))
		local back = TypeIO.readRules(Reads.new(DataInputStream.new(ByteArrayInputStream.new(out:toByteArray()))))
		return string.sub(hex(out:toByteArray()), 1, 40) .. JsonIO.write(back)
	end,
	objectives = function(_, text)
		local out = ByteArrayOutputStream.new()
		TypeIO.writeObjectives(Writes.new(DataOutputStream.new(out)), JsonIO.read(MapObjectives, text))
		return string.sub(hex(out:toByteArray()), 1, 16) .. JsonIO.write(TypeIO.readObjectives(readsOf(out)))
	end,
	marker = function(_, text)
		local out = ByteArrayOutputStream.new()
		TypeIO.writeObjectiveMarker(Writes.new(DataOutputStream.new(out)), JsonIO.read(MARKER, text))
		return string.sub(hex(out:toByteArray()), 1, 16)
			.. JsonIO.json:toJson(TypeIO.readObjectiveMarker(readsOf(out)), MARKER)
	end,
	markers = function(_, text)
		local markers = MapMarkers.new()
		for i, marker in JsonIO.read(MARKER:arrayType(), text) do
			markers:add((i - 1) * 7919 % 100 - 20, marker)
		end
		local out = ByteArrayOutputStream.new()
		markers:write(DataOutputStream.new(out))
		local back = MapMarkers.new()
		back:read(DataInputStream.new(ByteArrayInputStream.new(out:toByteArray())))
		local parts = { hex(out:toByteArray()) }
		for _, list in { back.worldMarkers, back.mapMarkers, back.lightMarkers } do
			table.insert(parts, "/")
			for _, m in list do
				table.insert(parts, `{m.world},{m.minimap},{m.light}`)
			end
		end
		return table.concat(parts, " ")
	end,
}

-- An exception and its causes, each by its simple name.
local function thrown(caught: any): string
	if string.find(tostring(caught), "key cannot be null.", 1, true) then
		return "IllegalArgumentException" -- ObjectMap's
	end
	local names = {}
	local at: any = Throwable.of(caught)
	while at ~= nil do
		table.insert(names, Throwable.simpleName(at.className))
		at = at.cause
	end
	return table.concat(names, " < ")
end

local tests: { [string]: () -> () } = {}

for kind, call in kinds do
	tests[`{kind}: every row is Java's`] = function()
		inGame()
		local wrong, count = {}, 0
		for i, row in rows do
			if row[1] ~= kind then
				continue
			end
			count += 1
			local text = if row[3] == null then nil else row[3]
			local ok, got = pcall(call, if row[2] == "" then nil else Class.forName(row[2]), text)
			local expected = if row[5] == null then row[4] else row[5]
			if not ok then
				local names = thrown(got)
				-- An error of Luau's own, or of the port's, shows its text.
				got = if string.find(names, "RuntimeException$") then `{names}: {got}` else names
			end
			if ok ~= (row[5] == null) or got ~= expected then
				table.insert(
					wrong,
					`row {i} {row[2]} {string.sub(tostring(text), 1, 300)}:\n  Java {expected}\n  got  {got}`
				)
			end
		end
		assert.truthy(count > 0, `no {kind} rows`)
		assert.none(wrong, `{kind} rows that differ from Java's, of {count}`)
	end
end

tests["a new game's content makes new default values"] = function()
	inGame()
	assert.equal(JsonIO.write(Rules.new()), "{teams:{},attributes:{},objectives:[]}")
	content = nil
	inGame()
	assert.equal(JsonIO.write(Rules.new()), "{teams:{},attributes:{},objectives:[]}")
end

tests["the default filters leave out what the editor hides"] = function()
	inGame()
	local function scattersOn(floor: any): number
		return maps:readFilters(nil):select(function(filter: any): boolean
			return filter.flooronto == floor
		end).size
	end
	local floor = Vars.content:block("stone")
	assert.equal(scattersOn(floor), 1)
	floor.inEditor = false
	local count = scattersOn(floor)
	floor.inEditor = true
	assert.equal(count, 0)
end

tests["what a packet's rules are read from can wait between its parts, and they are the same"] = function()
	inGame()
	local rules = Rules.new()
	rules.winWave, rules.fog = 77, true
	local out = ByteArrayOutputStream.new()
	TypeIO.writeRules(Writes.new(DataOutputStream.new(out)), rules)
	local whole = JsonIO.write(TypeIO.readRules(readsOf(out)))
	local waits, back = 0, nil :: any
	Threads.setSlice(function()
		waits += 1
		coroutine.yield()
	end)
	local thread = coroutine.create(function()
		back = TypeIO.readRules(readsOf(out))
	end)
	local ok, why = true, nil :: any
	while ok and coroutine.status(thread) ~= "dead" do
		assert.equal(back, nil)
		ok, why = coroutine.resume(thread)
	end
	Threads.setSlice(nil)
	assert.equal(ok, true, tostring(why))
	assert.equal(waits, 3)
	assert.equal(JsonIO.write(back), whole)
end

return tests
