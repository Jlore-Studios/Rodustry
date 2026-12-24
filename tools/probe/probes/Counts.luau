--!strict
-- Rodustry: original file (GPL-3.0).
-- 500 and 2,000 sprites that stand, beside Standing's 1,000: whether a way costs in proportion to how many there are.
local Meter = require("../Meter")
local Scenes = require("../Scenes")
local Ways = require("../Ways")

return function(options: Meter.Options?): { rows: { Meter.Row }, text: string }
	local ways: { Meter.Way } = {}
	for _, count in { 500, 2000 } do
		for _, way in
			{
				{ "SurfaceGui", Ways.gui },
				{ "Decal", Ways.decal },
				{ "Texture", Ways.texture },
				{ "MeshPart", Ways.mesh },
				{ "plain part", Ways.plain },
			} :: { { any } }
		do
			table.insert(ways, Scenes.standing(way[1], way[2], count, 1))
		end
		table.insert(ways, Scenes.merged(count, 1, 0, true))
		table.insert(ways, Scenes.shared(false, count, 1, 0))
	end
	return Meter.run("Counts", ways, options)
end
