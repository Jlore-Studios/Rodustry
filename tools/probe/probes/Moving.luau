--!strict
-- Rodustry: original file (GPL-3.0).
-- 1,000 sprites of which all move in each frame, or 100 of them: what each way costs Roblox. The step's own time is in the
-- loop, so `more` is what comes after our script. `step` is what our script paid.
local Meter = require("../Meter")
local Scenes = require("../Scenes")
local Ways = require("../Ways")

return function(options: Meter.Options?): { rows: { Meter.Row }, text: string }
	local ways: { Meter.Way } = {}
	for _, moved in { 100, 1000 } do
		for _, way in
			{
				{ "SurfaceGui", Ways.gui },
				{ "Decal", Ways.decal },
				{ "Texture", Ways.texture },
				{ "MeshPart", Ways.mesh },
				{ "MeshPart with Decal", Ways.meshDecal },
				{ "plain part", Ways.plain },
				{ "cylinder", Ways.disc },
			} :: { { any } }
		do
			table.insert(ways, Scenes.moving(way[1], way[2], 1000, 1, moved))
		end
		table.insert(ways, Scenes.merged(1000, 1, moved, false))
		table.insert(ways, Scenes.shared(false, 1000, 1, moved))
		table.insert(ways, Scenes.shared(true, 1000, 1, moved))
	end
	return Meter.run("Moving", ways, options)
end
