--!strict
-- Rodustry: original file (GPL-3.0).
-- Arc's 3D math (src/core/arc/math/geom: Mat3D, Quat, Ray, Frustum, Intersector3D, Icosphere, MeshResult) against what
-- Arc answered, bit for bit: data/upstream/vectors/g3d.json, from tools/extract/VectorsMapsG3d.java, whose reflection
-- calls every public method and overload. Each call is [class, method, arguments, result, the argument that the result
-- is or -1, the arguments it changed]. An argument that Java left alone must be as it was.

local fs = require("@lune/fs")
local assert = require("../../../../assert")
local calls = require("../../../../calls")
local json = require("../../../../../tools/json")
local Affine2 = require("../../../../../src/core/arc/math/Affine2")
local Frustum = require("../../../../../src/core/arc/math/geom/Frustum")
local Icosphere = require("../../../../../src/core/arc/math/geom/Icosphere")
local Intersector3D = require("../../../../../src/core/arc/math/geom/Intersector3D")
local Mat = require("../../../../../src/core/arc/math/Mat")
local Mat3D = require("../../../../../src/core/arc/math/geom/Mat3D")
local MeshResult = require("../../../../../src/core/arc/math/geom/MeshResult")
local Num = require("../../../../../src/core/java/Num")
local Plane = require("../../../../../src/core/arc/math/geom/Plane")
local Quat = require("../../../../../src/core/arc/math/geom/Quat")
local Ray = require("../../../../../src/core/arc/math/geom/Ray")
local Seq = require("../../../../../src/core/arc/struct/Seq")
local Vec3 = require("../../../../../src/core/arc/math/geom/Vec3")

local vectors = json.decode(fs.readFile("data/upstream/vectors/g3d.json"))
local f32 = Num.f32

local modules: { [string]: any } = {
	Frustum = Frustum,
	Intersector3D = Intersector3D,
	Mat3D = Mat3D,
	Quat = Quat,
	Ray = Ray,
}

-- What the port asks of a BoundingBox, which isn't ported: nothing upstream uses one.
local Box = {}
Box.__index = Box

function Box.contains(self: any, v: any): boolean
	local min, max = self.min, self.max
	return min.x <= v.x and max.x >= v.x and min.y <= v.y and max.y >= v.y and min.z <= v.z and max.z >= v.z
end

function Box.getCenter(self: any, out: any): any
	return out:set(self.min):add(self.max):scl(0.5)
end

function Box.getDimensions(self: any, out: any): any
	return out:set(self.max):sub(self.min)
end

for corner = 0, 7 do
	local x, y, z = corner // 4, corner // 2 % 2, corner % 2
	(Box :: any)[`getCorner{x}{y}{z}`] = function(self: any, out: any): any
		local min, max = self.min, self.max
		return out:set(
			if x == 1 then max.x else min.x,
			if y == 1 then max.y else min.y,
			if z == 1 then max.z else min.z
		)
	end
end

local function numbers(bits: { number }): { number }
	local values = table.create(#bits, 0)
	for i, b in bits do
		values[i] = calls.float(b)
	end
	return values
end

local decode: (any) -> any

local function decodeAll(list: { any }): { any }
	local values = {}
	for i, value in list do
		values[i] = decode(value)
	end
	return values
end

local decoders: { [string]: (any) -> any } = {
	F = calls.float,
	V = function(v: any): any
		return v
	end,
	Vec3 = function(v: any): any
		return Vec3.new(table.unpack(numbers(v)))
	end,
	Quat = function(v: any): any
		return Quat.new(table.unpack(numbers(v)))
	end,
	Mat3D = function(v: any): any
		local m = Mat3D.new()
		m.val = numbers(v)
		return m
	end,
	Mat = function(v: any): any
		local m = Mat.new()
		m.val = numbers(v)
		return m
	end,
	Affine2 = function(v: any): any
		local a, n = Affine2.new(), numbers(v)
		a.m00, a.m01, a.m02, a.m10, a.m11, a.m12 = table.unpack(n)
		return a
	end,
	Plane = function(v: any): any
		local p, n = Plane.new(), numbers(v)
		p.normal.x, p.normal.y, p.normal.z, p.d = table.unpack(n)
		return p
	end,
	Ray = function(v: any): any
		local r, n = Ray.new(), numbers(v)
		r.origin.x, r.origin.y, r.origin.z, r.direction.x, r.direction.y, r.direction.z = table.unpack(n)
		return r
	end,
	Box = function(v: any): any
		local n = numbers(v)
		return setmetatable({ min = Vec3.new(n[1], n[2], n[3]), max = Vec3.new(n[4], n[5], n[6]) }, Box)
	end,
	floats = numbers,
	shorts = table.clone :: any,
	list = decodeAll,
	Seq = function(v: any): any
		return Seq.with(table.unpack(decodeAll(v)))
	end,
	Frustum = function(v: any): any
		local f, parts = Frustum.new(), decodeAll(v)
		for i = 1, 6 do
			f.planes[i] = parts[i]
		end
		for i = 1, 8 do
			f.planePoints[i] = parts[6 + i] or f.planePoints[i]
		end
		return f
	end,
	SplitTriangle = function(v: any): any
		local split = Intersector3D.SplitTriangle.new(#v.edgeSplit[2]) :: any
		for name, value in v do
			split[name] = decode(value)
		end
		return split
	end,
}

function decode(value: any): any
	if value[1] == "nil" then
		return nil
	end
	return decoders[value[1]](value[2])
end

-- The numbers and other plain values that make up v, in order, for comparing.
local function flat(v: any, into: { any }): { any }
	if type(v) ~= "table" then
		table.insert(into, if v == nil then "nil" else v)
		return into
	end
	local class = getmetatable(v :: any)
	if class == Vec3 then
		flat({ v.x, v.y, v.z }, into)
	elseif class == Quat then
		flat({ v.x, v.y, v.z, v.w }, into)
	elseif class == Mat3D or class == Mat then
		flat(v.val, into)
	elseif class == Affine2 then
		flat({ v.m00, v.m01, v.m02, v.m10, v.m11, v.m12 }, into)
	elseif class == Plane then
		flat({ v.normal.x, v.normal.y, v.normal.z, v.d }, into)
	elseif class == Ray then
		flat({ v.origin, v.direction }, into)
	elseif class == Box then
		flat({ v.min, v.max }, into)
	elseif class == Frustum then
		flat({ v.planes, v.planePoints }, into)
	elseif class == Intersector3D.SplitTriangle then
		flat({
			v.front,
			v.back,
			v.numFront,
			v.numBack,
			v.total,
			v.edgeSplit,
			v.frontCurrent,
			v.frontOffset,
			v.backOffset,
		}, into)
	elseif class == Seq then
		for _, item in v do
			flat(item, into)
		end
	else
		assert.equal(class, nil, "a value of an unknown class")
		for _, item in v do
			flat(item, into)
		end
	end
	return into
end

-- nil if got is want to the bit, else how they differ.
local function difference(got: any, want: any): string?
	if type(got) == "table" and type(want) == "table" and getmetatable(got :: any) ~= getmetatable(want :: any) then
		return "another class"
	end
	local a, b = flat(got, {}), flat(want, {})
	if #a ~= #b then
		return `{#a} values, Java has {#b}`
	end
	for i, x in b do
		local ok = if type(x) == "number" then calls.same(a[i], x) else a[i] == x
		if not ok then
			return `value {i} is {calls.show(a[i])}, Java has {calls.show(x)}`
		end
	end
	return nil
end

return {
	["every method gives Java's result, and changes what Java's does"] = function()
		local bad: { string } = {}
		local covered: { [string]: boolean } = {}
		for n, call in vectors.calls do
			local class, name, want, same = call[1], call[2], call[4], call[5]
			covered[`{class}.{name}`] = true
			local count = #call[3]
			local args: { [number]: any } = {}
			for i = 1, count do
				args[i] = decode(call[3][i])
			end
			local result = table.pack(pcall(modules[class][name], table.unpack(args, 1, count)))
			local why: string? = nil
			if want[1] == "error" then
				why = if result[1] then "no error" else nil
			elseif not result[1] then
				why = tostring(result[2])
			elseif want[1] == "same" then
				why = if rawequal(result[2], args[same + 1]) then nil else `doesn't return argument {same}`
			elseif want[1] == "void" then
				why = if result[2] == nil then nil else "returns something"
			else
				why = difference(result[2], decode(want))
				for i = 1, count do
					if type(args[i]) == "table" and rawequal(result[2], args[i]) then
						why = why or `returns argument {i - 1}, not a new object`
					end
				end
			end
			local after = table.clone(call[3])
			for _, change in call[6] do
				after[change[1] + 1] = change[2]
			end
			for i = 1, count do
				local differs = difference(args[i], decode(after[i]))
				if differs ~= nil then
					why = why or `argument {i - 1}: {differs}`
				end
			end
			if why ~= nil then
				table.insert(bad, `{class}.{name} (call {n}): {why}`)
			end
		end
		assert.none(bad, "calls")

		local missing: { string } = {}
		for class, module in modules do
			for name, value in module do
				if type(value) == "function" and string.sub(name, 1, 2) ~= "__" and not covered[`{class}.{name}`] then
					table.insert(missing, `{class}.{name}`)
				end
			end
		end
		table.sort(missing)
		assert.none(missing, "methods the vectors never call")
	end,

	["Mat3D's constants, and what writes a class as text"] = function()
		for name, value in vectors.constants do
			assert.equal((Mat3D :: any)[name], value, name)
		end
		for _, value in { Mat3D.new(), Quat.new(), Ray.new(), Intersector3D.SplitTriangle.new(3) } :: { any } do
			assert.equal(tostring(value), value:toString())
		end
	end,

	["a sphere of triangles is Java's"] = function()
		for level, want in vectors.spheres do
			local mesh = Icosphere.create(level - 1)
			assert.equal(getmetatable(mesh :: any), MeshResult)
			assert.equal(difference(mesh.vertices:toArray(), numbers(want[1])), nil, `vertices at level {level - 1}`)
			assert.equal(difference(mesh.indices:toArray(), want[2]), nil, `indices at level {level - 1}`)
		end
		local empty = MeshResult.new()
		assert.equal(empty.vertices.size + empty.indices.size, 0)
	end,

	["the box's stand-in halves and subtracts as BoundingBox does"] = function()
		local box = setmetatable({ min = Vec3.new(-1, f32(0.1), 2), max = Vec3.new(2, f32(0.4), 2) }, Box) :: any
		assert.equal(difference(box:getCenter(Vec3.new()), Vec3.new(0.5, 0.25, 2)), nil)
		assert.equal(box:getDimensions(Vec3.new()).y, f32(f32(0.4) - f32(0.1)))
	end,
}
