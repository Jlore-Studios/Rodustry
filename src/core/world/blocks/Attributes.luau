--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/Attributes.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-11. Changes: add(other) and add(other, scl) are one method.

-- A floor's (or block's) value for each Attribute, as floats in arr, an Attribute's id + 1 its index. An array that is
-- shorter than Attribute.all (attributes added since) grows as Java's does, on the next use.
--
-- add(other) and add(other, scl) are one method, scl optional.
local Attribute = require("../meta/Attribute")
local Json = require("../../arc/util/serialization/Json")
local Num = require("../../java/Num")

local f32 = Num.f32

local Attributes = {}
Attributes.__index = Attributes
Attributes[Json.JsonSerializable :: any] = true

export type Attributes = typeof(setmetatable({} :: { arr: { number } }, Attributes))

function Attributes.new(): Attributes
	return setmetatable({ arr = table.create(#Attribute.all, 0) }, Attributes)
end

local function check(self: Attributes)
	if #self.arr ~= #Attribute.all then
		local last = self.arr
		local arr = table.create(#Attribute.all, 0)
		table.move(last, 1, math.min(#last, #arr), 1, arr)
		self.arr = arr
	end
end

function Attributes.clear(self: Attributes)
	for i = 1, #self.arr do
		self.arr[i] = 0
	end
end

function Attributes.get(self: Attributes, attr: Attribute.Attribute): number
	check(self)
	return self.arr[attr.id + 1]
end

function Attributes.set(self: Attributes, attr: Attribute.Attribute, value: number)
	check(self)
	self.arr[attr.id + 1] = value
end

-- add(other), and add(other, scl): other's values, times scl, added to these.
function Attributes.add(self: Attributes, other: Attributes, scl: number?)
	check(self)
	check(other)
	for i = 1, #self.arr do
		if scl == nil then
			self.arr[i] = f32(self.arr[i] + other.arr[i])
		else
			self.arr[i] = f32(self.arr[i] + f32(other.arr[i] * scl))
		end
	end
end

function Attributes.write(self: Attributes, json: any)
	check(self)
	for _, at in Attribute.all do
		if self.arr[at.id + 1] ~= 0 then
			json:writeValueNamed(at.name, self.arr[at.id + 1], "float")
		end
	end
end

function Attributes.read(self: Attributes, _json: any, data: any)
	check(self)
	for _, at in Attribute.all do
		self.arr[at.id + 1] = data:getFloat(at.name, 0)
	end
end

function Attributes.toString(self: Attributes): string
	local parts = {}
	for i = 1, #self.arr do
		if self.arr[i] ~= 0 then
			table.insert(parts, `{Attribute.all[i].name}: {Num.floatToString(self.arr[i])}`)
		end
	end
	return "Attributes{" .. table.concat(parts, ", ") .. "}"
end

return Attributes
