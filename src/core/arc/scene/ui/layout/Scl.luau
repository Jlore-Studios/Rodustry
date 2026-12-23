--!strict
-- Rodustry: derived from Arc arc-core/src/arc/scene/ui/layout/Scl.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: scl is one function with an optional amount.

-- Utilities for UI scale.
local Core = require("../../../Core")
local Num = require("../../../../java/Num")

local f32 = Num.f32

local Scl = {}

local scl = -1
local addition = 0
local product = 1

function Scl.setProduct(value: number)
	product = value
	scl = -1
end

function Scl.setAddition(value: number)
	addition = value
	scl = -1
end

-- The amount, 1 if left out, scaled. A density a host reports is read once, on the first call after a setter's.
function Scl.scl(amount: number?): number
	if scl < 0 then
		-- calculate scaling value if it hasn't been set yet
		if Core.app:isDesktop() or Core.app:isWeb() then
			scl = product
		else
			-- mobile scaling
			local steps = Num.roundLong(f32(f32(Core.graphics:getDensity() / 1.5) + addition) / 0.5)
			scl = f32(Num.max(f32(f32(steps) * 0.5), 1) * product)
		end
	end
	return f32((amount or 1) * scl)
end

return table.freeze(Scl)
