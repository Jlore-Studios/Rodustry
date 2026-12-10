--!strict
-- Rodustry: original file (GPL-3.0).
-- java.util.Random: the 48-bit linear congruential generator its documentation specifies, so a class seeded from a
-- fixed number (Arc's Noise) draws what Java's draws. Only the methods a ported class calls are here. The seed is a
-- long, passed as hi, lo (src/core/java/Long.luau); it is a module of its own because the purity scan bans the name
-- Random (CLAUDE.md, rule 2).
local Long = require("./Long")
local Num = require("./Num")

local MULTIPLIER_HI, MULTIPLIER_LO = 0x5, 0xDEECE66D
-- The seed keeps 48 bits: 16 in hi, 32 in lo.
local MASK_HI = 0xffff

local JavaRandom = {}
JavaRandom.__index = JavaRandom

type Fields = { seedHi: number, seedLo: number }
export type JavaRandom = typeof(setmetatable({} :: Fields, JavaRandom))

-- new Random(seed), the seed a long as hi, lo.
function JavaRandom.new(hi: number, lo: number): JavaRandom
	local self = setmetatable({ seedHi = 0, seedLo = 0 }, JavaRandom)
	self:setSeed(hi, lo)
	return self
end

-- new Random(seed) for an int seed, which Java widens to a long.
function JavaRandom.fromInt(seed: number): JavaRandom
	return JavaRandom.new(if seed < 0 then 0xffffffff else 0, seed % 4294967296)
end

function JavaRandom.setSeed(self: JavaRandom, hi: number, lo: number)
	hi, lo = Long.bxor(hi, lo, MULTIPLIER_HI, MULTIPLIER_LO)
	self.seedHi, self.seedLo = bit32.band(hi, MASK_HI), lo
end

-- The next bits (1 to 32) of the generator, as an int.
function JavaRandom.next(self: JavaRandom, bits: number): number
	local hi, lo = Long.mul(self.seedHi, self.seedLo, MULTIPLIER_HI, MULTIPLIER_LO)
	hi, lo = Long.add(hi, lo, 0, 0xB)
	hi = bit32.band(hi, MASK_HI)
	self.seedHi, self.seedLo = hi, lo
	local _, value = Long.ushr(hi, lo, 48 - bits)
	return Num.int32(value)
end

-- A double in [0, 1): 53 random bits.
function JavaRandom.nextDouble(self: JavaRandom): number
	return (self:next(26) * 2 ^ 27 + self:next(27)) * 2 ^ -53
end

-- A long, as hi, lo: Java's (long)next(32) << 32 plus next(32), sign extended.
function JavaRandom.nextLong(self: JavaRandom): (number, number)
	local high = self:next(32)
	local low = self:next(32)
	return Long.add(high % 4294967296, 0, if low < 0 then 0xffffffff else 0, low % 4294967296)
end

return JavaRandom
