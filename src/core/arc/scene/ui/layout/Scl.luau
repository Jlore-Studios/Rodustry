--!strict
-- Rodustry: derived from Arc arc-core/src/arc/scene/ui/layout/Scl.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the product alone on a game with no app or graphics.

-- Utilities for UI scale.
local Core = require("../../../Core")
local Num = require("../../../../java/Num")

local f32 = Num.f32

local Scl = {}

local scale = -1
local addition = 0
local product = 1

function Scl.setProduct(value: number)
	product = f32(value)
	scale = -1
end

function Scl.setAddition(value: number)
	addition = f32(value)
	scale = -1
end

-- scl(amount) is the amount times the scale, and scl() is the scale.
function Scl.scl(amount: number?): number
	if scale < 0 then
		local app = Core.app
		-- calculate scaling value if it hasn't been set yet
		if app == nil or Core.graphics == nil or app:isDesktop() or app:isWeb() then
			scale = product
		else
			-- mobile scaling. Math.round(double) is the floor of a half more.
			local steps = math.floor(f32(f32(Core.graphics:getDensity() / 1.5) + addition) / 0.5 + 0.5)
			scale = f32(Num.max(f32(steps * 0.5), 1) * product)
		end
	end
	return f32((if amount == nil then 1 else amount) * scale)
end

return Scl
