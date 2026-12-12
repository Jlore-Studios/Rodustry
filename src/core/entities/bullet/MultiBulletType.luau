--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/bullet/MultiBulletType.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-12. Changes: partial: data, estimateDPS and calculateRange; no entities.

-- A fake bullet type that spawns multiple sub-bullets when "fired".
--
-- The translation: MultiBulletType(BulletType...), MultiBulletType(repeat, BulletType...) and MultiBulletType()
-- are new(bullets?, repeat?): with a number first, the repeat; otherwise the bullets array. Java's varargs are a
-- Luau array.
--
-- Partial (port/status.json): create, which fires every sub-bullet off the entity, errors "not yet ported
-- (entities (M9))".
local Num = require("../../java/Num")
local BulletType = require("./BulletType")

local MultiBulletType = setmetatable({}, BulletType)
MultiBulletType.__index = MultiBulletType

export type MultiBulletType = any

local function notPorted(what: string): never
	error(`MultiBulletType: not yet ported ({what})`, 3)
end

-- MultiBulletType(bullets...), MultiBulletType(repeat, bullets...) and MultiBulletType().
function MultiBulletType.construct(self: MultiBulletType, bullets: { any }?, rep: number?)
	BulletType.construct(self, nil, nil)
	self.bullets = if bullets ~= nil then bullets else {}
	-- Amount of times the bullet array is repeated. Bracketed: repeat is a Luau keyword.
	self["repeat"] = if rep ~= nil then rep else 1
end

-- new(bullets), new(repeat, bullets) and new().
function MultiBulletType.new(first: { any } | number | nil, second: { any }?): MultiBulletType
	local self = setmetatable({}, MultiBulletType)
	if type(first) == "number" then
		MultiBulletType.construct(self, second, first)
	else
		MultiBulletType.construct(self, first, nil)
	end
	return self
end

function MultiBulletType.estimateDPS(self: MultiBulletType): number
	local sum = 0
	for _, b in self.bullets do
		sum = Num.f32(sum + b:estimateDPS())
	end
	return sum
end

function MultiBulletType.calculateRange(self: MultiBulletType): number
	local max = 0
	for _, b in self.bullets do
		max = Num.max(max, b:calculateRange())
	end
	return max
end

function MultiBulletType.create(_self: MultiBulletType)
	notPorted("entities (M9)")
end

function MultiBulletType.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == MultiBulletType then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return MultiBulletType
