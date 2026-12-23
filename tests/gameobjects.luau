--!strict
-- Rodustry: original file (GPL-3.0).
-- For the game specs: the objectives, markers and arguments tools/extract/VectorsGame.java writes (its enc and
-- stateOf), read back and held against the port's objects field by field.
local fs = require("@lune/fs")
local assert = require("./assert")
local calls = require("./calls")
local json = require("../tools/json")
local Blocks = require("../src/core/content/Blocks")
local Color = require("../src/core/arc/graphics/Color")
local I18NBundle = require("../src/core/arc/util/I18NBundle")
local Point2 = require("../src/core/arc/math/geom/Point2")
local Team = require("../src/core/game/Team")
local Vars = require("../src/core/Vars")

local null = {}

local gameobjects = {}

-- What null reads as.
gameobjects.null = null

-- data/upstream/vectors/game-<name>.json.
function gameobjects.load(name: string): any
	return json.decode(fs.readFile(`data/upstream/vectors/game-{name}.json`), { null = null })
end

local function show(value: any): string
	if type(value) ~= "table" then
		return calls.show(value)
	elseif value == null then
		return "null"
	end
	local out = {}
	for i, item in value do
		out[i] = show(item)
	end
	return `[{table.concat(out, ", ")}]`
end

-- The value of an argument written as [type, value].
function gameobjects.argument(written: any): any
	local kind, value = written[1], written[2]
	if value == null then
		return nil
	elseif kind == "float" then
		return calls.float(value)
	elseif kind == "Color" then
		return Color.new(calls.float(value[1]), calls.float(value[2]), calls.float(value[3]), calls.float(value[4]))
	elseif kind == "Team" then
		return Team.get(value)
	elseif kind == "Item" or kind == "UnlockableContent" then
		return Vars.content:item(value)
	elseif kind == "Block" then
		return (Blocks :: any)[value]
	elseif kind == "UnitType" then
		return Vars.content:unit(value)
	elseif kind == "Point2[]" then
		local points = {}
		for i, point in value do
			points[i] = Point2.new(point[1], point[2])
		end
		return points
	end
	assert.truthy(kind == "int" or kind == "byte" or kind == "String" or kind == "Object", `a type: {kind}`)
	return value
end

-- class.new with the written arguments.
function gameobjects.make(class: any, args: { any }): any
	local values = {}
	for i, written in args do
		values[i] = gameobjects.argument(written)
	end
	return class.new(table.unpack(values, 1, #args))
end

-- Whether the port's value is the one Java wrote for a field of this type.
function gameobjects.matches(kind: string, got: any, want: any): boolean
	if want == null then
		return got == nil
	elseif got == nil then
		return false
	elseif kind == "float" then
		return calls.same(got, calls.float(want))
	elseif kind == "float[]" then
		-- Every key counts, past a hole too.
		local count = 0
		for _ in got do
			count += 1
		end
		if count ~= #want then
			return false
		end
		for i, bits in want do
			if not calls.same(got[i], calls.float(bits)) then
				return false
			end
		end
		return true
	elseif kind == "Color" then
		return calls.same(got.r, calls.float(want[1]))
			and calls.same(got.g, calls.float(want[2]))
			and calls.same(got.b, calls.float(want[3]))
			and calls.same(got.a, calls.float(want[4]))
	elseif kind == "Vec2" then
		return calls.same(got.x, calls.float(want[1])) and calls.same(got.y, calls.float(want[2]))
	elseif kind == "Point2" then
		return got.x == want[1] and got.y == want[2]
	elseif kind == "Point2[]" then
		if #got ~= #want then
			return false
		end
		for i, point in want do
			if not gameobjects.matches("Point2", got[i], point) then
				return false
			end
		end
		return true
	elseif kind == "String[]" then
		return table.concat(got, "\0") == table.concat(want, "\0") and #got == #want
	elseif kind == "ObjectiveMarker[]" then
		return #got == #want
	elseif kind == "Seq" then
		return got.size == #want
	elseif kind == "Team" then
		return got.id == want
	elseif kind == "TextureHolder" then
		return if type(got.value) == "table" then got.value.name == want else got.value == want
	elseif type(got) == "table" then
		return got.name == want
	end
	return got == want
end

-- What the port's object has that Java's state doesn't, or the other way. Fields the port has and Java's state leaves
-- out are the regions it holds.
function gameobjects.differences(state: { [string]: any }, object: any): { string }
	local wrong = {}
	for name, written in state do
		if not gameobjects.matches(written[1], object[name], written[2]) then
			table.insert(wrong, `{name}: got {calls.show(object[name])}, Java {show(written)}`)
		end
	end
	return wrong
end

-- The names of the object's fields that Java's state doesn't have.
function gameobjects.extra(state: { [string]: any }, object: any): { string }
	local names = {}
	for name in object do
		if state[name] == nil then
			table.insert(names, name)
		end
	end
	table.sort(names)
	return names
end

-- VectorsGame.Shown: a bundle that shows what it is asked for.
function gameobjects.bundle(): any
	local bundle = I18NBundle.createEmptyBundle() :: any
	function bundle:format(key: string, args: { any }): string
		local shown = {}
		for i, arg in args do
			shown[i] = tostring(arg)
		end
		return `{key}({table.concat(shown, "|")})`
	end
	function bundle:get(key: string, def: string?): string
		return if def == nil then I18NBundle.get(self, key) else `<{key}/{def}>`
	end
	return bundle
end

return gameobjects
