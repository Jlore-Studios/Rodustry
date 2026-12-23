--!strict
-- Rodustry: original file (GPL-3.0).
-- Lod (src/core/graphics/Lod.luau): the details fade out at upstream's scales, and stay with disable.
local assert = require("../../assert")
local Core = require("../../../src/core/arc/Core")
local Lod = require("../../../src/core/graphics/Lod")

-- The state update leaves with the screen this many times as wide as the camera's view.
local function at(scale: number): { any }
	Core.camera = { width = 100 } :: any
	Core.graphics = {
		getWidth = function(): number
			return scale * 100
		end,
	} :: any
	Lod.update()
	return { Lod.l1, Lod.alpha1, Lod.l2, Lod.alpha2 }
end

return {
	["update fades the details as the camera zooms out"] = function()
		local camera, graphics = Core.camera, Core.graphics
		-- 1.4 and 0.8 are where each is gone, and 0.2 past it where it is whole.
		assert.equal(at(4), { true, 1, true, 1 } :: { any })
		local half = at(1.5)
		assert.equal(half[1], true)
		assert.truthy(math.abs(half[2] - 0.5) < 1e-5)
		assert.equal(half[4], 1)
		half = at(0.9)
		assert.equal({ half[1], half[2], half[3] }, { false, 0, true } :: { any })
		assert.truthy(math.abs(half[4] - 0.5) < 1e-5)
		assert.equal(at(0.5), { false, 0, false, 0 } :: { any })
		Lod.disable = true
		assert.equal(at(0.5), { true, 1, true, 1 } :: { any })
		Lod.disable = false
		Core.camera, Core.graphics = camera, graphics
	end,
}
