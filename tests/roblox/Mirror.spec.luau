--!strict
-- Rodustry: original file (GPL-3.0).
-- A part of a minute of tools/mirror, whose hours are run by hand (docs/lanes/mirror.md): two players who have a screen, and with it all that a
-- client keeps, leaves out or does later. What they draw has to be what they would draw of the same world from nothing. Then one forgets to
-- draw some of it anew, which must be seen.
local assert = require("../assert")
local loader = require("../../bench/loader")
local Mirror = require("../../tools/mirror/Mirror")

local loads: { any } = {}
for i = 1, 3 do
	loads[i] = loader.new("server")
end

-- What was seen: the pictures alone, since what a belt holds at one moment is each side's own.
local function seen(mirror: any): { string }
	local out = {}
	for kind, one in mirror.found do
		if string.sub(kind, 1, 7) ~= "in view" then
			table.insert(out, `{kind}: {one.first}`)
		end
	end
	for _, problem in mirror.soak.problems do
		table.insert(out, problem.text)
	end
	return out
end

return {
	["what two clients draw is what they would draw from nothing, and one that keeps what is no longer so is found out"] = function()
		local mirror = Mirror.new({
			mode = "sandbox",
			players = 2,
			seed = 5,
			plots = 15,
			waits = { 0, 9 },
			loads = loads,
		} :: any)
		for _ = 1, 2 do
			mirror.soak:run(900)
			mirror:pictures()
		end
		assert.equal(mirror.looks, 4)
		assert.equal(seen(mirror), {})

		-- The buildings of the whole world are on the small map, wherever the camera is.
		local load = mirror.soak.seats[1].load
		local BlockRenderer = load("src/core/graphics/BlockRenderer")
		local MinimapRenderer = load("src/core/graphics/MinimapRenderer")
		function BlockRenderer.recacheBuilding() end
		function MinimapRenderer.updatePixel() end
		mirror.soak:run(900)
		mirror:pictures()
		assert.truthy(#seen(mirror) > 0, "nothing was seen")
		mirror:close()
	end,
}
