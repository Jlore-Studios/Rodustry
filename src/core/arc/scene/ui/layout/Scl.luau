--!strict
-- Rodustry: derived from Arc arc-core/src/arc/scene/ui/layout/Scl.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: without a Core.app, the scale is a desktop's. A host may set a phone's least scale.

-- Utilities for UI scale.
--
-- The translation: scl() with no argument is scl(1).
local Core = require("../../../Core")
local Num = require("../../../../java/Num")

local f32 = Num.f32

local Scl = {}

local scl = -1
local addition = 0
local product = 1
local least = 1

function Scl.setProduct(value: number)
	product = f32(value)
	scl = -1
end

-- The port's: what setProduct() last set, for a host to put back.
function Scl.getProduct(): number
	return product
end

-- The port's: the least a phone's scale can be, before the product. Upstream's is 1, of the phone's own pixels. A host whose
-- pixel is as large as several of those has a smaller one.
function Scl.setLeast(value: number)
	least = f32(value)
	scl = -1
end

function Scl.setAddition(value: number)
	addition = f32(value)
	scl = -1
end

-- Java's Math.round of a double.
local function round(value: number): number
	return math.floor(value + 0.5)
end

function Scl.scl(amount: number?): number
	if scl < 0 then
		--calculate scaling value if it hasn't been set yet
		if Core.app == nil or Core.app:isDesktop() or Core.app:isWeb() then
			scl = product
		else
			--mobile scaling
			local density = f32(f32(Core.graphics:getDensity() / 1.5) + addition)
			scl = f32(math.max(f32(round(density / 0.5) * 0.5), least) * product)
		end
	end
	return f32(f32(amount or 1) * scl)
end

return Scl
