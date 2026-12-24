--!strict
-- Rodustry: original file (GPL-3.0).
-- 1,000 sprites that stand: what each way to show them costs Roblox, with one image and with fifty. And 2,000 and 500, for
-- whether it goes up in proportion.
local Meter = require("../Meter")
local Scenes = require("../Scenes")
local Ways = require("../Ways")

return function(options: Meter.Options?): { rows: { Meter.Row }, text: string }
	local ways: { Meter.Way } = {}
	for _, pages in { 1, 50 } do
		for _, way in
			{
				{ "SurfaceGui", Ways.gui },
				{ "Decal", Ways.decal },
				{ "Texture", Ways.texture },
				{ "MeshPart", Ways.mesh },
				{ "MeshPart with Decal", Ways.meshDecal },
			} :: { { any } }
		do
			table.insert(ways, Scenes.standing(way[1], way[2], 1000, pages))
		end
		table.insert(ways, Scenes.merged(1000, pages, 0, true))
		table.insert(ways, Scenes.shared(false, 1000, pages, 0))
		table.insert(ways, Scenes.shared(true, 1000, pages, 0))
	end
	table.insert(ways, Scenes.standing("plain part", Ways.plain, 1000, 1))
	table.insert(ways, Scenes.standing("plain part, half clear", Ways.faint, 1000, 1))
	return Meter.run("Standing", ways, options)
end
