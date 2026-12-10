--!strict
-- Rodustry: derived from Arc arc-core/src/arc/math/Scaled.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-10. Changes: the default methods take self; Interp overloads renamed.

-- The translation: Scaled is an interface whose one abstract method is fin(). Its default methods are here, each
-- taking the object as self, and a class that implements it copies those it doesn't define (CLAUDE.md, rule 3).
-- fout(margin) and fout() are one method, fout(self, margin?). The overloads that take an Interp, a function, are
-- foutInterp and finInterp.
local Interp = require("./Interp")
local Num = require("../../java/Num")

local f32 = Num.f32

export type Scaled = { fin: (any) -> number }

local Scaled = {}

-- fout(): 1 to 0. fout(margin): 1 to 0, ending at the specified margin.
function Scaled.fout(self: Scaled, margin: number?): number
	if margin == nil then
		return f32(1 - self:fin())
	end
	local f = self:fin()
	if f >= f32(1 - margin) then
		return f32(1 - f32(f32(f - f32(1 - margin)) / margin))
	else
		return 1
	end
end

-- 1 to 0
function Scaled.foutInterp(self: Scaled, i: (number) -> number): number
	return i(Scaled.fout(self))
end

-- 0 to 1
function Scaled.finInterp(self: Scaled, i: (number) -> number): number
	return i(self:fin())
end

-- 0 to 1
function Scaled.finpow(self: Scaled): number
	return Interp.pow3Out(self:fin())
end

-- 1 to 0
function Scaled.foutpow(self: Scaled): number
	return f32(1 - Interp.pow3Out(self:fin()))
end

-- 0 to 1
function Scaled.finpowdown(self: Scaled): number
	return Interp.pow3In(self:fin())
end

-- 1 to 0
function Scaled.foutpowdown(self: Scaled): number
	return f32(1 - Interp.pow3In(self:fin()))
end

-- 0 to 1 to 0
function Scaled.fslope(self: Scaled): number
	return f32(f32(0.5 - math.abs(f32(self:fin() - 0.5))) * 2)
end

return table.freeze(Scaled)
